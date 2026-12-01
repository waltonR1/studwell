import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import {parse,compileScript} from '@vue/compiler-sfc'
import {renderToString} from '@vue/server-renderer'
import {computed,createSSRApp,defineComponent,h,type Component} from 'vue'
import {transpileModule,ModuleKind} from 'typescript'
import {expect,it} from 'vitest'
import {contentField,fieldPath} from '../../shared/utils/admin/section-form-paths'
import {createMediaRule} from '../../shared/utils/image-presentation'
import {templateConfigurationFields} from '../../app/utils/admin/website/template-configuration'
import type {SectionTemplate} from '../../shared/types/website/section-template'
import type {SectionFormDefinition} from '../../shared/types/admin/section-form'
const cache=new Map<string,Component>(),nativeRequire=createRequire(import.meta.url)
const empty=defineComponent({render:()=>h('div')})
function component(name:string):Component{
 if(cache.has(name))return cache.get(name)!
 const {descriptor}=parse(readFileSync('app/components/admin/website/templates/'+name+'.vue','utf8'),{filename:name+'.vue'})
 const compiled=compileScript(descriptor,{id:name,inlineTemplate:true})
 const source=transpileModule(compiled.content,{compilerOptions:{module:ModuleKind.CommonJS}}).outputText
 const module={exports:{} as {default:Component}}
 new Function('require','module','exports','computed',source)((id:string)=>{
  if(id.includes('utils/image-presentation'))return {createMediaRule}
  if(id.includes('section-form-paths'))return {contentField,fieldPath}
  if(id.includes('template-configuration'))return {templateConfigurationFields}
  if(id==='./ImageRuleFields.vue')return {__esModule:true,default:empty}
  if(id.endsWith('.vue'))return {__esModule:true,default:component(id.slice(2,-4))}
  return nativeRequire(id)
 },module,module.exports,computed)
 cache.set(name,module.exports.default)
 return module.exports.default
}
it('表单分组与字段按实际顺序渲染，修改显示名称不会改写数据字段名称',async()=>{
 const definition:SectionTemplate={key:'fixture',name:'模板名',dataSource:null,allowedPages:'all',mediaSlots:[],fields:{kind:'group',label:'内容容器',fields:{copy:{kind:'group',label:'文字容器',fields:{title:{kind:'text',label:'合同标题',max:200}}},video:{kind:'media',label:'背景视频',mediaKind:'video'}}}}
 const editor:SectionFormDefinition={key:'fixture',groups:[{title:'实际分组',fields:[{kind:'text',label:'可见标语',path:'copy.title'},{kind:'media',label:'背景视频',path:'video',mediaKind:'video'}]}]}
 const updates:Array<{value:unknown;set:(value:unknown)=>void}>=[]
 let changes=0
 const input=defineComponent({props:['modelValue'],emits:['update:modelValue'],setup:(props,{emit})=>{updates.push({value:props.modelValue,set:value=>emit('update:modelValue',value)});return()=>h('input',{value:props.modelValue})}})
 const app=createSSRApp({render:()=>h(component('FormConfiguration'),{definition,editor,onChange:()=>changes++})})
 app.component('UInput',input);app.component('AdminCommonSelectField',input);app.component('AdminCommonSwitchField',empty)
 const html=await renderToString(app)
 expect(html.indexOf('实际分组')).toBeLessThan(html.indexOf('可见标语'))
 expect(html.indexOf('可见标语')).toBeLessThan(html.indexOf('背景视频'))
 expect(html).toContain('高级：数据分组规则与未直接展示字段')
 updates.find(update=>update.value==='可见标语')!.set('新的显示名称')
 expect(editor.groups[0]!.fields[0]!.label).toBe('新的显示名称')
 expect(contentField(definition,'copy.title')!.label).toBe('合同标题')
 updates.find(update=>update.value==='text')!.set('textarea')
 expect(editor.groups[0]!.fields[0]).toMatchObject({kind:'textarea',rows:4,path:'copy.title'})
 expect(changes).toBe(2)
})
