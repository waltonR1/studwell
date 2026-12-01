import {expect,it} from 'vitest'
import {templateFieldBindings} from '../../app/utils/admin/website/template-configuration'
import type {SectionFormDefinition} from '../../shared/types/admin/section-form'
it('集合相对路径、固定行与绝对路径映射到对应内容字段并保留引用',()=>{
 const editor:SectionFormDefinition={key:'test',groups:[{title:'内容',fields:[{kind:'collection',label:'条目',path:'data.items',itemLabel:'项',fixedRows:[{key:'first',label:'第一项',fields:[{kind:'text',label:'标题',path:'title'},{kind:'text',label:'共享',path:'copy.title',absolute:true}]}]}]}]}
 const bindings=templateFieldBindings(editor)
 expect(bindings.map(item=>item.path)).toEqual(['fields.data.items','fields.data.items[].title','fields.copy.title'])
 expect(bindings[1]!.context).toContain('第一项')
 bindings[1]!.target.label='新标题'
 expect(editor.groups[0]!.fields[0]!.kind==='collection'&&editor.groups[0]!.fields[0]!.fixedRows![0]!.fields[0]!.label).toBe('新标题')
})
it('树各层保留实际子节点路径，重复引用不重复展示',()=>{
 const title={kind:'text' as const,label:'标题',path:'title'}
 const editor:SectionFormDefinition={key:'tree',groups:[{title:'树',fields:[{kind:'collection',label:'节点',path:'data.nodes',itemLabel:'节点',fields:[title],tree:{roots:'multiple',childrenField:'children',allowReparent:false,levels:[{itemLabel:'一级',fields:[title]},{itemLabel:'二级',fields:[{...title}]}]}}]}]}
 expect(templateFieldBindings(editor).map(item=>item.path)).toEqual(['fields.data.nodes','fields.data.nodes[].title','fields.data.nodes[].children[].title'])
 expect(templateFieldBindings(null)).toEqual([])
})
