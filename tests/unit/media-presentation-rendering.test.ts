import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import {compileScript,compileStyle,parse} from '@vue/compiler-sfc'
import {transpileModule,ModuleKind} from 'typescript'
import * as vue from 'vue'
import {renderToString} from '@vue/server-renderer'
import {expect,it,vi} from 'vitest'
import * as presentation from '../../shared/utils/image-presentation'
const native=createRequire(import.meta.url)
function compile(path:string){
 const {descriptor}=parse(readFileSync(path,'utf8'),{filename:path})
 const source=transpileModule(compileScript(descriptor,{id:path,inlineTemplate:true}).content,{compilerOptions:{module:ModuleKind.CommonJS}}).outputText
 const module={exports:{} as {default:vue.Component}}
 const keys=['computed','ref','watch','onMounted','nextTick','useId'] as const
 new Function('require','module','exports',...keys,'useI18n',source)((id:string)=>{
  if(id.includes('utils/image-presentation'))return presentation
  if(id.includes('runtime/locale'))return {resolveContentLocale:(locale:string)=>locale}
  if(id.endsWith('.vue'))return {__esModule:true,default:compile(id.startsWith('~/')?'app/'+id.slice(2):'app/components/public/ui/'+id.slice(2))}
  return native(id)
 },module,module.exports,...keys.map(key=>vue[key]),()=>({locale:vue.ref('en'),t:(key:string)=>key}))
 return module.exports.default
}
async function render(path:string,props:Record<string,unknown>){
 const app=vue.createSSRApp({render:()=>vue.h(compile(path),props)})
 app.component('UButton',vue.defineComponent({setup:(_, {slots})=>()=>vue.h('button',slots.default?.())}))
 app.component('AdminCommonSelectField',vue.defineComponent({props:['label','items'],setup:props=>()=>vue.h('select',{'aria-label':props.label},(props.items as Array<{value:string;label:string}>??[]).map(item=>vue.h('option',{value:item.value},item.label)))}))
 return renderToString(app)
}
it('视频调整使用原生视频预览、双端入口及规则缩放下限',async()=>{
 const html=await render('app/components/admin/media/ImagePresentationEditor.vue',{src:'/video.mp4',kind:'video',preset:presentation.createMediaRule('video')})
 expect(html).toContain('<video')
 expect(html).not.toContain('<img')
 expect(html).toContain('电脑端')
 expect(html).toContain('手机端')
 expect(html).toContain('min="0.1"')
 expect(html).not.toContain('aria-label="显示方式"')
 expect(html).not.toContain('完整显示')
 expect(html).toContain('恢复模板默认')
})
it('视频显示保留固定背景与独立的双端缩放，暂未激活的源不发起加载',async()=>{
 const video={src:'/video.mp4',imagePreset:presentation.createMediaRule('video'),presentation:{desktop:{x:50,y:50,zoom:0.5},mobile:{x:50,y:50,zoom:2},background:'#ffffff'}}
 const html=await render('app/components/public/ui/SiteVideo.vue',{video,src:'',class:'hero-video',muted:true,loop:true})
 expect(html).toContain('site-video-frame hero-video')
 expect(html).toContain('background:#ffffff')
 expect(html).toContain('--media-desktop-zoom:0.5')
 expect(html).toContain('--media-mobile-zoom:2')
 expect(html).not.toContain('src="/video.mp4"')
 expect(html).toContain('<video muted loop')
})

it('公共画框的默认定位经 Vue scoped 编译后仍为零优先级，允许页面定位覆盖',()=>{
 for(const name of ['SiteVideo','SiteImage']){
  const {descriptor}=parse(readFileSync('app/components/public/ui/'+name+'.vue','utf8'))
  const style=compileStyle({id:'data-v-frame-layout',scoped:true,source:descriptor.styles.map(style=>style.content).join('\n')})
  const selectors:string[]=[]
  style.rawResult!.root!.walkDecls('position',declaration=>{
   if(declaration.value==='relative'&&declaration.parent?.type==='rule')selectors.push(declaration.parent.selector)
  })
  expect(selectors).toHaveLength(1)
  expect(selectors[0]).toMatch(/^:where\([^)]*\)$/)
 }
})

