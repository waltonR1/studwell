<!-- 页面通过外框 class 控制布局，公共组件只处理框内取景；原图分支保持单个 img。 -->
<script setup lang="ts">
import type {StyleValue} from 'vue'
import {useAttrs,ref,watch,onBeforeUnmount} from 'vue'
import type { DisplayImage } from '~/types/public/runtime/media'
import { resolveContentLocale } from '~/utils/public/runtime/locale'
import type {ImageRule,ImagePresentation} from '#shared/types/image-presentation'
import {containImageOffset,resolveImagePresentation,responsiveMediaStyle} from '#shared/utils/image-presentation'
const props = defineProps<{
  image: DisplayImage
  naturalSize?: boolean
  optimized?: boolean
  alt?: string
  width?: string | number
  height?: string | number
  imagePreset?:ImageRule
  presentation?:ImagePresentation
}>()
defineOptions({inheritAttrs:false})
const frameElement=ref<HTMLElement|null>(null),mediaRatio=ref(0),frameRatio=ref(0)
let observer:ResizeObserver|undefined
watch(frameElement,element=>{
 observer?.disconnect()
 if(!element)return
 const measure=()=>{const rect=element.getBoundingClientRect();if(rect.width>0&&rect.height>0)frameRatio.value=rect.width/rect.height}
 measure();const media=element.querySelector('img,video') as HTMLImageElement|HTMLVideoElement|null;if(media)captureMedia(media);if(typeof ResizeObserver!=='undefined'){observer=new ResizeObserver(measure);observer.observe(element)}
})
onBeforeUnmount(()=>observer?.disconnect())
function metadata(event:Event){captureMedia(event.target as HTMLImageElement|HTMLVideoElement)}
function captureMedia(media:HTMLImageElement|HTMLVideoElement){const width='videoWidth' in media?media.videoWidth:media.naturalWidth,height='videoHeight' in media?media.videoHeight:media.naturalHeight;if(width&&height)mediaRatio.value=width/height}
const dimensions=computed(()=>mediaRatio.value>0&&frameRatio.value>0?{mediaRatio:mediaRatio.value,frameRatio:frameRatio.value}:undefined)
const attrs=useAttrs()
const { locale } = useI18n()
const description = computed(() => props.alt ?? (typeof props.image.alt === 'string' ? props.image.alt : props.image.alt[resolveContentLocale(locale.value)]))
const preset=computed(()=>props.imagePreset??props.image.imagePreset)
const settings=computed(()=>preset.value?resolveImagePresentation(preset.value,props.presentation??props.image.presentation):null)
const presentationStyle=computed(()=>{
 const value=settings.value
 if(!value)return undefined
 const rule=preset.value!
 const fit='fit'in rule?rule.fit:'cover'
 if(rule.fit==='contain')return {'--image-desktop-zoom':value.desktop.zoom,'--image-mobile-zoom':value.mobile.zoom,
  '--image-desktop-offset':containImageOffset(value.desktop),'--image-mobile-offset':containImageOffset(value.mobile),
  objectFit:fit,objectPosition:'center',transformOrigin:'center',translate:'var(--image-offset)',scale:'var(--image-zoom)',opacity:value.opacity,
  filter:`brightness(${value.brightness}) var(--image-extra-filter, brightness(1))`}
 return {'--image-desktop-position':`${value.desktop.x}% ${value.desktop.y}%`,'--image-mobile-position':`${value.mobile.x}% ${value.mobile.y}%`,'--image-desktop-zoom':value.desktop.zoom,'--image-mobile-zoom':value.mobile.zoom,objectFit:fit as 'cover'|'contain',objectPosition:'var(--image-position)',scale:'var(--image-zoom)',transformOrigin:'var(--image-position)',opacity:value.opacity,filter:`brightness(${value.brightness}) var(--image-extra-filter, brightness(1))`}
})
const framed=computed(()=>!!settings.value&&(settings.value.desktop.zoom<1||settings.value.mobile.zoom<1||settings.value.background!==undefined))
const intrinsicRatio=computed(()=>mediaRatio.value||(Number(props.width??props.image.width)/Number(props.height??props.image.height))||preset.value?.desktopRatio)
watch(()=>props.image.src,()=>{mediaRatio.value=0},{flush:'sync'})
const frameStyle=computed(()=>preset.value?{'--frame-desktop-ratio':props.naturalSize?intrinsicRatio.value:preset.value.desktopRatio,'--frame-mobile-ratio':props.naturalSize?intrinsicRatio.value:preset.value.mobileRatio,background:settings.value?.background??'transparent'}:undefined)
const framedStyle=computed(()=>preset.value?responsiveMediaStyle(preset.value,props.presentation??props.image.presentation,dimensions.value):undefined)
const contentAttrs=()=>Object.fromEntries(Object.entries(attrs).filter(([key])=>key!=='class'&&key!=='style'))
const presentationAttrs=()=>({...attrs,...(settings.value?{class:[attrs.class,'site-image-presented'],style:[attrs.style,presentationStyle.value]}:{})})
</script>

