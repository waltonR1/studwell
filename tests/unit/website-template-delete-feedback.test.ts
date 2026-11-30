import {beforeEach, expect, it, vi} from 'vitest'
import {createPinia, setActivePinia} from 'pinia'
import {reactive} from 'vue'
import {adminOperationMessage} from '../../app/utils/admin/request/errors'

const state = vi.hoisted(() => ({
  read: vi.fn(),
  mutate: vi.fn(),
  session: {generation: 0, can: () => true},
}))
vi.mock('~/stores/admin/request', () => ({
  useAdminRequestStore: () => ({
    read: state.read,
    mutate: state.mutate,
    message: () => '加载失败',
    operationMessage: (error: unknown) => adminOperationMessage(error, true),
  }),
}))
vi.mock('~/stores/admin/session', () => ({useAdminSessionStore: () => state.session}))
import {useAdminWebsiteTemplatesStore} from '../../app/stores/admin/website-templates'

const template = {id: '2026103119000000001', key: 'fixture.history', name: '历史模板', enabledForNew: false, metadataVersion: 4, definition: null}
const failure = (code: string, fields?: Array<{path: string; message: string}>) => ({
  data: {success: false, error: {code, fields}, requestId: 'template-delete-test'},
})
beforeEach(() => {
  setActivePinia(createPinia())
  state.session = reactive({generation: 0, can: () => true})
  state.read.mockReset().mockResolvedValue([template])
  state.mutate.mockReset()
})

it.each([
  '模板仍有工作区块引用，不能删除目录记录。',
  '模板仍被当前发布页面引用，请先调整并发布页面或下线页面。',
  '发布历史仍引用此模板，请先清理相关历史版本。',
])('删除被阻止时展示具体原因：%s', async message => {
  const store = useAdminWebsiteTemplatesStore()
  await store.load()
  state.mutate.mockRejectedValueOnce(failure('INVALID_INPUT', [{path: 'content', message}]))
  expect(await store.remove(template.id)).toEqual({status: 'error', message})
  expect(store.items).toEqual([template])
  expect(store.saving).toBe(false)
})

it('缺少具体原因时保留通用提示，其他错误不被字段信息覆盖', async () => {
  const store = useAdminWebsiteTemplatesStore()
  await store.load()
  const generic = failure('INVALID_INPUT', [])
  state.mutate.mockRejectedValueOnce(generic)
  expect(await store.remove(template.id)).toEqual({status: 'error', message: adminOperationMessage(generic, true)})
  const forbidden = failure('FORBIDDEN', [{path: 'content', message: '不应显示的字段信息'}])
  state.mutate.mockRejectedValueOnce(forbidden)
  expect(await store.remove(template.id)).toEqual({status: 'error', message: adminOperationMessage(forbidden, true)})
})

it('全局恢复接管会话错误时不重复弹出字段提示', async () => {
  const store = useAdminWebsiteTemplatesStore()
  await store.load()
  state.mutate.mockRejectedValueOnce(failure('UNAUTHENTICATED', [{path: 'content', message: '不应显示的字段信息'}]))
  expect(await store.remove(template.id)).toBeNull()
})