it('手机端加载完整宽屏视频后，84% 缩放不受全局最大宽度夹断',async()=>{
 type Node={type:string;text:string;props:Record<string,unknown>;children:Node[];parent:Node|null}
 const node=(type:string,text=''):Node=>({type,text,props:{},children:[],parent:null})
 const nodes=(value:Node):Node[]=>[value,...value.children.flatMap(nodes)]
 const text=(value:Node):string=>value.text+value.children.map(text).join('')
 const renderer=vue.createRenderer<Node,Node>({
  createElement:type=>node(type),createText:value=>node('text',value),createComment:value=>node('comment',value),
  setText:(item,value)=>{item.text=value},setElementText:(item,value)=>{item.text=value;item.children=[]},
  patchProp:(item,key,_old,value)=>{item.props[key]=value},parentNode:item=>item.parent,nextSibling:item=>item.parent?.children[item.parent.children.indexOf(item)+1]??null,
  insert(item,parent,anchor){if(item.parent)item.parent.children.splice(item.parent.children.indexOf(item),1);item.parent=parent;const index=anchor?parent.children.indexOf(anchor):-1;if(index<0)parent.children.push(item);else parent.children.splice(index,0,item)},
  remove(item){if(item.parent)item.parent.children.splice(item.parent.children.indexOf(item),1);item.parent=null},
 })
 const model=vue.ref({mobile:{x:50,y:50,zoom:0.84}})
 const Editor=compile('app/components/admin/media/ImagePresentationEditor.vue'),rule=presentation.createMediaRule('video')
 const app=renderer.createApp({render:()=>vue.h(Editor,{src:'/video.mp4',kind:'video',preset:rule,modelValue:model.value,'onUpdate:modelValue':(value:typeof model.value)=>{model.value=value}})})
 app.component('UButton',vue.defineComponent({setup:(_, {attrs,slots})=>()=>vue.h('button',attrs,slots.default?.())}))
 const root=node('root');app.mount(root);await vue.nextTick()
 let video=nodes(root).find(item=>item.type==='video')!
 ;(video.props.onLoadedmetadata as (event:unknown)=>void)({target:{videoWidth:1920,videoHeight:1080}})
 await vue.nextTick()
 const mobile=nodes(root).find(item=>item.type==='button'&&text(item)==='手机端')!
 ;(mobile.props.onClick as ()=>void)();await vue.nextTick()
 video=nodes(root).find(item=>item.type==='video')!
 const style=video.props.style as Record<string,string|number>
 expect(Number.parseFloat(String(style.width))).toBeCloseTo(316.049,2)
 expect(style.height).toBe('100%')
 expect(style.scale).toBe(0.84)
 expect(style.maxWidth).toBe('none')
 expect(style.maxHeight).toBe('none')
 expect(style.transform).toBe('none')
 const zoom=nodes(root).find(item=>item.type==='input'&&item.props.type==='range')!
 ;(zoom.props.onInput as (event:unknown)=>void)({target:{value:'0.3'}});await vue.nextTick()
 const smaller=nodes(root).find(item=>item.type==='video')!.props.style as Record<string,string|number>
 expect(Number.parseFloat(String(smaller.width))*Number(smaller.scale)).toBeLessThan(100)
 app.unmount()
})