<template>
  <span v-if="framed" ref="frameElement" class="site-image-frame" :class="attrs.class" :style="[frameStyle,attrs.style as StyleValue]">
   <NuxtImg v-if="optimized" v-bind="contentAttrs()" class="site-image-framed" :src="image.src" :alt="description" :width="width??image.width" :height="height??image.height" :srcset="image.srcSet" :style="framedStyle" @load="metadata" />
   <img v-else v-bind="contentAttrs()" class="site-image-framed" :src="image.src" :alt="description" :width="width??image.width" :height="height??image.height" :srcset="image.srcSet" :style="framedStyle" @load="metadata">
  </span>
  <NuxtImg v-else-if="optimized" :src="image.src" :alt="description" :width="width ?? image.width" :height="height ?? image.height" :srcset="image.srcSet" v-bind="presentationAttrs()" />
  <img v-else :src="image.src" :alt="description" :width="width ?? image.width" :height="height ?? image.height" :srcset="image.srcSet" v-bind="presentationAttrs()">
</template>

<style scoped>
:where(.site-image-frame) { display:inline-block; position:relative; overflow:hidden; width:100%; height:100%; aspect-ratio:var(--frame-desktop-ratio); vertical-align:middle; }
.site-image-frame :deep(.site-image-framed) { position:absolute; inset:0; display:block; width:100%; height:100%; --media-fit:var(--media-desktop-fit); --media-position:var(--media-desktop-position); --media-offset:var(--media-desktop-offset); --media-zoom:var(--media-desktop-zoom); --media-width:var(--media-desktop-width); --media-height:var(--media-desktop-height); --media-left:var(--media-desktop-left); --media-top:var(--media-desktop-top); --media-translate:var(--media-desktop-translate); --media-transformOrigin:var(--media-desktop-transformOrigin); }
@media(max-width:767px){:where(.site-image-frame){aspect-ratio:var(--frame-mobile-ratio)}.site-image-frame :deep(.site-image-framed){--media-fit:var(--media-mobile-fit);--media-position:var(--media-mobile-position);--media-offset:var(--media-mobile-offset);--media-zoom:var(--media-mobile-zoom)}}
.site-image-presented { --image-position:var(--image-desktop-position); --image-zoom:var(--image-desktop-zoom); --image-offset:var(--image-desktop-offset); }
@media(max-width:767px) { .site-image-presented { --image-position:var(--image-mobile-position); --image-zoom:var(--image-mobile-zoom); --image-offset:var(--image-mobile-offset); } }
@media(max-width:767px){.site-image-frame :deep(.site-image-framed){--media-width:var(--media-mobile-width);--media-height:var(--media-mobile-height);--media-left:var(--media-mobile-left);--media-top:var(--media-mobile-top);--media-translate:var(--media-mobile-translate);--media-transformOrigin:var(--media-mobile-transformOrigin)}}
</style>
