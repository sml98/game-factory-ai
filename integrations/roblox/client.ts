import { setTimeout as delay } from 'node:timers/promises'
import { z } from 'zod'
import type { TemplateId } from '../../library/templates/catalog.ts'

const service = 'https://apis.roblox.com'
const id = z.string().regex(/^[1-9][0-9]{0,19}$/)
const operationPath = z.string().regex(/^operations\/[A-Za-z0-9_-]{1,150}$/)
const executionSuffix = /^\/luau-execution-sessions\/[a-zA-Z0-9_-]{1,100}\/tasks\/[a-zA-Z0-9_-]{1,100}$/
const resultMarker = 'GAME_FACTORY_OK'

export type RobloxConfig = { key: string; universe: string; place: string }
export function configFromEnvironment(): RobloxConfig {
  const key = process.env.ROBLOX_API_KEY?.trim()
  if (!key) throw new Error('ROBLOX_API_KEY ausente. Operação remota pendente.')
  const parsed = z.object({ universe: id, place: id }).safeParse({ universe: process.env.ROBLOX_UNIVERSE_ID, place: process.env.ROBLOX_PLACE_ID })
  if (!parsed.success) throw new Error('Configure ROBLOX_UNIVERSE_ID e ROBLOX_PLACE_ID com os IDs de staging.')
  return { key, ...parsed.data }
}

export function robloxCloud(config: RobloxConfig, request = fetch, wait = delay) {
  const universe = 'universes/' + id.parse(config.universe)
  const place = universe + '/places/' + id.parse(config.place)
  async function json(path: string, init: RequestInit = {}) {
    const response = await request(service + path, {
      ...init,
      headers: { 'x-api-key': config.key, ...init.headers },
      redirect: 'error',
      signal: AbortSignal.timeout(15_000),
    })
    if (!response.ok) throw new Error('Roblox Open Cloud retornou HTTP ' + response.status + '.')
    return await response.json()
  }
  async function verify() {
    const info = z.object({ path: z.string(), visibility: z.string(), rootPlace: z.string() }).parse(await json('/cloud/v2/' + universe))
    if (info.path !== universe || info.visibility !== 'PRIVATE' || info.rootPlace !== place) throw new Error('A operação requer o place inicial de uma experiência de staging com visibilidade PRIVATE.')
    const target = z.object({ path: z.string(), root: z.boolean() }).parse(await json('/cloud/v2/' + place))
    if (target.path !== place || !target.root) throw new Error('O Roblox não confirmou o place inicial de staging.')
    return target
  }

  return {
    verify,
    async startPublication(bytes: Uint8Array<ArrayBuffer>) {
      await verify()
      const form = new FormData()
      form.set('request', JSON.stringify({ assetId: config.place, assetType: 'Place', published: true }))
      form.set('fileContent', new Blob([bytes], { type: 'application/octet-stream' }), 'game.rbxl')
      const result = z.object({ path: operationPath }).parse(await json('/assets/v1/assets/' + config.place, { method: 'PATCH', body: form }))
      return result.path
    },
    async publication(path: string) {
      const endpoint = '/assets/v1/' + operationPath.parse(path)
      for (let poll = 0; poll < 60; poll++) {
        const data = z.object({ done: z.boolean().optional(), error: z.object({ code: z.number() }).optional(), response: z.object({ path: z.string(), revisionId: id, isPublished: z.boolean() }).optional() }).parse(await json(endpoint))
        if (data.done) {
          if (data.error || data.response?.path !== 'assets/' + config.place || !data.response.isPublished) {
            throw new Error('A operação de publicação não confirmou uma versão publicada. Código: ' + (data.error?.code ?? 'indisponível'))
          }
          return { version: data.response.revisionId, link: 'https://www.roblox.com/games/' + config.place }
        }
        await wait(3000)
      }
      throw new Error('A publicação ainda está em processamento. Consulte novamente pelo ID da operação.')
    },
    async startSmoke(version: string, template: TemplateId) {
      await verify()
      const parent = place + '/versions/' + id.parse(version)
      const script = [
        'local scene = assert(workspace:FindFirstChild("FactoryScene"), "FactoryScene ausente")',
        'assert(scene:IsA("Folder"), "Classe da cena incompatível")',
        ...(template === 'animal' ? [
          'assert(scene:FindFirstChild("Entrada", true):IsA("SpawnLocation"))',
          'assert(scene:FindFirstChild("TrainPad", true):IsA("Part"))',
          'local economy = require(game:GetService("ServerScriptService"):FindFirstChild("Economy"))',
          'local data = economy.train(economy.read(nil))',
          'assert(data.coins == 5 and data.xp == 1)',
        ] : []),
        ...(template === 'vendaval' ? [
          'assert(scene:FindFirstChild("VendavalLobby", true):IsA("SpawnLocation"))',
          'assert(scene:FindFirstChild("Gate08Main", true):IsA("Part"))',
          'local shared = game:GetService("ReplicatedStorage"):FindFirstChild("VendavalShared")',
          'local flight = require(shared:FindFirstChild("Flight"))',
          'assert(flight.begin(0, 35, 0).nextGate == 1 and flight.cooldown > 0)',
        ] : []),
        'print("' + resultMarker + '")',
        'return "' + resultMarker + '"',
      ].join('\n')
      const data = z.object({ path: z.string() }).parse(await json('/cloud/v2/' + parent + '/luau-execution-session-tasks', {
        method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ script, timeout: '20s' }),
      }))
      if (!data.path.startsWith(parent) || !executionSuffix.test(data.path.slice(parent.length))) throw new Error('Roblox retornou um caminho de teste incompatível.')
      return data.path
    },
    async smokeResult(version: string, taskPath: string) {
      const parent = place + '/versions/' + id.parse(version)
      if (!taskPath.startsWith(parent) || !executionSuffix.test(taskPath.slice(parent.length))) throw new Error('Caminho de teste incompatível com staging.')
      const endpoint = '/cloud/v2/' + taskPath
      for (let poll = 0; poll < 90; poll++) {
        const task = z.object({ state: z.enum(['STATE_UNSPECIFIED', 'QUEUED', 'PROCESSING', 'CANCELLED', 'COMPLETE', 'FAILED']), output: z.object({ results: z.array(z.unknown()) }).optional() }).parse(await json(endpoint))
        if (['CANCELLED', 'COMPLETE', 'FAILED'].includes(task.state)) {
          const logs: string[] = []
          let token = ''
          for (let page = 0; page < 5; page++) {
            const entries = z.object({ luauExecutionSessionTaskLogs: z.array(z.object({ messages: z.array(z.string()).optional() })).optional(), nextPageToken: z.string().optional() }).parse(await json(endpoint + '/logs?pageSize=30' + (token ? '&pageToken=' + encodeURIComponent(token) : '')))
            for (const item of entries.luauExecutionSessionTaskLogs ?? []) logs.push(...(item.messages ?? []))
            token = entries.nextPageToken ?? ''
            if (!token) break
          }
          return { state: task.state, passed: task.state === 'COMPLETE' && task.output?.results[0] === resultMarker, logs: logs.join('\n').slice(0, 16_000) }
        }
        await wait(2500)
      }
      throw new Error('O teste remoto ainda está em processamento. Consulte novamente pelo caminho da tarefa.')
    },
  }
}
