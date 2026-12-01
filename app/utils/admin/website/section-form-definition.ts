import {assertSectionFormContract} from '#shared/utils/admin/section-form-contract'
import type {SectionEditorTemplate} from '#shared/types/admin/section-template'
import {createSectionForm} from '#shared/utils/admin/section-form-definition'
export {createSectionForm}
// 同一数据库修订中的编辑布局必须匹配字段合同，失配直接报告数据错误。
export function resolveSectionForm(definition:SectionEditorTemplate){
 const extension=definition.editor
 if(!extension)return createSectionForm(definition)
 assertSectionFormContract(definition)
 return extension
}
