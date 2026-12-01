import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { setTimeout as delay } from 'node:timers/promises'
import { once } from 'node:events'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
import { chromium, expect } from '@playwright/test'
import { openStore } from '../packages/database/store.ts'
import { setUser } from '../packages/security/auth.ts'

const data = await mkdtemp(join(tmpdir(), 'factory-e2e-'))
const origin = 'http://127.0.0.1:' + (process.env.FACTORY_TEST_PORT ?? '49187')
const env = { ...process.env, PORT: new URL(origin).port, FACTORY_DATA: data, FACTORY_ORIGIN: origin, FACTORY_AGENT_MONTHLY_CALLS: '0' }
const password = 'factory-e2e-pass-2026'
const store = openStore(data)
setUser(store, 'e2e', password)
setUser(store, 'other', password)
store.db.close()
const processes = ['apps/api/server.ts', 'apps/worker/main.ts'].map(file => spawn(process.execPath, [file], { env, stdio: 'inherit', windowsHide: true }))
try {
  let up = false
  for (let i = 0; i < 30; i++) {
    try { up = (await fetch(origin + '/health')).ok } catch { /* wait for startup */ }
    if (up) break
    await delay(200)
  }
  assert.ok(up, 'API not ready')
  const browser = await chromium.launch({
    executablePath: process.env.FACTORY_TEST_BROWSER,
    args: ['--enable-webgl', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  })
  try {
    const session = await browser.newContext({ viewport: { width: 1440, height: 970 }, acceptDownloads: true })
    const page = await session.newPage()
    const errors: string[] = []
    page.on('pageerror', error => errors.push(error.message))
    await page.goto(origin)
    await page.getByLabel('Usuário').fill('e2e')
    await page.getByLabel('Senha').fill(password)
    await page.getByRole('button', { name: 'Entrar' }).click()
    await page.getByRole('button', { name: 'Novo projeto' }).click()
    await expect(page.getByRole('combobox', { name: 'Template' })).toContainText('Animal Evolution City')
    await page.getByRole('button', { name: 'Criar projeto' }).click()
    await expect(page.locator('canvas')).toBeVisible()
    await page.getByRole('button', { name: 'Ilha', exact: true }).click()
    await page.getByLabel('Dimensões X').fill('115')
    await page.getByLabel('Dimensões X').press('Enter')
    await page.getByRole('button', { name: 'Salvar cena' }).click()
    await expect(page.getByText('Versão 2 salva.')).toBeVisible()
    if (process.env.FACTORY_TEST_SCREENSHOT) {
      await page.getByRole('button', { name: 'TrainPad', exact: true }).click()
      await page.screenshot({ path: process.env.FACTORY_TEST_SCREENSHOT })
    }
    await page.getByRole('button', { name: 'Compilação', exact: true }).click()
    await page.getByRole('button', { name: 'Compilar', exact: true }).click()
    const downloadButton = page.getByRole('link', { name: 'Baixar RBXL' })
    await expect(downloadButton).toBeVisible({ timeout: 30_000 })
    const [download] = await Promise.all([page.waitForEvent('download'), downloadButton.click()])
    const binary = await readFile((await download.path())!)
    assert.ok(binary.subarray(0, 7).toString().startsWith('<roblox'))
    await page.getByText('Log', { exact: true }).click()
    await expect(page.getByText(/DataModel desserializado/)).toBeVisible()

    const projects = await (await session.request.get(origin + '/api/projects')).json()
    const projectId = projects[0].id
    assert.equal(projects[0].current, 2)
    const zip = await session.request.get(origin + '/api/projects/' + projectId + '/export/2')
    assert.equal(zip.status(), 200)
    assert.equal((await zip.body()).subarray(0, 2).toString(), 'PK')
    const protectedWrite = await session.request.put(origin + '/api/projects/' + projectId + '/scene', {
      headers: { origin: 'https://example.org' }, data: {},
    })
    assert.equal(protectedWrite.status(), 403)
    const stranger = await browser.newContext()
    await stranger.request.post(origin + '/api/login', { headers: { origin }, data: { username: 'other', password } })
    assert.equal((await stranger.request.get(origin + '/api/projects/' + projectId)).status(), 404)
    await stranger.close()

    await page.reload()
    await page.getByRole('button', { name: 'Projetos', exact: true }).click()
    await page.getByRole('button', { name: /Animal Evolution City/ }).click()
    await page.getByRole('button', { name: 'Ilha', exact: true }).click()
    await expect(page.getByLabel('Dimensões X')).toHaveValue('115')
    const blockedAgent = await session.request.post(origin + '/api/projects/' + projectId + '/drafts', {
      headers: { origin }, data: { revision: 2, brief: 'Banco', approve: true },
    })
    assert.equal(blockedAgent.status(), 503)
    const fixtures = openStore(data)
    try {
      const draft = fixtures.startDraft('e2e', projectId, 2, 'Proposta de banco (fixture de teste)', 1)
      const island = draft.scene.scene.objects[0]
      if (island.type !== 'Folder') island.size[0] = 117
      fixtures.finishDraft(draft.task, { draft: draft.scene, summary: 'Fixture para testar revisão manual', usage: null })
    } finally { fixtures.db.close() }
    await page.getByRole('button', { name: 'Agentes', exact: true }).click()
    await page.getByRole('button', { name: 'Revisar no estúdio' }).click()
    await page.getByRole('button', { name: 'Ilha', exact: true }).click()
    await expect(page.getByLabel('Dimensões X')).toHaveValue('117')
    assert.equal((await (await session.request.get(origin + '/api/projects')).json())[0].current, 2)
    await page.getByRole('button', { name: 'Salvar cena' }).click()
    await expect(page.getByText('Versão 3 salva.')).toBeVisible()
    await page.getByRole('button', { name: 'TrainPad', exact: true }).click()
    await page.getByLabel('Nome', { exact: true }).fill('Treino')
    await page.getByLabel('Nome', { exact: true }).press('Enter')
    await page.getByRole('button', { name: 'Salvar cena' }).click()
    await expect(page.getByText('Versão 4 salva.')).toBeVisible()
    await page.getByRole('button', { name: 'Compilação', exact: true }).click()
    await page.getByRole('button', { name: 'Compilar', exact: true }).click()
    const failedBuild = page.getByRole('row').filter({ hasText: 'Versão 4' })
    await expect(failedBuild.getByText('Falhou', { exact: true })).toBeVisible({ timeout: 30_000 })
    await failedBuild.getByText('Log', { exact: true }).click()
    await expect(failedBuild.getByText(/exige uma peça com o nome TrainPad/)).toBeVisible()
    await page.getByRole('button', { name: 'Game Studio', exact: true }).click()
    await page.getByRole('combobox', { name: 'Histórico' }).selectOption('3')
    await expect(page.getByText('Versão 5 salva.')).toBeVisible()
    await expect(page.getByRole('button', { name: 'TrainPad', exact: true })).toBeVisible()
    await page.getByRole('button', { name: 'Biblioteca', exact: true }).click()
    const vendavalCard = page.locator('section').filter({ has: page.getByRole('heading', { name: 'Dragões do Vendaval' }) })
    await vendavalCard.getByRole('button', { name: 'Usar template' }).click()
    await expect(page.getByLabel('Nome do projeto')).toHaveValue('Dragões do Vendaval')
    await page.getByRole('button', { name: 'Criar projeto' }).click()
    await expect(page.getByRole('heading', { name: 'Dragões do Vendaval' })).toBeVisible()
    await expect(page.getByRole('button', { name: 'Fortaleza do Ninho', exact: true })).toBeVisible()
    await page.getByRole('button', { name: 'Compilação', exact: true }).click()
    await page.getByRole('button', { name: 'Compilar', exact: true }).click()
    const vendavalBuild = page.getByRole('row').filter({ hasText: 'Dragões do Vendaval' })
    await expect(vendavalBuild.getByText('Validada', { exact: true })).toBeVisible({ timeout: 30_000 })
    await vendavalBuild.getByText('Log', { exact: true }).click()
    await expect(vendavalBuild.getByText(/Vendaval: 8 portais nas três rotas/)).toBeVisible()
    await page.getByRole('button', { name: 'Biblioteca', exact: true }).click()
    const conclave = page.locator('section').filter({ has: page.getByRole('heading', { name: 'Vendaval V3 Conclave', exact: true }) })
    await conclave.getByRole('button', { name: 'Usar template' }).click()
    await expect(page.getByLabel('Nome do projeto')).toHaveValue('Vendaval V3 Conclave')
    await page.getByRole('button', { name: 'Criar projeto' }).click()
    await expect(page.getByRole('button', { name: 'Santuário das Correntes', exact: true })).toBeVisible()
    await page.getByRole('button', { name: 'Compilação', exact: true }).click()
    await page.getByRole('button', { name: 'Compilar', exact: true }).click()
    const conclaveBuild = page.getByRole('row').filter({ hasText: 'Vendaval V3 Conclave' })
    await expect(conclaveBuild.getByText('Validada', { exact: true })).toBeVisible({ timeout: 35_000 })
    await conclaveBuild.getByText('Log', { exact: true }).click()
    await expect(conclaveBuild.getByText(/Vendaval V3: 2 voltas, 20 passagens/)).toBeVisible()
    await page.getByRole('button', { name: 'Game Studio', exact: true }).click()
    await page.setViewportSize({ width: 390, height: 844 })
    await expect(page.locator('canvas')).toBeVisible()
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth), 'mobile page overflows')
    assert.deepEqual(errors, [])
    console.log('Navegador: login, edição 3D, persistência, isolamento, compilação, falha registrada, download, revisão de proposta, restauração e layout móvel verificados.')
  } finally { await browser.close() }
} finally {
  await Promise.all(processes.map(async child => {
    if (child.exitCode !== null) return
    const exited = once(child, 'exit')
    child.kill()
    await exited
  }))
  await rm(data, { recursive: true, force: true })
}
