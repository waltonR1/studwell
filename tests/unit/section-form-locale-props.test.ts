import {readFileSync,existsSync} from 'node:fs'
import {resolve} from 'node:path'
import {parse,compileScript,registerTS} from '@vue/compiler-sfc'
import ts from 'typescript'
import {expect,it} from 'vitest'
registerTS(()=>ts)
const normalize=(path:string)=>path.replace(/^~\//,resolve('app').replaceAll('\\','/')+'/').replace(/^#shared\//,resolve('shared').replaceAll('\\','/')+'/')
it('列表语言范围在实际 Vue 组件中注册为运行时属性，而不是透传 HTML 属性',()=>{
 for(const name of ['SectionFormEditor','SectionFormFields','BannerMediaField','CollectionTableField']){
  const filename=resolve('app/components/admin/website/pages/editors/'+name+'.vue')
  const source=readFileSync(filename,'utf8').replace(/(['"])(~\/|#shared\/)([^'"]+)\1/g,(_,quote,prefix,suffix)=>quote+normalize(prefix+suffix)+quote)
  const {descriptor}=parse(source,{filename})
  const script=compileScript(descriptor,{id:name,inlineTemplate:true,fs:{fileExists:path=>existsSync(normalize(path)),readFile:path=>readFileSync(normalize(path),'utf8')}})
  const props=script.content.slice(script.content.indexOf('props:'),script.content.indexOf('emits:'))
  expect(props).toMatch(/locales:\s*\{\s*type: Array/)
  expect(script.bindings.locales).toBe('props')
 }
})
