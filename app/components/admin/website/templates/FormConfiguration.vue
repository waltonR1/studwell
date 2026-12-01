<script setup lang="ts">
import type {SectionFormDefinition} from '#shared/types/admin/section-form'
import type {SectionContentDefinition} from '#shared/types/website/section-template'
import {templateConfigurationFields} from '~/utils/admin/website/template-configuration'
import FormFieldConfiguration from './FormFieldConfiguration.vue'
import FieldConfiguration from './FieldConfiguration.vue'
const props=defineProps<{editor:SectionFormDefinition;definition:SectionContentDefinition}>()
const emit=defineEmits<{change:[]}>()
const inventory=computed(()=>templateConfigurationFields(props.definition,props.editor))
function update(group:SectionFormDefinition['groups'][number],key:'title'|'help',value:unknown){group[key]=String(value);emit('change')}
</script>
<template>
 <div class="form-configuration">
  <p class="admin-help">顺序和分组与内容维护表单一致；这里修改表单设置，实际文案及媒体在页面维护中填写。</p>
  <section v-for="(group,index) in editor.groups" :key="index" class="form-configuration-group">
   <header><h3>{{ group.title }}</h3><span>第 {{ index+1 }} 个表单分组</span></header>
   <label>表单分组标题<UInput :model-value="group.title" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(group,'title',$event)" /></label>
   <label>分组说明<textarea class="admin-input" rows="2" maxlength="1000" :value="group.help??''" @input="update(group,'help',($event.target as HTMLTextAreaElement).value)" /></label>
   <FormFieldConfiguration v-for="(field,fieldIndex) in group.fields" :key="fieldIndex" :field="field" :definition="definition" :uses="inventory.uses" @change="emit('change')" />
  </section>
  <details class="form-configuration-advanced">
   <summary>高级：数据分组规则与未直接展示字段</summary>
   <p class="admin-help">数据分组不一定显示为表单分组；搜索开关影响整个数据子树。未直接展示字段仅说明用途，不能在这里修改业务标识或引用。</p>
   <FieldConfiguration v-for="entry in inventory.groups" :key="entry.path" :model-value="entry.field" :path="'fields'+(entry.path?'.'+entry.path:'')" />
   <article v-for="entry in inventory.undisplayed" :key="entry.path" class="form-configuration-note"><strong>{{ entry.field.label }}</strong><code>{{ entry.path }}</code><p>{{ entry.reason }}</p></article>
  </details>
 </div>
</template>
<style scoped>
.form-configuration,.form-configuration-group { display:grid; gap:16px; min-width:0; }
.form-configuration-group { padding:18px; border:1px solid #e2e9f1; border-radius:8px; }
.form-configuration-group header { display:flex; flex-wrap:wrap; align-items:center; gap:12px; }
.form-configuration-group header span { color:#7b8796; font-size:12px; }
.form-configuration-group h3 { margin:0; color:#304860; font-size:14px; }
.form-configuration-group label { display:grid; gap:8px; color:#526278; font-size:12px; }
.form-configuration-group :deep(.admin-input) { width:100%; }
.form-configuration-group textarea { resize:vertical; }
.form-configuration-advanced { padding:16px; border:1px solid #e2e9f1; border-radius:8px; }
.form-configuration-advanced > summary { cursor:pointer; color:#526278; font-size:13px; }
.form-configuration-advanced > * + * { margin-top:14px; }
.form-configuration-note { display:grid; gap:6px; padding:12px; background:#f7f9fc; color:#526278; font-size:12px; }
.form-configuration-note code { overflow-wrap:anywhere; }
.form-configuration-note p { margin:0; }
@media(max-width:650px){.form-configuration-group{padding:12px}}
</style>
