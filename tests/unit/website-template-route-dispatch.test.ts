import {globSync} from 'node:fs'
import {expect, it} from 'vitest'
import {createApp, createRouter, defineEventHandler, getRouterParams, toWebHandler} from 'h3'

// 使用实际文件路由注册顺序复现 Nitro 分发，防止同层动态参数名称冲突吞掉写接口。
it('模板资料、配置修订和样例接口都能命中各自处理器', async () => {
  const root = 'server/api/admin/website-templates'
  const router = createRouter({preemptive: true})
  for (const file of [...globSync('**/*.ts', {cwd: root})].map(file => file.replaceAll('\\', '/')).sort()) {
    const match = file.match(/^(.*)\.(get|post|put|delete)\.ts$/)
    if (!match) continue
    const route = '/api/admin/website-templates' + '/' + match[1]!
      .replace(/(?:^|\/)index$/, '')
      .replace(/\[([^\]]+)\]/g, ':$1')
    const pattern = route.replace(/\/$/, '')
    router.use(pattern, defineEventHandler(event => ({file, params: getRouterParams(event)})), match[2] as 'get' | 'post' | 'put' | 'delete')
  }
  const app = createApp()
  app.use(router)
  const dispatch = toWebHandler(app)
  for (const [method, path, file, value] of [
    ['PUT', '/2026112619000000028', '[template].put.ts', '2026112619000000028'],
    ['DELETE', '/2026112619000000028', '[template].delete.ts', '2026112619000000028'],
    ['PUT', '/2026112619000000028/configuration', '[template]/configuration.put.ts', '2026112619000000028'],
    ['GET', '/pana.home-hero/sample', '[template]/sample.get.ts', 'pana.home-hero'],
  ]) {
    const response = await dispatch(new Request('http://localhost/api/admin/website-templates' + path, {method}))
    expect(response.status).toBe(200)
    expect(await response.json()).toEqual({file, params: {template: value}})
  }
})
