// 按传入的图片规则计算取景、效果和拖动坐标，不读取数据库或固定预设。
import type {ImageCrop, ImagePresentation, ImageRule} from '../types/image-presentation'

export function resolveImagePresentation(preset: ImageRule, value?: ImagePresentation):{desktop:ImageCrop;mobile:ImageCrop;opacity:number;brightness:number;background?:string} {
    const crop=(value?:ImageCrop):ImageCrop=>{const {x,y,zoom}=value??preset.defaultCrop??{x:50,y:50,zoom:1};return {x,y,zoom}}
    return {
        desktop: crop(value?.desktop),
        mobile: preset.mobileEditable ? crop(value?.mobile) : {x: 50, y: 50, zoom: 1},
        ...(preset.background!==undefined||value?.background!==undefined?{background:preset.backgroundEditable?(value?.background??preset.background??'transparent'):(preset.background??'transparent')}:{}),
        opacity: preset.opacity.editable ? (value?.opacity ?? preset.opacity.value) : preset.opacity.value,
        brightness: preset.brightness.editable ? (value?.brightness ?? preset.brightness.value) : preset.brightness.value
    }
}

export function containImageOffset(crop: ImageCrop) {
    return `${(crop.x - 50) / 5}% ${(crop.y - 50) / 5}%`
}

export function imageCropStyle(crop: ImageCrop, fit: 'cover' | 'contain' = 'cover') {
    if (fit === 'contain') return {
        objectPosition: 'center',
        transform: `scale(${crop.zoom})`,
        transformOrigin: 'center',
        translate: containImageOffset(crop)
    }
    return {
        objectPosition: `${crop.x}% ${crop.y}%`,
        transform: `scale(${crop.zoom})`,
        transformOrigin: `${crop.x}% ${crop.y}%`
    }
}

// Map dragging the image (rather than a point) to object-position, including zoom.
export function dragImageCrop(crop: ImageCrop, delta: { x: number; y: number }, frame: {
    width: number;
    height: number
}, image: { width: number; height: number }, fit: 'cover' | 'contain' = 'cover'): ImageCrop {
    if (frame.width <= 0 || frame.height <= 0 || image.width <= 0 || image.height <= 0) return {...crop}
    const clamp = (value: number) => Math.round(Math.max(0, Math.min(100, value)) * 100) / 100
    if (fit === 'contain') return {
        ...crop,
        x: clamp(crop.x + delta.x / frame.width * 500),
        y: clamp(crop.y + delta.y / frame.height * 500)
    }
    const scale = Math.max(frame.width / image.width, frame.height / image.height) * crop.zoom
    const overflowX = image.width * scale - frame.width, overflowY = image.height * scale - frame.height
    const coordinate = (value: number, movement: number, overflow: number) => Math.abs(overflow) > 0.01 ? clamp(value - movement / overflow * 100) : value
    return {...crop, x: coordinate(crop.x, delta.x, overflowX), y: coordinate(crop.y, delta.y, overflowY)}
}

export function responsiveMediaStyle(preset:ImageRule,value?:ImagePresentation,dimensions?:{mediaRatio:number;frameRatio:number}){
 const settings=resolveImagePresentation(preset,value)
 const variables:Record<string,string|number>={}
 for(const device of ['desktop','mobile'] as const){
  const crop=settings[device],fit=preset.fit
  variables['--media-'+device+'-fit']=fit
  variables['--media-'+device+'-position']=fit==='contain'?'center':crop.x+'% '+crop.y+'%'
  variables['--media-'+device+'-offset']=fit==='contain'?containImageOffset(crop):'0% 0%'
  variables['--media-'+device+'-zoom']=crop.zoom
  if(dimensions){
   const box=mediaContentBox(crop,fit,dimensions.mediaRatio,dimensions.frameRatio)
   for(const key of ['width','height','left','top','translate','transformOrigin'] as const)variables['--media-'+device+'-'+key]=box[key]
  }
 }
 return {...variables,objectFit:(dimensions?'fill':'var(--media-fit)') as 'cover',objectPosition:'var(--media-position)',transformOrigin:dimensions?'var(--media-transformOrigin)':'var(--media-position)',translate:dimensions?'var(--media-translate)':'var(--media-offset)',scale:'var(--media-zoom)',opacity:settings.opacity,filter:'brightness('+settings.brightness+') var(--image-extra-filter, brightness(1))',
 ...(dimensions?{position:'absolute' as const,maxWidth:'none',maxHeight:'none',width:'var(--media-width)',height:'var(--media-height)',left:'var(--media-left)',top:'var(--media-top)'}:{})}
}

export function createMediaRule(kind:'image'|'video'):ImageRule{
 return {label:kind==='video'?'视频':'图片',fit:'cover',desktopRatio:16/9,mobileRatio:9/16,mobileEditable:true,minZoom:0.1,maxZoom:3,background:kind==='video'?'#000000':'transparent',backgroundEditable:true,opacity:{value:1,min:1,max:1,editable:false},brightness:{value:1,min:1,max:1,editable:false},overlay:false}
}

// 先按原媒体比例建立完整画面，再由固定画框裁切；缩小才可以露出此前被裁掉的部分。
export function mediaContentBox(crop:ImageCrop,fit:'cover'|'contain',mediaRatio:number,frameRatio:number){
 const scale=fit==='cover'?Math.max(1,frameRatio/mediaRatio):Math.min(1,frameRatio/mediaRatio)
 const width=mediaRatio/frameRatio*scale*100,height=scale*100
 return {maxWidth:'none',maxHeight:'none',width:width+'%',height:height+'%',left:(fit==='cover'?crop.x:50)+'%',top:(fit==='cover'?crop.y:50)+'%',translate:fit==='cover'?-crop.x+'% '+-crop.y+'%':'-50% -50%',transformOrigin:fit==='cover'?crop.x+'% '+crop.y+'%':'center',scale:crop.zoom,
 ...(fit==='contain'?{left:'calc(50% + '+(crop.x-50)/5+'%)',top:'calc(50% + '+(crop.y-50)/5+'%)'}:{})}
}
