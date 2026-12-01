<!-- 显示一个数据字段的约束；展示分组由实际表单布局决定。 -->
<script setup lang="ts">
import type {SectionField} from '#shared/types/website/section-template'
import {createMediaRule} from '#shared/utils/image-presentation'
import ImageRuleFields from './ImageRuleFields.vue'
const field=defineModel<SectionField>({required:true})
defineProps<{path:string}>()
</script>
<template>
 <details class="template-field-configuration">
  <summary class="template-field-heading"><strong>数据规则：{{ field.label }}</strong><code>{{ path }}</code></summary>
  <div class="template-field-options">
   <div class="template-field-settings">
    <div v-if="['text','group','tree','list','link'].includes(field.kind)" class="template-field-switches">
     <AdminCommonSwitchField v-if="['text','group','tree','list'].includes(field.kind)" :model-value="field.searchable!==false" label="参与站内搜索" layout="row" @update:model-value="field.searchable=$event" />
     <AdminCommonSwitchField v-if="field.kind==='text'||field.kind==='link'" :model-value="field.required===true" label="发布时必填" layout="row" @update:model-value="field.required=$event" />
    </div>
    <div v-if="field.min!==undefined||field.max!==undefined||field.maxDepth!==undefined" class="template-field-limits">
     <label v-if="field.kind==='number'&&field.min!==undefined">最小值<UInput class="template-field-input" v-model.number="field.min" type="number" :ui="{base:'admin-input'}" /></label>
     <label v-if="field.max!==undefined">{{ field.kind==='text'?'最大字数':field.kind==='list'?'最多条目':'最大值' }}<UInput class="template-field-input" v-model.number="field.max" type="number" :ui="{base:'admin-input'}" /></label>
     <label v-if="field.maxDepth!==undefined">最大层级<UInput class="template-field-input" v-model.number="field.maxDepth" type="number" min="1" :ui="{base:'admin-input'}" /></label>
    </div>
   </div>
   <UButton v-if="field.kind==='media'&&!field.imagePreset" type="button" class="admin-button" @click="field.imagePreset=createMediaRule(field.mediaKind??'image')">开放媒体取景设置</UButton>
   <details v-if="field.imagePreset" class="template-field-image"><summary>媒体显示与取景规则</summary><ImageRuleFields v-model="field.imagePreset" /></details>
  </div>
 </details>
</template>
<style scoped>
.template-field-configuration { min-width:0; border:1px solid #e2e9f1; border-radius:8px; overflow:clip; }
.template-field-configuration > summary { padding:12px 14px; cursor:pointer; color:#526278; font-size:12px; }
.template-field-heading code { display:block; margin-top:6px; color:#8a97a7; font-size:11px; overflow-wrap:anywhere; }
.template-field-options,.template-field-settings { display:grid; gap:14px; padding:14px; }
.template-field-settings { padding:0; }
.template-field-settings label { display:grid; gap:8px; color:#526278; font-size:12px; }
.template-field-settings :deep(.template-field-input),.template-field-settings :deep(.admin-input) { width:100%; }
.template-field-switches,.template-field-limits { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:12px; }
.template-field-image > summary { color:#526b86; font-size:12px; cursor:pointer; }
.template-field-image[open] > summary { margin-bottom:16px; }
@media(max-width:650px){.template-field-switches,.template-field-limits{grid-template-columns:minmax(0,1fr)}}
</style>