it('封面保留独立取景，播放控制位于视频元素之外且不随画面缩放',async()=>{
 const rule=presentation.createMediaRule('video')
 const html=await render('app/components/public/ui/SiteVideo.vue',{video:{src:'/video.mp4',imagePreset:rule,presentation:{desktop:{x:50,y:50,zoom:2}}},controls:true,posterImage:{src:'/poster.jpg',alt:'封面',imagePreset:{...rule,background:'transparent'},presentation:{desktop:{x:30,y:60,zoom:0.8}}}})
 const video=html.match(/<video[^>]*>/)![0]
 expect(video).not.toMatch(/\scontrols(?:[ =>])/)
 expect(video).toContain('--media-desktop-zoom:2')
 expect(html).toContain('site-video-poster')
 expect(html).toContain('/poster.jpg')
 expect(html).toContain('--media-desktop-zoom:0.8')
 expect(html.indexOf('data-video-controls')).toBeGreaterThan(html.indexOf('</video>'))
 for(const action of ['play','seek','mute','volume','fullscreen'])expect(html).toContain('aria-label="mediaPlayer.'+action+'"')
 const controls=html.match(/<span class="site-video-controls"[^>]*>/)![0]
 expect(controls).not.toContain('scale')
})
it('独立控制栏仍能播放、暂停、拖动进度、调整音量',async()=>{
 type Node={type:string;text:string;props:Record<string,unknown>;children:Node[];parent:Node|null;videoWidth:number;videoHeight:number;duration:number;currentTime:number;paused:boolean;ended:boolean;volume:number;muted:boolean;playbackRate:number;play:()=>Promise<void>;pause:()=>void;getBoundingClientRect:()=>{width:number;height:number};querySelector:(selector:string)=>Node|null}
 const all=(item:Node):Node[]=>[item,...item.children.flatMap(all)]
 const invoke=(value:unknown,event?:unknown)=>{for(const fn of Array.isArray(value)?value:[value])if(typeof fn==='function')fn(event)}
 const node=(type:string,text=''):Node=>{const item={type,text,props:{},children:[],parent:null,videoWidth:1920,videoHeight:1080,duration:120,currentTime:0,paused:true,ended:false,volume:1,muted:false,playbackRate:1} as unknown as Node;item.getBoundingClientRect=()=>({width:640,height:360});item.querySelector=()=>all(item).find(child=>['video','img'].includes(child.type))??null;item.play=async()=>{item.paused=false;invoke(item.props.onPlay)};item.pause=()=>{item.paused=true;invoke(item.props.onPause)};return item}
 const renderer=vue.createRenderer<Node,Node>({createElement:type=>node(type),createText:text=>node('text',text),createComment:text=>node('comment',text),setText:(item,text)=>{item.text=text},setElementText:(item,text)=>{item.text=text;item.children=[]},patchProp:(item,key,_old,value)=>{item.props[key]=value},parentNode:item=>item.parent,nextSibling:item=>item.parent?.children[item.parent.children.indexOf(item)+1]??null,insert(item,parent,anchor){if(item.parent)item.parent.children.splice(item.parent.children.indexOf(item),1);item.parent=parent;const index=anchor?parent.children.indexOf(anchor):-1;if(index<0)parent.children.push(item);else parent.children.splice(index,0,item)},remove(item){if(item.parent)item.parent.children.splice(item.parent.children.indexOf(item),1);item.parent=null}})
 vi.stubGlobal('ResizeObserver',class{observe(){}disconnect(){}})
 const state=vue.ref({controls:true,preload:'metadata','aria-hidden':false})
 const Player=compile('app/components/public/ui/SiteVideo.vue'),app=renderer.createApp({render:()=>vue.h(Player,{video:{src:'/video.mp4',imagePreset:presentation.createMediaRule('video'),presentation:{desktop:{x:50,y:50,zoom:2}}},...state.value})}),root=node('root')
 try{
  app.mount(root);await vue.nextTick()
  const video=all(root).find(item=>item.type==='video')!
  const find=(label:string)=>all(root).find(item=>item.props['aria-label']==='mediaPlayer.'+label)!
  invoke(find('play').props.onClick);await vue.nextTick();expect(video.paused).toBe(false)
  invoke(find('pause').props.onClick);await vue.nextTick();expect(video.paused).toBe(true)
  invoke(find('seek').props.onInput,{target:{value:'30'}});await vue.nextTick();expect(video.currentTime).toBe(30)
  invoke(find('volume').props.onInput,{target:{value:'0.4'}});await vue.nextTick();expect(video.volume).toBe(0.4)
  expect(find('speed')).toBeUndefined();expect(video.playbackRate).toBe(1)
  expect(video.props.controls).toBeUndefined()
  const controls=all(root).find(item=>Object.hasOwn(item.props,'data-video-controls'))!
  expect(controls.props.style).toBeUndefined()
  expect((video.props.style as Record<string,unknown>).scale).toBe('var(--media-zoom)')
  state.value={controls:false,preload:'none','aria-hidden':true};await vue.nextTick()
  expect(all(root).some(item=>Object.hasOwn(item.props,'data-video-controls'))).toBe(false)
  expect(video.props.preload).toBe('none')
  expect(video.props.tabindex).toBe(-1)
  state.value={controls:true,preload:'metadata','aria-hidden':false};await vue.nextTick()
  expect(all(root).some(item=>Object.hasOwn(item.props,'data-video-controls'))).toBe(true)
  expect(video.props.tabindex).toBeUndefined()
 }finally{app.unmount();vi.unstubAllGlobals()}
})

it('preload none 的独立播放器仍可点击播放，背景视频不会获取键盘焦点',async()=>{
 const player=await render('app/components/public/ui/SiteVideo.vue',{video:'/video.mp4',controls:true,preload:'none'})
 expect(player.match(/<button[^>]*aria-label="mediaPlayer.play"[^>]*>/)![0]).not.toContain('disabled')
 const background=await render('app/components/public/ui/SiteVideo.vue',{video:'/video.mp4','aria-hidden':true})
 expect(background).toContain('aria-hidden="true"')
 expect(background.match(/<video[^>]*>/)![0]).toContain('tabindex="-1"')
 expect(background).not.toContain('data-video-controls')
 expect(background).not.toContain('tabindex="0"')
 expect(background).not.toContain('role="group"')
})

it('加载品牌图使用稳定媒体根 class，样式不会因包裹元素变化失效',()=>{
 const source=readFileSync('app/components/public/runtime/layout/BrandLoader.vue','utf8')
 expect(source).toMatch(/<SiteImage[^>]*class="brand-loader-image"/)
 expect(source).toContain('.brand-loader-image {')
 expect(source).not.toContain('.brand-loader-mark img')
})
