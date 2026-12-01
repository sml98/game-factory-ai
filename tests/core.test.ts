import assert from 'node:assert/strict'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'
import { unzipSync } from 'fflate'
import { compile } from '../engine/compiler/build.ts'
import { exportProject } from '../engine/compiler/export.ts'
import { generateScene } from '../library/templates/catalog.ts'
import { openStore } from '../packages/database/store.ts'
import { login, sessionOwner, setUser } from '../packages/security/auth.ts'
import { validateScene } from '../packages/scene-schema/scene.ts'
import { robloxCloud } from '../integrations/roblox/client.ts'
import { draftScene } from '../integrations/openai/scene-draft.ts'

test('scene rejects unknown properties, duplicate IDs and cycles', () => {
  const scene = generateScene('Sandbox', 'blank')
  assert.equal(validateScene(scene), scene)
  assert.throws(() => validateScene({ ...scene, unsupported: true }), /não suportadas/)
  assert.throws(() => validateScene({ ...scene, scene: { ...scene.scene, objects: [...scene.scene.objects, scene.scene.objects[0]] } }), /repetido/)
  assert.throws(() => validateScene({ ...scene, scene: { ...scene.scene, objects: [{ id: 'loop', parentId: 'loop', type: 'Folder', name: 'Loop' }] } }), /cíclica/)
})

test('versions, queue and owner isolation survive database reopen', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'factory-db-'))
  let store = openStore(dir)
  try {
    setUser(store, 'owner', 'password-owner-test')
    setUser(store, 'other', 'password-other-test')
    const token = await login(store, 'owner', 'password-owner-test')
    assert.ok(token)
    assert.equal(sessionOwner(store, token), 'owner')
    const scene = generateScene('City', 'animal')
    const project = store.create('owner', 'animal', scene)
    assert.throws(() => store.detail('other', project.id), /não encontrado/)
    assert.throws(() => store.enqueue('other', project.id, 1, 'rbxl'), /não encontrado/)
    const changed = structuredClone(scene)
    changed.scene.objects[0].name = 'New Island'
    assert.equal(store.save('owner', project.id, 1, changed).project.current, 2)
    assert.throws(() => store.save('owner', project.id, 1, changed), /mais recente/)
    const first = store.enqueue('owner', project.id, 1, 'rbxl')
    assert.equal(store.enqueue('owner', project.id, 1, 'rbxl').id, first.id)
    store.db.close()
    store = openStore(dir)
    assert.equal(store.detail('owner', project.id).project.current, 2)
    assert.equal(store.claim()?.scene.scene.objects[0].name, 'Ilha')
    store.db.prepare('UPDATE builds SET lease=0 WHERE id=?').run(first.id)
    assert.equal(store.claim(), null)
    assert.equal(store.build('owner', project.id, first.id).status, 'failed')
    assert.equal(store.save('owner', project.id, 2, 1).scene.scene.objects[0].name, 'Ilha')
    const pending = store.startDraft('owner', project.id, 3, 'Peça nova', 1)
    assert.throws(() => store.startDraft('owner', project.id, 3, 'Outra proposta', 1), /em execução/)
    store.finishDraft(pending.task, { draft: changed, summary: 'Geometria adicional', usage: { input_tokens: 3, output_tokens: 2 } })
    assert.equal(store.draft('owner', project.id, pending.task).revision, 3)
    assert.equal(store.drafts('owner', project.id)[0].usage?.input_tokens, 3)
    assert.throws(() => store.draft('other', project.id, pending.task), /não encontrado/)
    assert.throws(() => store.startDraft('owner', project.id, 3, 'Acima do limite', 1), /mensal/)
    setUser(store, 'owner', 'rotated-password-test')
    assert.equal(sessionOwner(store, token), undefined)
  } finally {
    store.db.close()
    await rm(dir, { recursive: true, force: true })
  }
})

test('Rojo compiles both formats and Lune opens the real artifact', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'factory-build-'))
  try {
    const scene = generateScene('Animal Evolution City', 'animal')
    const island = scene.scene.objects[0]
    if (island.type !== 'Folder') island.rotation = [7, 19, -9]
    const archive = unzipSync(await exportProject(scene, 'animal'))
    assert.ok(archive['src/server/Economy.luau'])
    assert.ok(archive['default.project.json'])
    const logs: string[] = []
    for (const format of ['rbxl', 'rbxlx'] as const) {
      const result = await compile({ scene, template: 'animal', folder: dir, format }, line => logs.push(line))
      const bytes = await readFile(join(dir, result.file))
      assert.equal(result.bytes, bytes.length)
      assert.equal(result.sha256.length, 64)
      assert.ok(bytes.subarray(0, 7).toString().startsWith('<roblox'))
    }
    assert.equal(logs.filter(line => line.includes('49 objetos')).length, 2)
    await compile({ scene: generateScene('Cena inicial', 'blank'), template: 'blank', folder: join(dir, 'blank'), format: 'rbxl' }, line => logs.push(line))
    assert.ok(logs.some(line => line.includes('2 objetos')))
    scene.scene.objects = scene.scene.objects.filter(item => item.id !== 'train-pad')
    await assert.rejects(compile({ scene, template: 'animal', folder: dir, format: 'rbxl' }), /TrainPad/)
  } finally { await rm(dir, { recursive: true, force: true }) }
})

