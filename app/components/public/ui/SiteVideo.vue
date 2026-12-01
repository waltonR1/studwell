<!-- 取景只作用于视频画面，封面和播放控制栏各自保持固定画框。 -->
<script setup lang="ts">
import {computed,ref,useAttrs,watch,onMounted,onBeforeUnmount} from 'vue'
import type {StyleValue} from 'vue'
import {Play,Pause,Volume2,VolumeX,Maximize,Minimize,PictureInPicture2} from 'lucide-vue-next'
import type {DisplayImage,DisplayVideo} from '~/types/public/runtime/media'
import SiteImage from './SiteImage.vue'
import {resolveImagePresentation,responsiveMediaStyle} from '#shared/utils/image-presentation'
defineOptions({inheritAttrs:false})
const props=defineProps<{video:string|DisplayVideo;src?:string;posterImage?:DisplayImage}>()
const attrs=useAttrs(),element=ref<HTMLVideoElement|null>(null),frameElement=ref<HTMLElement|null>(null)
defineExpose({element})
const {t}=useI18n()
const labels=computed(()=>({controls:t('mediaPlayer.controls'),play:t('mediaPlayer.play'),pause:t('mediaPlayer.pause'),seek:t('mediaPlayer.seek'),mute:t('mediaPlayer.mute'),unmute:t('mediaPlayer.unmute'),volume:t('mediaPlayer.volume'),fullscreen:t('mediaPlayer.fullscreen'),exitFullscreen:t('mediaPlayer.exitFullscreen'),pip:t('mediaPlayer.pip'),error:t('mediaPlayer.error')}))
const reference=computed(()=>typeof props.video==='string'?{src:props.video}:props.video)
const controlled=()=>Object.hasOwn(attrs,'controls')&&attrs.controls!==false&&attrs.controls!==null
const videoAttrs=()=>Object.fromEntries(Object.entries(attrs).filter(([key])=>!['class','style','controls','aria-hidden'].includes(key)))
const hidden=()=>attrs['aria-hidden']===true||attrs['aria-hidden']==='true'
const mediaRatio=ref(0),frameRatio=ref(0),ready=ref(false),started=ref(false),playing=ref(false),duration=ref(0),currentTime=ref(0),volume=ref(1),muted=ref(false),fullscreen=ref(false),pipAvailable=ref(false),failed=ref(false)
let observer:ResizeObserver|undefined
watch(frameElement,frame=>{
 observer?.disconnect()
 if(!frame)return
 const measure=()=>{const rect=frame.getBoundingClientRect();if(rect.width>0&&rect.height>0)frameRatio.value=rect.width/rect.height}
 measure();if(element.value)captureMedia(element.value)
 if(typeof ResizeObserver!=='undefined'){observer=new ResizeObserver(measure);observer.observe(frame)}
})
watch(()=>props.src??reference.value.src,()=>{mediaRatio.value=0;ready.value=false;started.value=false;playing.value=false;failed.value=false;currentTime.value=0;duration.value=0})
function sync(){
 const video=element.value;if(!video)return
 playing.value=!video.paused&&!video.ended
 if(playing.value)started.value=true
 currentTime.value=Number.isFinite(video.currentTime)?video.currentTime:0
 duration.value=Number.isFinite(video.duration)?video.duration:0
 volume.value=video.volume;muted.value=video.muted
}
function captureMedia(video:HTMLVideoElement){if(video.videoWidth&&video.videoHeight){mediaRatio.value=video.videoWidth/video.videoHeight;ready.value=true;sync()}}
function metadata(){if(element.value)captureMedia(element.value)}
function ended(){started.value=false;sync()}
function updateFullscreen(){fullscreen.value=typeof document!=='undefined'&&document.fullscreenElement===frameElement.value}
onMounted(()=>{if(typeof document==='undefined')return;pipAvailable.value=typeof document!=='undefined'&&document.pictureInPictureEnabled&&!!element.value?.requestPictureInPicture&&!attrs.disablePictureInPicture;document.addEventListener('fullscreenchange',updateFullscreen)})
onBeforeUnmount(()=>{observer?.disconnect();if(typeof document!=='undefined')document.removeEventListener('fullscreenchange',updateFullscreen)})
async function toggle(){const video=element.value;if(!video)return;failed.value=false;try{if(video.paused)await video.play();else video.pause();sync()}catch{failed.value=true}}
function seek(value:number){const video=element.value;if(!video||!Number.isFinite(value)||!duration.value)return;video.currentTime=Math.max(0,Math.min(duration.value,value));sync()}
function setVolume(value:number){const video=element.value;if(!video)return;video.volume=Math.max(0,Math.min(1,value));if(value>0)video.muted=false;sync()}
function toggleMute(){if(element.value){element.value.muted=!element.value.muted;sync()}}
async function toggleFullscreen(){const frame=frameElement.value;if(!frame||typeof document==='undefined')return;try{if(document.fullscreenElement===frame)await document.exitFullscreen();else await frame.requestFullscreen();updateFullscreen();failed.value=false}catch(error){console.warn('[SiteVideo] Fullscreen failed',error);failed.value=true}}
async function togglePip(){const video=element.value;if(!video||!pipAvailable.value)return;try{if(document.pictureInPictureElement===video)await document.exitPictureInPicture();else await video.requestPictureInPicture()}catch{failed.value=true}}
function keydown(event:KeyboardEvent){
 if(!controlled()||event.target!==event.currentTarget)return
 const key=event.key.toLowerCase()
 if(![' ','k','arrowleft','arrowright','arrowup','arrowdown','m','f'].includes(key))return
 event.preventDefault()
 if(key===' '||key==='k')void toggle()
 else if(key==='arrowleft'||key==='arrowright')seek(currentTime.value+(key==='arrowleft'?-5:5))
 else if(key==='arrowup'||key==='arrowdown')setVolume(volume.value+(key==='arrowup'?0.05:-0.05))
 else if(key==='m')toggleMute()
 else void toggleFullscreen()
}
function time(value:number){const seconds=Math.floor(Math.max(0,value));return Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0')}
const dimensions=computed(()=>mediaRatio.value>0&&frameRatio.value>0?{mediaRatio:mediaRatio.value,frameRatio:frameRatio.value}:undefined)
const preset=computed(()=>reference.value.imagePreset)
const settings=computed(()=>preset.value?resolveImagePresentation(preset.value,reference.value.presentation):undefined)
const style=computed(()=>preset.value?responsiveMediaStyle(preset.value,reference.value.presentation,dimensions.value):undefined)
const frameStyle=computed(()=>({background:settings.value?.background??'transparent','--video-desktop-ratio':preset.value?.desktopRatio??props.posterImage?.imagePreset?.desktopRatio,'--video-mobile-ratio':preset.value?.mobileRatio??props.posterImage?.imagePreset?.mobileRatio}))
</script>
<template>
 <span ref="frameElement" class="site-video-frame" :class="attrs.class" :style="[attrs.style as StyleValue,frameStyle]" :role="controlled()?'group':undefined" :aria-label="controlled()?String(attrs['aria-label']??labels.controls):undefined" :tabindex="controlled()?0:undefined" :aria-hidden="hidden()||undefined" @keydown="keydown">
  <video ref="element" v-bind="videoAttrs()" :src="src===''?undefined:src??reference.src" :style="style" class="site-video-element" :tabindex="hidden()?-1:undefined" @error="failed=true;ready=false" @loadedmetadata="metadata" @timeupdate="sync" @play="sync" @pause="sync" @ended="ended" @volumechange="sync" @durationchange="sync" />
  <SiteImage v-if="posterImage&&!started" class="site-video-poster" :image="posterImage" alt="" aria-hidden="true" />
  <span v-if="controlled()" class="site-video-controls" data-video-controls>
   <button type="button" :aria-label="playing?labels.pause:labels.play" :title="playing?labels.pause:labels.play" :disabled="!reference.src&&!src" @click="toggle"><Pause v-if="playing" :size="18" aria-hidden="true"/><Play v-else :size="18" aria-hidden="true"/></button>
   <input class="site-video-seek" type="range" min="0" :max="duration||0" step="0.1" :value="currentTime" :aria-label="labels.seek" :aria-valuetext="time(currentTime)+' / '+time(duration)" :disabled="!ready||!duration" @input="seek(Number(($event.target as HTMLInputElement).value))" />
   <span class="site-video-time">{{ time(currentTime) }} / {{ time(duration) }}</span>
   <button type="button" :aria-label="muted?labels.unmute:labels.mute" :title="muted?labels.unmute:labels.mute" :disabled="!ready" @click="toggleMute"><VolumeX v-if="muted||!volume" :size="18" aria-hidden="true"/><Volume2 v-else :size="18" aria-hidden="true"/></button>
   <input class="site-video-volume" type="range" min="0" max="1" step="0.05" :value="muted?0:volume" :aria-label="labels.volume" :disabled="!ready" @input="setVolume(Number(($event.target as HTMLInputElement).value))" />
   <button v-if="pipAvailable" type="button" :aria-label="labels.pip" :title="labels.pip" :disabled="!ready" @click="togglePip"><PictureInPicture2 :size="18" aria-hidden="true"/></button>
   <button type="button" :aria-label="fullscreen?labels.exitFullscreen:labels.fullscreen" :title="fullscreen?labels.exitFullscreen:labels.fullscreen" :disabled="!ready" @click="toggleFullscreen"><Minimize v-if="fullscreen" :size="18" aria-hidden="true"/><Maximize v-else :size="18" aria-hidden="true"/></button>
  </span>
  <span v-if="failed" class="site-video-error" role="alert">{{ labels.error }}</span>
 </span>
</template>
<style scoped>
:where(.site-video-frame) { display:block; position:relative; overflow:hidden; aspect-ratio:var(--video-desktop-ratio,auto); }
.site-video-element { display:block; width:100%; height:100%; object-fit:cover; object-position:var(--video-default-position,50% 50%); --media-fit:var(--media-desktop-fit); --media-position:var(--media-desktop-position); --media-offset:var(--media-desktop-offset); --media-zoom:var(--media-desktop-zoom); --media-width:var(--media-desktop-width); --media-height:var(--media-desktop-height); --media-left:var(--media-desktop-left); --media-top:var(--media-desktop-top); --media-translate:var(--media-desktop-translate); --media-transformOrigin:var(--media-desktop-transformOrigin); }
.site-video-frame :deep(.site-video-poster) { position:absolute; inset:0; width:100%; height:100%; z-index:1; pointer-events:none; }
.site-video-controls { position:absolute; inset:auto 0 0; z-index:2; display:flex; align-items:center; gap:8px; padding:14px 10px 8px; color:#fff; background:linear-gradient(transparent,#000c); font-size:12px; }
.site-video-controls button { display:grid; place-items:center; flex:none; width:30px; height:30px; padding:0; color:inherit; background:transparent; border:0; cursor:pointer; }
.site-video-controls button:disabled { opacity:.5; cursor:default; }
.site-video-controls button:focus-visible,.site-video-controls input:focus-visible { outline:2px solid #fff; outline-offset:2px; }
.site-video-controls input { min-width:0; accent-color:#fff; }
.site-video-seek { flex:1; width:0; }
.site-video-volume { width:58px; }
.site-video-time { flex:none; font-variant-numeric:tabular-nums; }
.site-video-error { position:absolute; inset:12px 12px auto; z-index:3; padding:8px; color:#fff; background:#000b; }
.site-video-frame:fullscreen { width:100vw; height:100dvh; aspect-ratio:auto; background:#000; }
@media(max-width:767px){:where(.site-video-frame){aspect-ratio:var(--video-mobile-ratio,auto)}.site-video-element{--media-fit:var(--media-mobile-fit);--media-position:var(--media-mobile-position);--media-offset:var(--media-mobile-offset);--media-zoom:var(--media-mobile-zoom);--media-width:var(--media-mobile-width);--media-height:var(--media-mobile-height);--media-left:var(--media-mobile-left);--media-top:var(--media-mobile-top);--media-translate:var(--media-mobile-translate);--media-transformOrigin:var(--media-mobile-transformOrigin)}.site-video-volume{display:none}.site-video-controls{gap:4px;padding-inline:6px}}
</style>
