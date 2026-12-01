import {expect,it} from 'vitest'
import {createMediaRule,resolveImagePresentation,dragImageCrop,responsiveMediaStyle} from '../../shared/utils/image-presentation'
import {imagePresentationSchema,imageRuleSchema} from '../../shared/schemas/image-presentation'
import {sectionContentSchema} from '../../shared/schemas/website/section-content'
import {resolveSectionMedia} from '../../app/composables/public/runtime/usePublicPage'
import type {PublicPage} from '../../shared/types/public/website'
it('视频取景支持缩小、双端取景及背景，并在重置时恢复模板默认',()=>{
 const rule={...createMediaRule('video'),defaultCrop:{x:50,y:55,zoom:1 as const}}
 const value={desktop:{x:40,y:65,zoom:0.5},mobile:{x:60,y:20,zoom:1.5},background:'#ffffff'}
 expect(imageRuleSchema.safeParse(rule).success).toBe(true)
 expect(imagePresentationSchema(rule).parse(value)).toEqual(value)
 const style=responsiveMediaStyle(rule,value)
 expect(style).toMatchObject({'--media-desktop-fit':'cover','--media-mobile-fit':'cover','--media-desktop-zoom':0.5,'--media-mobile-zoom':1.5})
 expect(resolveImagePresentation(rule).desktop).toEqual({x:50,y:55,zoom:1})
 expect(resolveImagePresentation(rule).background).toBe('#000000')
 for(const bad of [{desktop:{x:50,y:50,zoom:0.09}},{desktop:{x:50,y:50,zoom:3.01}},{background:'url(https://example.com)'},{background:'#fff;display:none'}])expect(imagePresentationSchema(rule).safeParse(bad).success).toBe(false)
})
it('未开放的新能力仍受模板规则约束',()=>{
 const rule={...createMediaRule('image'),minZoom:1,backgroundEditable:false,background:'transparent'}
 expect(imagePresentationSchema(rule).safeParse({desktop:{x:50,y:50,zoom:0.5}}).success).toBe(false)
 expect(imagePresentationSchema(rule).safeParse({background:'#ffffff'}).success).toBe(false)
})
it('缩小后的画面仍可向拖动方向移动，两轴坐标保持有限',()=>{
 const moved=dragImageCrop({x:50,y:50,zoom:0.5},{x:10,y:10},{width:200,height:100},{width:200,height:100})
 expect(moved).toEqual({x:60,y:70,zoom:0.5})
})
it('视频引用保存规则允许的参数，公开适配保留配置，旧视频仍输出地址',()=>{
 const rule=createMediaRule('video'),reference={mediaId:'2026110214000000001',imagePreset:rule,presentation:{desktop:{x:30,y:40,zoom:0.6}}}
 const field={kind:'media' as const,label:'视频',mediaKind:'video' as const,imagePreset:rule}
 expect(sectionContentSchema(field).safeParse({mediaId:reference.mediaId,presentation:reference.presentation}).success).toBe(true)
 const media:PublicPage['media']={[reference.mediaId]:{id:reference.mediaId,kind:'video',src:'/video.mp4',mime:'video/mp4'}}
 expect(resolveSectionMedia(reference,media)).toEqual({src:'/video.mp4',imagePreset:rule,presentation:reference.presentation})
 expect(resolveSectionMedia({mediaId:reference.mediaId},media)).toBe('/video.mp4')
})

it('已撤销的内容显示模式被剔除，模板决定双端统一基准',()=>{
 const rule=createMediaRule('video'),legacy={desktop:{x:40,y:60,zoom:0.7,fit:'contain' as const},mobile:{x:50,y:50,zoom:1.2,fit:'cover' as const}}
 const value=imagePresentationSchema(rule).parse(legacy)
 expect(value.desktop).toEqual({x:40,y:60,zoom:0.7})
 expect(imageRuleSchema.parse({...rule,fitEditable:true})).not.toHaveProperty('fitEditable')
 expect(responsiveMediaStyle(rule,legacy)).toMatchObject({'--media-desktop-fit':'cover','--media-mobile-fit':'cover'})
 expect(resolveImagePresentation(rule,legacy).desktop).not.toHaveProperty('fit')
})

it('横向原画面在竖向画框中缩小时露出完整内容，而非缩小裁切结果',async()=>{
 const {mediaContentBox}=await import('../../shared/utils/image-presentation')
 const box=mediaContentBox({x:50,y:50,zoom:0.5},'cover',2,1)
 expect(box).toMatchObject({width:'200%',height:'100%',scale:0.5,left:'50%',top:'50%'})
 expect(parseFloat(box.width)*box.scale).toBe(100)
 const tall=mediaContentBox({x:50,y:50,zoom:0.5},'cover',0.5,1)
 expect(tall).toMatchObject({width:'100%',height:'200%',scale:0.5})
})
