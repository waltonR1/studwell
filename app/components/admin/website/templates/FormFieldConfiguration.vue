<!-- 配置顺序跟随实际表单，字段合同只提供约束，不决定展示层级。 -->
<script setup lang="ts">
import type {FormField} from '#shared/types/admin/section-form'
import type {SectionContentDefinition} from '#shared/types/website/section-template'
import {contentField,fieldPath} from '#shared/utils/admin/section-form-paths'
import FieldConfiguration from './FieldConfiguration.vue'
import {createMediaRule} from '#shared/utils/image-presentation'
import ImageRuleFields from './ImageRuleFields.vue'
const props=defineProps<{field:FormField;definition:SectionContentDefinition;base?:string;uses?:Map<object,string[]>}>()
const emit=defineEmits<{change:[]}>()
const path=computed(()=>props.field.kind==='slot'?'':fieldPath(props.field,props.base??''))
const contract=computed(()=>path.value?contentField(props.definition,path.value):undefined)
const slot=computed(()=>props.field.kind==='slot'?props.definition.mediaSlots.find(slot=>slot.key===(props.field as {key:string}).key):undefined)
const itemBase=computed(()=>props.field.kind==='collection'&&props.field.tree?.roots==='single'?path.value:path.value+'.0')
const usage=computed(()=>contract.value?props.uses?.get(contract.value)??[]:[])
const inputs=[{value:'text',label:'单行文本'},{value:'textarea',label:'多行文本'}]
function update(target:object,key:string,value:unknown){
 const record=target as Record<string,unknown>
 record[key]=value
 if(key==='kind'&&value==='textarea'&&record.rows===undefined)record.rows=4
 emit('change')
}
</script>
<template>
 <details class="form-field-config" open>
  <summary><strong>{{ field.label }}</strong><span>{{ field.kind==='collection'?'条目表格':field.kind==='slot'?'共享媒体':field.kind==='bannerImages'?'横幅媒体':'表单字段' }}</span></summary>
  <div class="form-field-config-body">
   <label>表单显示名称<UInput :model-value="field.label" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(field,'label',String($event))" /></label>
   <label>帮助说明<textarea class="admin-input" rows="2" maxlength="1000" :value="field.help??''" @input="update(field,'help',($event.target as HTMLTextAreaElement).value)" /></label>
   <template v-if="field.kind==='text'||field.kind==='textarea'">
    <label>输入方式<AdminCommonSelectField label="输入方式" :model-value="field.kind" :items="inputs" :body-lock="false" @update:model-value="update(field,'kind',$event)" /></label>
    <label v-if="field.kind==='textarea'">显示行数<UInput type="number" min="2" max="20" :model-value="field.rows??4" :ui="{base:'admin-input'}" @update:model-value="update(field,'rows',Number($event))" /></label>
   </template>
   <div v-if="field.kind==='select'" class="form-field-subgroup"><label v-for="option in field.options??[]" :key="option.value">选项显示名称（{{ option.value }}）<UInput :model-value="option.label" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(option,'label',String($event))" /></label><p class="admin-help">选项值与展示行为固定，只修改显示名称。</p></div>
   <p v-if="field.kind==='number'&&(field.min!==undefined||field.max!==undefined)" class="admin-help">表单另有固定输入范围：{{ field.min??'不限' }} 至 {{ field.max??'不限' }}。下方数据规则用于内容校验。</p>
   <p v-if="'shared' in field&&field.shared" class="admin-help">内容值在各语言间同步；显示名称和帮助说明属于后台表单配置。</p>
   <p v-if="usage.length>1" class="admin-help">共用数据约束：{{ usage.join('；') }}。修改下方约束会影响这些控件，显示名称和输入方式分别维护。</p>
   <FieldConfiguration v-if="contract&&(contract.kind==='media'||contract.imagePreset||['text','link','list','tree'].includes(contract.kind)||contract.min!==undefined||contract.max!==undefined)" :model-value="contract" :path="'fields.'+path" />
   <FieldConfiguration v-if="field.kind==='lines'&&contract?.kind==='list'" :model-value="contract.item" :path="'fields.'+path+'.0'" />
   <UButton v-if="field.kind==='slot'&&slot&&!slot.imagePreset" type="button" class="admin-button" @click="slot.imagePreset=createMediaRule(slot.kind)">开放共享媒体取景设置</UButton>
   <template v-if="field.kind==='slot'&&slot?.imagePreset"><details><summary>共享媒体显示与取景规则</summary><ImageRuleFields v-model="slot.imagePreset" /></details><p class="admin-help">此处与“共享图片”标签中的同一槽位共用规则。</p></template>
   <template v-if="field.kind==='bannerImages'">
    <p class="admin-help">图片、视频及封面通过同一个横幅媒体控件维护；条目标识和引用字段自动处理。</p>
    <FieldConfiguration v-if="field.videoPath&&contentField(definition,field.videoPath)" :model-value="contentField(definition,field.videoPath)!" :path="'fields.'+field.videoPath" />
    <FieldConfiguration v-if="contentField(definition,field.path+'.0.'+field.imagePath)" :model-value="contentField(definition,field.path+'.0.'+field.imagePath)!" :path="'fields.'+field.path+'.0.'+field.imagePath" />
   </template>
   <template v-if="field.kind==='collection'">
    <label>条目名称<UInput :model-value="field.itemLabel" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(field,'itemLabel',String($event))" /></label>
    <label v-if="field.nameLabel!==undefined">名称列标题<UInput :model-value="field.nameLabel" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(field,'nameLabel',String($event))" /></label>
    <div v-for="(column,index) in field.columns??[]" :key="index"><label>表格列标题<UInput :model-value="column.label" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(column,'label',String($event))" /></label></div>
    <p v-if="field.identity" class="admin-help">条目标识自动维护。{{ field.fixedRows?'固定业务条目的身份与顺序由模板定义。':'通过表单新增、删除和排序维护条目。' }}</p>
    <FormFieldConfiguration v-for="(child,index) in field.fields??[]" :key="'field-'+index" :field="child" :definition="definition" :base="itemBase" :uses="uses" @change="emit('change')" />
    <section v-for="row in field.fixedRows??[]" :key="row.key" class="form-field-subgroup">
     <h4>{{ row.label }}</h4>
     <label>后台条目名称<UInput :model-value="row.label" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(row,'label',String($event))" /></label>
     <FormFieldConfiguration v-for="(child,index) in row.fields" :key="index" :field="child" :definition="definition" :base="itemBase" :uses="uses" @change="emit('change')" />
    </section>
    <section v-for="(level,index) in field.tree?.levels??[]" :key="index" class="form-field-subgroup">
     <h4>{{ level.itemLabel }}（第 {{ index+1 }} 层{{ field.tree?.levels.length===1?'及后续层级':'' }}）</h4>
     <label>层级条目名称<UInput :model-value="level.itemLabel" :maxlength="200" :ui="{base:'admin-input'}" @update:model-value="update(level,'itemLabel',String($event))" /></label>
     <FormFieldConfiguration v-for="(child,childIndex) in level.fields" :key="childIndex" :field="child" :definition="definition" :base="itemBase+('.'+field.tree!.childrenField+'.0').repeat(index)" :uses="uses" @change="emit('change')" />
    </section>
   </template>
   <details class="form-field-path"><summary>字段绑定信息</summary><code>{{ field.kind==='slot'?'共享媒体槽位：'+field.key:path }}</code><p v-if="contract" class="admin-help">数据字段名称：{{ contract.label }}。绑定路径与数据类型固定。</p></details>
  </div>
 </details>
</template>
<style scoped>
.form-field-config { border:1px solid #e2e9f1; border-radius:8px; min-width:0; }
.form-field-config > summary { padding:14px; color:#304860; cursor:pointer; }
.form-field-config > summary span { float:right; font-size:12px; color:#7b8796; }
.form-field-config-body,.form-field-subgroup { display:grid; gap:14px; padding:16px; }
.form-field-subgroup { border-left:2px solid #e5ebf3; }
.form-field-config-body label { display:grid; gap:8px; color:#526278; font-size:12px; }
.form-field-config-body :deep(.admin-input) { width:100%; }
.form-field-config-body textarea { resize:vertical; }
.form-field-subgroup h4 { margin:0; color:#304860; }
.form-field-path { color:#7b8796; font-size:12px; overflow-wrap:anywhere; }
</style>