test('Open Cloud client refuses a public target and ignores arbitrary operation paths', async () => {
  const urls: string[] = []
  const mock: typeof fetch = async input => {
    urls.push(String(input))
    return Response.json({ path: 'universes/101', visibility: 'PUBLIC', rootPlace: 'universes/101/places/202' })
  }
  const cloud = robloxCloud({ key: 'test-key', universe: '101', place: '202' }, mock)
  await assert.rejects(cloud.startPublication(new Uint8Array([0, 1])), /PRIVATE/)
  assert.equal(urls.length, 1)
  await assert.rejects(cloud.publication('https://example.org/secret'))
  assert.equal(urls.length, 1)
})

test('Vendaval compiles and rejects a checkpoint moved off its route plane', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'factory-vendaval-'))
  try {
    const scene = generateScene('Dragões do Vendaval', 'vendaval')
    assert.ok(scene.scene.objects.some(item => item.type === 'Part' && item.asset === 'arch'))
    const logs: string[] = []
    await compile({ scene, template: 'vendaval', folder: dir, format: 'rbxl' }, line => logs.push(line))
    assert.ok(logs.some(line => line.includes('8 portais nas três rotas')))
    const exported = unzipSync(await exportProject(scene, 'vendaval'))
    assert.ok(exported['src/shared/Dragon.luau'] && exported['src/server/CommerceConfig.luau'])
    assert.ok(exported['third-party/vendaval/dragon-evolved.glb'] && exported['third-party/vendaval/SPRING-LICENSE.txt'])
    const marker = scene.scene.objects.find(item => item.name === 'Gate01High')
    assert.ok(marker && marker.type !== 'Folder')
    marker.position[2] -= 1
    await assert.rejects(compile({ scene, template: 'vendaval', folder: dir, format: 'rbxl' }), /mesmo Z/)
  } finally { await rm(dir, { recursive: true, force: true }) }
})

test('Open Cloud uses asset operations and version-scoped smoke results (mock transport)', async () => {
  const parent = 'universes/101/places/202/versions/3'
  const task = parent + '/luau-execution-sessions/s1/tasks/t1'
  const urls: string[] = []
  const mock: typeof fetch = async (input, options) => {
    const path = new URL(String(input)).pathname
    urls.push(path)
    assert.equal(new Headers(options?.headers).get('x-api-key'), 'test-key')
    if (path === '/cloud/v2/universes/101') return Response.json({ path: 'universes/101', rootPlace: 'universes/101/places/202', visibility: 'PRIVATE' })
    if (path === '/cloud/v2/universes/101/places/202') return Response.json({ path: 'universes/101/places/202', root: true })
    if (path === '/assets/v1/assets/202') {
      assert.equal(options?.method, 'PATCH')
      assert.ok(options.body instanceof FormData)
      assert.equal(JSON.parse(String(options.body.get('request'))).published, true)
      return Response.json({ path: 'operations/test_publish' })
    }
    if (path === '/assets/v1/operations/test_publish') return Response.json({ done: true, response: { path: 'assets/202', revisionId: '3', isPublished: true } })
    if (path.endsWith('/luau-execution-session-tasks')) return Response.json({ path: task })
    if (path.endsWith('/logs')) return Response.json({ luauExecutionSessionTaskLogs: [{ messages: ['done'] }] })
    if (path === '/cloud/v2/' + task) return Response.json({ state: 'COMPLETE', output: { results: ['GAME_FACTORY_OK'] } })
    throw new Error('Unexpected request: ' + path)
  }
  const cloud = robloxCloud({ key: 'test-key', universe: '101', place: '202' }, mock)
  assert.equal((await cloud.publication(await cloud.startPublication(new Uint8Array([0, 1])))).version, '3')
  assert.equal(await cloud.startSmoke('3', 'animal'), task)
  assert.deepEqual(await cloud.smokeResult('3', task), { state: 'COMPLETE', passed: true, logs: 'done' })
  assert.equal(urls.length, 9)
})

test('scene agent returns a schema-validated draft and keeps the original intact', async () => {
  const scene = generateScene('Prototype', 'blank')
  const mock: typeof fetch = async (input, init) => {
    assert.equal(input, 'https://api.openai.com/v1/responses')
    const body = JSON.parse(String(init?.body))
    assert.equal(body.store, false)
    assert.equal(body.max_output_tokens, 2500)
    return Response.json({
      status: 'completed',
      output: [{ type: 'message', content: [{ type: 'output_text', text: JSON.stringify({
        summary: 'Adicionei um banco.',
        parts: [{ name: 'Banco', position: [3, 3, 3], rotation: [0, 0, 0], size: [2, 1, 1], color: '#abcdef', material: 'Wood' }],
      }) }] }],
      usage: { input_tokens: 100, output_tokens: 50 },
    })
  }
  const data = await draftScene({ key: 'mock', model: 'mock', scene, brief: 'Banco pequeno' }, mock)
  assert.equal(scene.scene.objects.length, 2)
  assert.equal(data.draft.scene.objects.length, 3)
  assert.equal(data.usage?.output_tokens, 50)
})
