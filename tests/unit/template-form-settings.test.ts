import {expect, it} from 'vitest'
import {sectionTemplateRevisionSchema} from '../../shared/schemas/admin/section-template'
import {assertTemplateConfiguration} from '../../server/policies/template-configuration'
import {createSectionForm} from '../../shared/utils/admin/section-form-definition'
import {resolveSectionForm} from '../../app/utils/admin/website/section-form-definition'

const fixture = () => sectionTemplateRevisionSchema.parse({
  key: 'fixture.text', name: '文本模板', allowedPages: 'all', dataSource: null,
  fields: {kind: 'group', label: '内容', fields: {title: {kind: 'text', label: '标题', max: 100}}},
  mediaSlots: [], editor: null, preview: {pageKey: 'preview'},
  publicRendererId: 'fixture.text', previewRendererId: 'fixture.text',
})

it('未设置显式布局时仍允许调整最大字数并使用自动控件', () => {
  const original = fixture(), next = structuredClone(original)
  next.fields.fields!.title!.max = 4000
  expect(() => assertTemplateConfiguration(next, original)).not.toThrow()
  expect(resolveSectionForm(next).groups[0]!.fields[0]).toMatchObject({kind: 'textarea'})
})

it('自动表单可显式配置多行输入及行数，不改变字段合同或内容', () => {
  const original = fixture(), next = structuredClone(original)
  next.editor = createSectionForm(original)
  const field = next.editor.groups[0]!.fields[0]!
  if (field.kind !== 'text') throw Error('Expected a text input')
  field.kind = 'textarea'
  field.rows = 6
  expect(() => assertTemplateConfiguration(next, original)).not.toThrow()
  expect(resolveSectionForm(next).groups[0]!.fields[0]).toMatchObject({kind: 'textarea', rows: 6, path: 'title'})
  expect(next.fields).toEqual(original.fields)
  const saved = sectionTemplateRevisionSchema.parse(JSON.parse(JSON.stringify(next)))
  expect(() => assertTemplateConfiguration(saved, original)).not.toThrow()
  expect(resolveSectionForm(saved).groups[0]!.fields[0]).toMatchObject({kind: 'textarea', rows: 6})
})

it('自定义表单允许单行多行互换，拒绝更换数据类型或字段绑定', () => {
  const original = fixture()
  original.editor = createSectionForm(original)
  const next = structuredClone(original)
  const field = next.editor!.groups[0]!.fields[0]!
  if (field.kind !== 'text') throw Error('Expected a text input')
  field.kind = 'textarea'
  field.rows = 4
  expect(() => assertTemplateConfiguration(next, original)).not.toThrow()
  field.kind = 'text'
  expect(() => assertTemplateConfiguration(next, original)).not.toThrow()
  field.path = 'other'
  expect(() => assertTemplateConfiguration(next, original)).toThrow()
  field.path = 'title'
  field.kind = 'number'
  expect(() => assertTemplateConfiguration(next, original)).toThrow()
})

it.each([1, 21, 2.5, NaN])('多行行数拒绝非法值 %s', rows => {
  const definition = fixture()
  definition.editor = createSectionForm(definition)
  const field = definition.editor.groups[0]!.fields[0]!
  if (field.kind !== 'text') throw Error('Expected a text input')
  field.kind = 'textarea'
  field.rows = rows
  expect(() => assertTemplateConfiguration(definition)).toThrow()
})

it('允许嵌套列表的文本控件设置，但不开放列表类型切换', () => {
  const original = fixture()
  original.fields.fields!.items = {kind: 'list', label: '条目', item: {kind: 'group', label: '条目', fields: {body: {kind: 'text', label: '正文', max: 4000}}}}
  const next = structuredClone(original)
  next.editor = createSectionForm(original)
  const collection = next.editor.groups[0]!.fields[1]!
  if (collection.kind !== 'collection') throw Error('Expected a collection')
  const body = collection.fields![0]!
  if (body.kind !== 'textarea') throw Error('Expected a textarea')
  body.kind = 'text'
  expect(() => assertTemplateConfiguration(next, original)).not.toThrow()
})

it('逐行列表仍禁止切换为普通文本控件', () => {
  const original = fixture()
  original.fields.fields!.lines = {kind: 'list', label: '段落', item: {kind: 'text', label: '段落'}}
  original.editor = createSectionForm(original)
  const next = structuredClone(original)
  const field = next.editor!.groups[0]!.fields[1]!
  if (field.kind !== 'lines') throw Error('Expected lines')
  field.kind = 'textarea'
  expect(() => assertTemplateConfiguration(next, original)).toThrow()
})
