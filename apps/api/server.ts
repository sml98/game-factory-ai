import { createServer } from 'node:http'
import type { IncomingMessage, ServerResponse } from 'node:http'
import { createReadStream } from 'node:fs'
import { stat } from 'node:fs/promises'
import { extname, join } from 'node:path'
import { z } from 'zod'
import { artifactName, root } from '../../engine/compiler/build.ts'
import { exportProject } from '../../engine/compiler/export.ts'
import { generateScene, templates } from '../../library/templates/catalog.ts'
import { HttpError, openStore } from '../../packages/database/store.ts'
import { endSession, login, sessionCookie, sessionOwner, sessionToken, usernamePattern } from '../../packages/security/auth.ts'
import { SceneError, validateScene } from '../../packages/scene-schema/scene.ts'
import { draftScene } from '../../integrations/openai/scene-draft.ts'

const port = Number(process.env.PORT ?? '4173')
const host = process.env.FACTORY_HOST ?? '127.0.0.1'
const origin = new URL(process.env.FACTORY_ORIGIN ?? ('http://127.0.0.1:' + port))
const secure = origin.protocol === 'https:'
if (!secure && !['127.0.0.1', 'localhost', '[::1]'].includes(origin.hostname)) throw new Error('Configure FACTORY_ORIGIN com HTTPS.')
const store = openStore()
const agentKey = process.env.OPENAI_API_KEY?.trim()
const agentModel = process.env.FACTORY_OPENAI_MODEL?.trim()
const agentLimit = Number(process.env.FACTORY_AGENT_MONTHLY_CALLS ?? '0')
const agentEnabled = Boolean(agentKey && agentModel && Number.isInteger(agentLimit) && agentLimit > 0 && agentLimit <= 1000)
const buckets = new Map<string, { count: number; until: number }>()
const cleanup = setInterval(() => {
  for (const [key, bucket] of buckets) if (Date.now() >= bucket.until) buckets.delete(key)
}, 60_000)
cleanup.unref()

function rate(key: string, max: number) {
  const time = Date.now()
  const current = buckets.get(key)
  if (!current && buckets.size >= 20_000) throw new HttpError(429, 'Limite de requisições atingido.')
  const bucket = !current || time >= current.until ? { count: 0, until: time + 60_000 } : current
  if (bucket.count >= max) throw new HttpError(429, 'Limite de requisições atingido. Tente novamente em instantes.')
  bucket.count++
  buckets.set(key, bucket)
}

function send(res: ServerResponse, status: number, data: unknown) {
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
  res.end(JSON.stringify(data))
}

async function body(req: IncomingMessage) {
  if (!/^application\/json(?:;|$)/i.test(req.headers['content-type'] ?? '')) throw new HttpError(415, 'Envie application/json.')
  const limit = 512 * 1024
  if (Number(req.headers['content-length']) > limit) throw new HttpError(413, 'Limite de 512 KiB.')
  const chunks: Buffer[] = []
  let bytes = 0
  for await (const chunk of req.iterator({ destroyOnReturn: false })) {
    bytes += chunk.length
    if (bytes > limit) {
      req.resume()
      throw new HttpError(413, 'Limite de 512 KiB.')
    }
    chunks.push(chunk)
  }
  try { return JSON.parse(Buffer.concat(chunks).toString('utf8')) as unknown }
  catch { throw new HttpError(400, 'JSON inválido.') }
}

function files(res: ServerResponse, bytes: Uint8Array, name: string, contentType: string) {
  res.writeHead(200, { 'content-type': contentType, 'content-disposition': 'attachment; filename="' + name + '"', 'content-length': bytes.byteLength, 'cache-control': 'no-store' })
  res.end(bytes)
}

async function serveFile(res: ServerResponse, path: string, mime: string, name?: string) {
  const info = await stat(path).catch(() => null)
  if (!info?.isFile()) throw new HttpError(404, 'Arquivo não encontrado.')
  const disposition = name ? { 'content-disposition': 'attachment; filename="' + name + '"' } : {}
  res.writeHead(200, { 'content-type': mime, 'content-length': info.size, 'cache-control': name ? 'no-store' : 'no-cache', ...disposition })
  const stream = createReadStream(path)
  res.on('close', () => stream.destroy())
  stream.on('error', () => res.destroy())
  stream.pipe(res)
}

const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/
const revisionInput = z.number().int().min(1).max(500)
const buildInput = z.strictObject({ revision: revisionInput, format: z.enum(['rbxl', 'rbxlx']) })
const loginInput = z.strictObject({ username: z.string().regex(usernamePattern), password: z.string().min(1).max(128) })
const newInput = z.strictObject({ name: z.string().trim().min(1).max(64), template: z.enum(templates.map(template => template.id)) })
const sceneInput = z.strictObject({ expected: revisionInput, scene: z.unknown() })
const restoreInput = z.strictObject({ expected: revisionInput, version: revisionInput })
const draftInput = z.strictObject({ revision: revisionInput, brief: z.string().trim().min(1).max(2000), approve: z.literal(true) })

