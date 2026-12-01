import type {SectionContentDefinition,SectionField} from '#shared/types/website/section-template'
import {contentField} from '#shared/utils/admin/section-form-paths'
import type {FormField,SectionFormDefinition} from '#shared/types/admin/section-form'
import {fieldPath} from '#shared/utils/admin/section-form-paths'

// 将表单控件绑定到内容字段；集合下标统一为 []，固定行与树层级保留各自上下文。
export function templateFieldBindings(editor:SectionFormDefinition|null){
 const result:Array<{path:string;context:string;target:FormField}>=[]
 const normalize=(path:string)=>'fields.'+path.replace(/\.\d+(?=\.|$)/g,'[]')
 function visit(fields:FormField[],base='',context=''){
  for(const field of fields){
   if(field.kind==='slot'||field.kind==='bannerImages')continue
   const path=fieldPath(field,base)
   if(!result.some(binding=>binding.target===field&&binding.path===normalize(path)))result.push({path:normalize(path),context:context?context+' / '+field.label:field.label,target:field})
   if(field.kind!=='collection')continue
   const item=field.tree?.roots==='single'?path:path+'.0'
   visit(field.fields??[],item,context)
   for(const row of field.fixedRows??[])visit(row.fields,item,row.label)
   for(const [index,level] of (field.tree?.levels??[]).entries()){
    visit(level.fields,item+('.'+field.tree!.childrenField+'.0').repeat(index),level.itemLabel)
   }
  }
 }
 for(const group of editor?.groups??[])visit(group.fields,'',group.title)
 return result
}

// 仅列出表单已有的展示文字；默认内容、绑定值及字段结构不参与编辑。
export function templateEditorLabels(value:unknown){
 const result:Array<{path:string;key:string;target:Record<string,unknown>}>=[]
 function visit(value:unknown,path:string){
  if(!value||typeof value!=='object')return
  if(Array.isArray(value)){value.forEach((item,index)=>visit(item,path+'.'+index));return}
  for(const [key,child] of Object.entries(value)){
   if(['defaults','bindings'].includes(key))continue
   if(['label','help','title','nameLabel','itemLabel','titleFallback'].includes(key)&&typeof child==='string')result.push({path:path+'.'+key,key,target:value as Record<string,unknown>})
   else visit(child,path+'.'+key)
  }
 }
 visit(value,'editor')
 return result
}

// 按原表单分组展示文字，保留固定条目等祖先名称，避免同名控件难以区分。
export function templateEditorGroups(editor:unknown){
 if(!editor||typeof editor!=='object'||!Array.isArray((editor as {groups?:unknown}).groups))return []
 return (editor as {groups:Array<Record<string,unknown>>}).groups.map((group,index)=>({
  path:`editor.groups.${index}`,
  title:String(group.title??'表单分组'),
  entries:templateEditorLabels(group).map(entry=>{
   const names:string[]=[]
   let node:unknown=group
   for(const part of entry.path.split('.').slice(1,-1)){
    node=node&&typeof node==='object'?(node as Record<string,unknown>)[part]:undefined
    const label=node&&typeof node==='object'?(node as {label?:unknown}).label:undefined
    if(typeof label==='string'&&label!==group.title&&label!==names.at(-1))names.push(label)
   }
   return {...entry,path:`editor.groups.${index}`+entry.path.slice('editor'.length),context:names.join(' / ')}
  }),
 }))
}

// 同一个表单项目的名称、说明放在一起；用结构路径区分同名项目，不依赖可修改的显示文字。
export function templateEditorSections(entries:ReturnType<typeof templateEditorGroups>[number]['entries']){
 const sections:Array<{path:string;title:string;entries:typeof entries}>=[]
 for(const entry of entries){
  const path=entry.path.slice(0,entry.path.lastIndexOf('.'))
  let section=sections.find(item=>item.path===path)
  if(!section){
   section={path,title:entry.context||'分组设置',entries:[]}
   sections.push(section)
  }
  section.entries.push(entry)
 }
 return sections
}

// 依据表单声明标注用途，不能将所有未展示字段一律视为系统字段。
export function templateConfigurationFields(definition:SectionContentDefinition,editor:SectionFormDefinition){
 const uses=new Map<object,string[]>(),notes=new Map<object,string[]>(),groups:Array<{path:string;field:SectionField}>=[]
 const add=(map:Map<object,string[]>,path:string,label:string)=>{
  const field=contentField(definition,path)
  if(field)map.set(field,[...new Set([...(map.get(field)??[]),label])])
 }
 function visit(fields:FormField[],base='',context=''){
  for(const field of fields){
   if(field.kind==='slot')continue
   const path=fieldPath(field,base),label=context+' / '+field.label
   add(uses,path,label)
   if(field.kind==='bannerImages'){
    add(uses,path+'.0.'+field.imagePath,label+' / 图片与封面')
    if(field.videoPath)add(uses,field.videoPath,label+' / 视频')
    add(notes,path+'.0.'+field.identityPath,'横幅条目标识，由媒体控件维护')
    for(const key of Object.keys(field.defaults))add(notes,path+'.0.'+key,'横幅引用默认值；不作为独立文案输入')
   }else if(field.kind==='collection'){
    const item=field.tree?.roots==='single'?path:path+'.0'
    if(field.identity)add(notes,item+'.'+field.identity,field.fixedRows?'固定业务标识；通过模板绑定内容':'条目标识；新增时自动生成')
    visit(field.fields??[],item,label)
    for(const row of field.fixedRows??[]){
     for(const key of Object.keys(row.bindings??{}))add(notes,item+'.'+key,'固定条目的业务引用；显示文字在对应控件维护')
     visit(row.fields,item,label+' / '+row.label)
    }
    for(const [index,level] of (field.tree?.levels??[]).entries()){
     const node=item+('.'+field.tree!.childrenField+'.0').repeat(index)
     if(level.identity)add(notes,node+'.'+level.identity,'节点标识；新增节点时自动生成')
     visit(level.fields,node,label+' / '+level.itemLabel)
    }
   }else if(field.deriveTelephone)add(notes,path.split('.').slice(0,-1).concat('href').join('.'),'拨号链接，根据电话号码自动生成')
  }
 }
 for(const group of editor.groups)visit(group.fields,'',group.title)
 for(const path of editor.readOnlyPaths??[])add(notes,path,'模板声明为只读；需结合组件用途判断是否重复或遗留')
 const undisplayed:Array<{path:string;field:SectionField;reason:string}>=[]
 function structure(field:SectionField,path:string){
  if(field.kind==='group'||field.kind==='tree'){
   if(field.kind==='group')groups.push({path,field})
   for(const [key,child] of Object.entries(field.fields))structure(child,path?path+'.'+key:key)
  }else if(field.kind==='list')structure(field.item,path+'.0')
  else if(!uses.has(field))undisplayed.push({path,field,reason:notes.get(field)?.join('；')??'没有直接输入控件；需判断用途，不自动开放或归为系统字段'})
 }
 structure(definition.fields,'')
 return {uses,groups,undisplayed}
}
