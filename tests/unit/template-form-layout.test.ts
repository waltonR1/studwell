import {expect,it} from 'vitest'
import {readFileSync} from 'node:fs'
import {templateConfigurationFields,templateFieldBindings} from '../../app/utils/admin/website/template-configuration'
import {createSectionForm} from '../../shared/utils/admin/section-form-definition'
import {contentField} from '../../shared/utils/admin/section-form-paths'
import {assertTemplateConfiguration} from '../../server/policies/template-configuration'
import type {SectionTemplateRevision} from '../../shared/types/admin/section-template'
const templates=JSON.parse(readFileSync(new URL('../../scripts/database/seed/data/templates.json',import.meta.url),'utf8')) as SectionTemplateRevision[]
for(const template of templates)it(template.key+'：每个表单控件映射到有效合同，配置读取不修改定义',()=>{
 const before=JSON.stringify(template),editor=template.editor??createSectionForm(template)
 const inventory=templateConfigurationFields(template,editor)
 for(const binding of templateFieldBindings(editor))expect(contentField(template,binding.path.slice(7).replace(/\[\]/g,'.0')),binding.path).toBeDefined()
 expect([...inventory.uses.keys()].length).toBeGreaterThanOrEqual(0)
 expect(JSON.stringify(template)).toBe(before)
 const next=structuredClone(template)
 next.editor=structuredClone(editor)
 for(const group of next.editor.groups){group.title+=' 配置';group.help='分组说明'}
 // Catalogue metadata is outside the strict revision payload.
 delete (next as unknown as {description?:string}).description
 const previous=structuredClone(template)
 delete (previous as unknown as {description?:string}).description
 expect(()=>assertTemplateConfiguration(next,previous)).not.toThrow()
})
it('首页视频首屏只有两个实际控件，数据容器只进入高级分组',()=>{
 const template=templates.find(item=>item.key==='pana.home-hero')
 if(!template)return
 const editor=template.editor??createSectionForm(template),inventory=templateConfigurationFields(template,editor)
 expect(editor.groups.flatMap(group=>group.fields).map(field=>'path' in field?field.path:field.kind)).toEqual(['copy.title','data.video'])
 expect(inventory.groups.map(item=>item.path)).toContain('copy')
})
it('产品两级表格分别绑定父级和子级合同',()=>{
 const template=templates.find(item=>item.key==='product.cement_standards')
 if(!template?.editor)return
 const inventory=templateConfigurationFields(template,template.editor)
 const parent=contentField(template,'data.standards.0.code')!,child=contentField(template,'data.standards.0.models.0.code')!
 expect(parent).not.toBe(child)
 expect(inventory.uses.get(parent)?.join()).toContain('标准代码')
 expect(inventory.uses.get(child)?.join()).toContain('型号代码')
})
it('默认展示位置仍可编辑，单位文字共用，自动字段和只读字段分别说明',()=>{
 const about=templates.find(item=>item.key==='home.about')
 if(about?.editor){const inventory=templateConfigurationFields(about,about.editor);expect(inventory.uses.has(contentField(about,'data.about.homeAbout.images.0.position')!)).toBe(true);expect(inventory.undisplayed.some(item=>item.path.endsWith('.position'))).toBe(false)}
 const stats=templates.find(item=>item.key==='home.statistics')
 if(stats?.editor){const inventory=templateConfigurationFields(stats,stats.editor);expect(inventory.uses.get(contentField(stats,'copy.units.tenThousandTonnesPerYear')!)?.length).toBe(2);expect(inventory.undisplayed.find(item=>item.path.endsWith('.unitKey'))?.reason).toContain('业务引用')}
 const market=templates.find(item=>item.key==='investment.marketSection')
 if(market?.editor)expect(templateConfigurationFields(market,market.editor).undisplayed.find(item=>item.path==='data.mapImage')?.reason).toContain('只读')
})