const server = createServer({ requestTimeout: 15_000, headersTimeout: 10_000, maxHeaderSize: 8_192 }, async (req, res) => {
  res.setHeader('x-content-type-options', 'nosniff')
  res.setHeader('referrer-policy', 'no-referrer')
  res.setHeader('x-frame-options', 'DENY')
  res.setHeader('content-security-policy', "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'none'")
  if (secure) res.setHeader('strict-transport-security', 'max-age=31536000')
  try {
    const path = new URL(req.url ?? '/', origin).pathname
    const method = req.method
    if (method === 'GET' && path === '/health') {
      store.db.prepare('SELECT 1').get()
      return send(res, 200, { status: 'ok' })
    }
    if (!path.startsWith('/api/')) {
      if (method !== 'GET') throw new HttpError(405, 'Método não permitido.')
      if (path === '/') return await serveFile(res, join(root, 'dist', 'index.html'), 'text/html; charset=utf-8')
      if (/^\/assets\/[A-Za-z0-9_.-]+\.(js|css)$/.test(path)) return await serveFile(res, join(root, 'dist', path), extname(path) === '.js' ? 'text/javascript' : 'text/css')
      throw new HttpError(404, 'Página não encontrada.')
    }
    rate('ip:' + req.socket.remoteAddress, 3600)
    if (method !== 'GET' && req.headers.origin !== origin.origin) throw new HttpError(403, 'Origem da solicitação inválida.')
    const token = sessionToken(req.headers.cookie)
    if (path === '/api/login' && method === 'POST') {
      rate('login:' + req.socket.remoteAddress, 12)
      const input = loginInput.parse(await body(req))
      rate('login-account:' + input.username, 8)
      const newToken = await login(store, input.username, input.password)
      if (!newToken) throw new HttpError(401, 'Usuário ou senha inválidos.')
      endSession(store, token)
      res.setHeader('set-cookie', sessionCookie(newToken, secure))
      return send(res, 200, { username: input.username })
    }
    const owner = sessionOwner(store, token)
    if (!owner) throw new HttpError(401, 'Entre para acessar o estúdio.')
    rate('user:' + owner, 360)
    if (path === '/api/logout' && method === 'POST') {
      endSession(store, token)
      res.setHeader('set-cookie', sessionCookie('', secure))
      return send(res, 200, { ok: true })
    }
    if (path === '/api/me' && method === 'GET') return send(res, 200, { username: owner })
    if (path === '/api/templates' && method === 'GET') return send(res, 200, templates)
    if (path === '/api/agent' && method === 'GET') return send(res, 200, { enabled: agentEnabled })
    if (path === '/api/builds' && method === 'GET') return send(res, 200, { builds: store.builds(owner), counts: store.buildCounts(owner) })
    if (path === '/api/projects') {
      if (method === 'GET') return send(res, 200, store.projects(owner))
      if (method === 'POST') {
        const input = newInput.parse(await body(req))
        return send(res, 201, store.create(owner, input.template, generateScene(input.name, input.template)))
      }
    }

    const [, api, area, id, action, child, end, ...rest] = path.split('/')
    if (api !== 'api' || area !== 'projects' || !id || !uuid.test(id) || rest.length) throw new HttpError(404, 'Rota não encontrada.')
    if (!action && method === 'GET') return send(res, 200, store.detail(owner, id))
    if (action === 'scene' && !child && method === 'PUT') {
      const input = sceneInput.parse(await body(req))
      return send(res, 200, store.save(owner, id, input.expected, validateScene(input.scene)))
    }
    if (action === 'restore' && !child && method === 'POST') {
      const input = restoreInput.parse(await body(req))
      return send(res, 200, store.save(owner, id, input.expected, input.version))
    }
    if (action === 'export' && child && !end && method === 'GET') {
      const { project } = store.detail(owner, id)
      const version = revisionInput.parse(Number(child))
      const scene = store.scene(owner, id, version)
      return files(res, await exportProject(scene, project.template), 'projeto-v' + version + '.zip', 'application/zip')
    }
    if (action === 'builds' && !child) {
      if (method === 'GET') return send(res, 200, store.builds(owner, id))
      if (method === 'POST') {
        const input = buildInput.parse(await body(req))
        return send(res, 202, store.enqueue(owner, id, input.revision, input.format))
      }
    }
    if (action === 'builds' && child && uuid.test(child) && end === 'artifact' && method === 'GET') {
      const job = store.build(owner, id, child)
      if (job.status !== 'succeeded') throw new HttpError(409, 'O artefato ainda não está disponível.')
      const name = artifactName(job.format)
      return await serveFile(res, join(store.dir, 'builds', job.id, name), 'application/octet-stream', name)
    }
    if (action === 'drafts' && child && !end && uuid.test(child) && method === 'GET') return send(res, 200, store.draft(owner, id, child))
    if (action === 'drafts' && !child) {
      if (method === 'GET') return send(res, 200, store.drafts(owner, id))
      if (method === 'POST') {
        if (!agentEnabled) throw new HttpError(503, 'O operador ainda não habilitou o agente e seu limite mensal.')
        const input = draftInput.parse(await body(req))
        rate('draft:' + owner, 2)
        const { task, scene } = store.startDraft(owner, id, input.revision, input.brief, agentLimit)
        try {
          const result = await draftScene({ key: agentKey!, model: agentModel!, scene, brief: input.brief })
          store.finishDraft(task, result)
          return send(res, 201, { id: task })
        } catch {
          store.finishDraft(task)
          throw new HttpError(502, 'Não foi possível gerar uma proposta válida.')
        }
      }
    }
    throw new HttpError(404, 'Rota não encontrada.')
  } catch (error) {
    if (res.headersSent) return res.destroy()
    if (error instanceof HttpError) return send(res, error.status, { error: error.message })
    if (error instanceof SceneError) return send(res, 422, { error: error.message })
    if (error instanceof z.ZodError) return send(res, 422, { error: 'Campos inválidos: ' + error.issues.map(issue => issue.path.join('.') || 'documento').join(', ') })
    console.error(error)
    return send(res, 500, { error: 'Erro interno.' })
  }
})
server.listen(port, host, () => console.log('Game Factory AI · ' + origin.origin))
for (const signal of ['SIGINT', 'SIGTERM'] as const) process.on(signal, () => server.close(() => store.db.close()))
