import {expect,it} from 'vitest'
import type {SiteLocale} from '../../shared/schemas/admin/site-settings'
import type {CollectionField,ValueField} from '../../app/types/admin/website-section-forms'
import type {LocalizedSections} from '../../app/types/admin/website-section-editors'
import type {SectionContentDefinition} from '../../shared/types/website/section-template'
import {collectionStructureError,changeFormList,changeFormValue,sectionFormLinkErrors} from '../../app/utils/admin/website/section-forms'
import {beginCollectionEdit,finishCollectionEdit,collectionEditorStructureError,moveCollectionRow,removeCollectionRow} from '../../app/utils/admin/website/collection-editor'
const locales:SiteLocale[]=['zh','en','fr','es']
const definition:SectionContentDefinition={mediaSlots:[],fields:{kind:'group',label:'内容',fields:{data:{kind:'group',label:'数据',fields:{items:{kind:'list',label:'条目',max:10,item:{kind:'group',label:'条目',fields:{id:{kind:'text',label:'标识',max:100},title:{kind:'text',label:'标题',max:100},visible:{kind:'boolean',label:'显示'}}}}}}}}}
const field:CollectionField={kind:'collection',label:'条目',path:'data.items',identity:'id',itemLabel:'条目',fields:[{kind:'text',label:'标题',path:'title'},{kind:'boolean',label:'显示',path:'visible',shared:true}]}
function source():LocalizedSections{return Object.fromEntries([...locales,'pt'].map(l=>[l,{data:{items:l==='pt'?[{id:'archived',title:'保留原稿',visible:false}]:[{id:'a',title:l,visible:true},{id:'b',title:l+' B',visible:true}]}}])) as LocalizedSections}
it('未启用语言的独立结构不阻断启用语言，真实不一致仍阻断',()=>{
 const data=source()
 expect(collectionStructureError(data,field.path,field.identity)).not.toBe('')
 expect(collectionStructureError(data,field.path,field.identity,locales)).toBe('')
 ;(data.fr.data.items as unknown[]).reverse()
 expect(collectionStructureError(data,field.path,field.identity,locales)).not.toBe('')
})
it('列表增删排序与共享字段只影响指定语言，停用原稿完整保留',()=>{
 const data=source(),before=structuredClone(data.pt)
 let next=changeFormList(data,'zh',definition,field,'',0,'down',locales)
 next=changeFormValue(next,'zh',field.fields![1] as ValueField,'data.items.0',false,'id',locales)
 for(const locale of locales)expect((next[locale].data.items as Array<{id:string;visible:boolean}>)[0]).toMatchObject({id:'b',visible:false})
 next=changeFormList(next,'zh',definition,field,'',0,'remove',locales)
 next=changeFormList(next,'zh',definition,field,'',-1,'add',locales)
 for(const locale of locales)expect(next[locale].data.items).toHaveLength(2)
 expect(next.pt).toEqual(before)
})
it('表格新增确认与排序删除使用相同语言范围',()=>{
 const data=source(),before=structuredClone(data.pt)
 expect(collectionEditorStructureError(data,field,locales)).toBe('')
 const edit=beginCollectionEdit(data,'zh',definition,field,null,null,locales)
 let next=finishCollectionEdit(data,edit,definition,field,locales)
 next=moveCollectionRow(next,'zh',definition,field,edit.key,'up',locales)
 next=removeCollectionRow(next,'zh',definition,field,edit.key,locales)
 expect(next).toEqual(data)
 expect(next.pt).toEqual(before)
})
it('准备未启用语言时只修改该语言',()=>{
 const data=source()
 const next=changeFormList(data,'pt',definition,field,'',0,'remove',['pt'])
 expect(next.pt.data.items).toEqual([])
 for(const locale of locales)expect(next[locale]).toEqual(data[locale])
})
it('未启用语言的无效草稿链接不阻断启用语言校验',()=>{
 const data=source();data.pt.data.target={type:'custom',value:'bad'}
 const form={key:'test',groups:[{title:'链接',fields:[{kind:'link' as const,label:'链接',path:'data.target'}]}]}
 expect(sectionFormLinkErrors(data,form,locales)).toEqual([])
 expect(sectionFormLinkErrors(data,form,['pt'])).not.toEqual([])
})

it('树形节点增删排序不读取停用语言的不同关系',()=>{
 const node={kind:'tree' as const,label:'节点',fields:{id:{kind:'text' as const,label:'标识',max:100},title:{kind:'text' as const,label:'标题',max:100}}}
 const treeDefinition:SectionContentDefinition={mediaSlots:[],fields:{kind:'group',label:'内容',fields:{data:{kind:'group',label:'数据',fields:{nodes:{kind:'list',label:'节点',item:node}}}}}}
 const treeField:CollectionField={kind:'collection',label:'节点',path:'data.nodes',identity:'id',itemLabel:'节点',tree:{roots:'multiple',childrenField:'children',allowReparent:true,levels:[{identity:'id',itemLabel:'节点',fields:[{kind:'text',label:'标题',path:'title'}]}]}}
 const data=Object.fromEntries([...locales,'pt'].map(l=>[l,{data:{nodes:l==='pt'?[{id:'archived',title:'原稿',children:[]}]:[{id:'a',title:l,children:[]},{id:'b',title:l,children:[]}]}}])) as LocalizedSections
 expect(collectionEditorStructureError(data,treeField,locales)).toBe('')
 expect(collectionEditorStructureError(data,treeField)).not.toBe('')
 const edit=beginCollectionEdit(data,'zh',treeDefinition,treeField,null,null,locales)
 let next=finishCollectionEdit(data,edit,treeDefinition,treeField,locales)
 next=moveCollectionRow(next,'zh',treeDefinition,treeField,edit.key,'up',locales)
 next=removeCollectionRow(next,'zh',treeDefinition,treeField,edit.key,locales)
 expect(next).toEqual(data)
})
