import { randomUUID } from 'node:crypto'
import { mkdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import type { BuildFormat } from '../../engine/compiler/build.ts'
import type { TemplateId } from '../../library/templates/catalog.ts'
import type { Scene } from '../scene-schema/scene.ts'

export class HttpError extends Error {
  status: number
  constructor(status: number, message: string) {
    super(message)
    this.status = status
  }
}

export type Project = { id: string; name: string; template: TemplateId; current: number; createdAt: string }
export type Build = { id: string; projectId: string; revision: number; format: BuildFormat; status: 'queued' | 'running' | 'succeeded' | 'failed'; createdAt: string; startedAt: string | null; finishedAt: string | null; bytes: number | null; sha256: string | null; log: string }
export type AgentTask = { id: string; revision: number; brief: string; status: 'running' | 'review' | 'failed'; summary: string | null; usage: { input_tokens: number; output_tokens: number } | null; createdAt: string }
type AgentResult = { draft: Scene; summary: string; usage: AgentTask['usage'] }
type RowProject = Omit<Project, 'createdAt'> & { owner: string; created_at: string }
type RowBuild = { id: string; project_id: string; revision: number; format: BuildFormat; status: Build['status']; created_at: string; started_at: string | null; finished_at: string | null; bytes: number | null; sha256: string | null; log: string }
const now = () => new Date().toISOString()
const projectView = ({ id, name, template, current, created_at }: RowProject): Project => ({ id, name, template, current, createdAt: created_at })
const buildView = (row: RowBuild): Build => ({
  id: row.id, projectId: row.project_id, revision: row.revision, format: row.format, status: row.status, createdAt: row.created_at,
  startedAt: row.started_at, finishedAt: row.finished_at, bytes: row.bytes, sha256: row.sha256, log: row.log,
})

export function openStore(directory = process.env.FACTORY_DATA || '.factory') {
  const dir = resolve(directory)
  mkdirSync(dir, { recursive: true, mode: 0o700 })
  const db = new DatabaseSync(join(dir, 'factory.sqlite'))
  db.exec('PRAGMA busy_timeout=5000; PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON;')
  db.exec(
    'CREATE TABLE IF NOT EXISTS users (username TEXT PRIMARY KEY, salt TEXT NOT NULL, hash TEXT NOT NULL);' +
    'CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES users(username), expires INTEGER NOT NULL);' +
    'CREATE TABLE IF NOT EXISTS projects (id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES users(username), name TEXT NOT NULL, template TEXT NOT NULL, current INTEGER NOT NULL, created_at TEXT NOT NULL);' +
    'CREATE INDEX IF NOT EXISTS projects_owner ON projects(owner);' +
    'CREATE TABLE IF NOT EXISTS revisions (project_id TEXT NOT NULL REFERENCES projects(id), version INTEGER NOT NULL, scene TEXT NOT NULL, reason TEXT NOT NULL, created_at TEXT NOT NULL, PRIMARY KEY(project_id, version));' +
    'CREATE TABLE IF NOT EXISTS builds (id TEXT PRIMARY KEY, project_id TEXT NOT NULL, revision INTEGER NOT NULL, format TEXT NOT NULL, status TEXT NOT NULL, log TEXT NOT NULL DEFAULT \'\', created_at TEXT NOT NULL, started_at TEXT, lease INTEGER, finished_at TEXT, bytes INTEGER, sha256 TEXT, FOREIGN KEY(project_id,revision) REFERENCES revisions(project_id,version));' +
    'CREATE INDEX IF NOT EXISTS builds_queue ON builds(status, created_at);' +
    'CREATE INDEX IF NOT EXISTS builds_project ON builds(project_id, created_at);' +
    'CREATE TABLE IF NOT EXISTS agent_tasks (id TEXT PRIMARY KEY, project_id TEXT NOT NULL, revision INTEGER NOT NULL, brief TEXT NOT NULL, status TEXT NOT NULL, created_at TEXT NOT NULL, lease INTEGER, draft TEXT, summary TEXT, usage TEXT, FOREIGN KEY(project_id,revision) REFERENCES revisions(project_id,version));' +
    'CREATE INDEX IF NOT EXISTS agent_tasks_project ON agent_tasks(project_id, created_at);' +
    'CREATE TABLE IF NOT EXISTS audit (id INTEGER PRIMARY KEY, owner TEXT NOT NULL, event TEXT NOT NULL, target TEXT, created_at TEXT NOT NULL);'
  )
  const audit = (owner: string, event: string, target: string | null = null) => db.prepare('INSERT INTO audit(owner,event,target,created_at) VALUES(?,?,?,?)').run(owner, event, target, now())
  function transaction<T>(work: () => T): T {
    db.exec('BEGIN IMMEDIATE')
    try {
      const result = work()
      db.exec('COMMIT')
      return result
    } catch (error) {
      db.exec('ROLLBACK')
      throw error
    }
  }
  function owned(owner: string, id: string) {
    const row = db.prepare('SELECT * FROM projects WHERE owner=? AND id=?').get(owner, id) as RowProject | undefined
    if (!row) throw new HttpError(404, 'Projeto não encontrado.')
    return row
  }
  function readRevision(id: string, version: number) {
    const row = db.prepare('SELECT scene FROM revisions WHERE project_id=? AND version=?').get(id, version) as { scene: string } | undefined
    if (!row) throw new HttpError(404, 'Versão não encontrada.')
    return JSON.parse(row.scene) as Scene
  }

  return {
    dir, db, audit,
    projects(owner: string) {
      return (db.prepare('SELECT * FROM projects WHERE owner=? ORDER BY created_at DESC').all(owner) as RowProject[]).map(projectView)
    },
    create(owner: string, template: TemplateId, scene: Scene) {
      return transaction(() => {
        if ((db.prepare('SELECT count(*) AS n FROM projects WHERE owner=?').get(owner)?.n as number) >= 100) throw new HttpError(429, 'Limite de 100 projetos atingido.')
        const id = randomUUID()
        db.prepare('INSERT INTO projects VALUES(?,?,?,?,?,?)').run(id, owner, scene.scene.name, template, 1, now())
        db.prepare('INSERT INTO revisions VALUES(?,?,?,?,?)').run(id, 1, JSON.stringify(scene), 'Criação', now())
        audit(owner, 'project.created', id)
        return projectView(owned(owner, id))
      })
    },
    detail(owner: string, id: string) {
      const project = projectView(owned(owner, id))
      const revisions = db.prepare('SELECT version, reason, created_at AS createdAt FROM revisions WHERE project_id=? ORDER BY version DESC LIMIT 100').all(id) as { version: number; reason: string; createdAt: string }[]
      return { project, scene: readRevision(id, project.current), revisions }
    },
    scene(owner: string, id: string, version: number) {
      owned(owner, id)
      return readRevision(id, version)
    },
    save(owner: string, id: string, expected: number, document: Scene | number) {
      return transaction(() => {
        const project = owned(owner, id)
        if (project.current !== expected) throw new HttpError(409, 'Há uma versão mais recente. Reabra o projeto antes de salvar.')
        if (expected >= 500) throw new HttpError(429, 'Limite de 500 revisões atingido.')
        const scene = typeof document === 'number' ? readRevision(id, document) : document
        const revision = expected + 1
        db.prepare('INSERT INTO revisions VALUES(?,?,?,?,?)').run(id, revision, JSON.stringify(scene), typeof document === 'number' ? 'Restauração da v' + document : 'Cena salva', now())
        db.prepare('UPDATE projects SET current=?, name=? WHERE id=?').run(revision, scene.scene.name, id)
        audit(owner, 'scene.saved', id)
        return { scene, project: projectView(owned(owner, id)) }
      })
    },
    builds(owner: string, id?: string) {
      if (id) owned(owner, id)
      const rows = db.prepare('SELECT b.* FROM builds b JOIN projects p ON p.id=b.project_id WHERE p.owner=?' + (id ? ' AND p.id=?' : '') + ' ORDER BY b.created_at DESC LIMIT 100').all(...(id ? [owner, id] : [owner]))
      return (rows as RowBuild[]).map(buildView)
    },
    buildCounts(owner: string) {
      const counts = { queued: 0, running: 0, succeeded: 0, failed: 0 }
      const rows = db.prepare('SELECT b.status, count(*) AS n FROM builds b JOIN projects p ON p.id=b.project_id WHERE p.owner=? GROUP BY b.status').all(owner) as { status: Build['status']; n: number }[]
      for (const row of rows) counts[row.status] = row.n
      return counts
    },
    enqueue(owner: string, id: string, version: number, format: BuildFormat) {
      return transaction(() => {
        owned(owner, id)
        readRevision(id, version)
        const existing = db.prepare("SELECT * FROM builds WHERE project_id=? AND revision=? AND format=? AND status IN ('queued','running')").get(id, version, format)
        if (existing) return buildView(existing as RowBuild)
        const count = db.prepare("SELECT count(*) AS n FROM builds b JOIN projects p ON p.id=b.project_id WHERE p.owner=? AND b.status IN ('queued','running')").get(owner)?.n as number
        if (count >= 5) throw new HttpError(429, 'Aguarde a fila de compilações.')
        if ((db.prepare('SELECT count(*) AS n FROM builds WHERE project_id=?').get(id)?.n as number) >= 100) throw new HttpError(429, 'Limite de 100 compilações deste projeto atingido.')
        const job = randomUUID()
        db.prepare("INSERT INTO builds(id,project_id,revision,format,status,created_at) VALUES(?,?,?,?,'queued',?)").run(job, id, version, format, now())
        audit(owner, 'build.queued', job)
        return buildView(db.prepare('SELECT * FROM builds WHERE id=?').get(job) as RowBuild)
      })
    },
    build(owner: string, id: string, job: string) {
      owned(owner, id)
      const row = db.prepare('SELECT * FROM builds WHERE project_id=? AND id=?').get(id, job)
      if (!row) throw new HttpError(404, 'Compilação não encontrada.')
      return buildView(row as RowBuild)
    },
    claim() {
      return transaction(() => {
        const time = Date.now()
        db.prepare("UPDATE builds SET status='failed', finished_at=?, log=log || char(10) || 'Execução interrompida. Enfileire uma nova compilação.' WHERE status='running' AND lease<?").run(now(), time)
        const row = db.prepare("UPDATE builds SET status='running', started_at=?, lease=? WHERE id=(SELECT id FROM builds WHERE status='queued' ORDER BY created_at LIMIT 1) RETURNING *").get(now(), time + 300_000) as RowBuild | undefined
        if (!row) return null
        const project = db.prepare('SELECT template FROM projects WHERE id=?').get(row.project_id) as { template: TemplateId }
        return { ...buildView(row), scene: readRevision(row.project_id, row.revision), template: project.template }
      })
    },
    log(job: string, message: string) {
      db.prepare("UPDATE builds SET log=substr(log || ? || char(10), -32000) WHERE id=? AND status='running'").run(message, job)
    },
    finish(job: string, artifact?: { bytes: number; sha256: string }) {
      db.prepare("UPDATE builds SET status=?,finished_at=?,bytes=?,sha256=?,lease=NULL WHERE id=? AND status='running'").run(artifact ? 'succeeded' : 'failed', now(), artifact?.bytes ?? null, artifact?.sha256 ?? null, job)
    },
    startDraft(owner: string, id: string, version: number, brief: string, monthlyLimit: number) {
      return transaction(() => {
        if (owned(owner, id).current !== version) throw new HttpError(409, 'Abra a revisão mais recente para criar uma proposta.')
        db.prepare("UPDATE agent_tasks SET status='failed', summary='Execução interrompida.', lease=NULL WHERE status='running' AND lease<?").run(Date.now())
        if (db.prepare("SELECT id FROM agent_tasks WHERE status='running' LIMIT 1").get()) throw new HttpError(429, 'Há uma proposta em execução. Tente novamente quando terminar.')
        const month = now().slice(0, 7) + '-01T00:00:00.000Z'
        const count = db.prepare('SELECT count(*) AS n FROM agent_tasks WHERE created_at>=?').get(month)?.n as number
        if (count >= monthlyLimit) throw new HttpError(429, 'Limite mensal de propostas atingido.')
        const task = randomUUID()
        db.prepare("INSERT INTO agent_tasks(id,project_id,revision,brief,status,created_at,lease) VALUES(?,?,?,?,'running',?,?)").run(task, id, version, brief, now(), Date.now() + 90_000)
        audit(owner, 'agent.requested', task)
        return { task, scene: readRevision(id, version) }
      })
    },
    drafts(owner: string, id: string): AgentTask[] {
      owned(owner, id)
      return db.prepare('SELECT id,revision,brief,status,summary,usage,created_at AS createdAt,lease FROM agent_tasks WHERE project_id=? ORDER BY created_at DESC LIMIT 20').all(id).map(row => {
        const status = row.status === 'running' && Number(row.lease) < Date.now() ? 'failed' : row.status
        const summary = status === 'failed' && !row.summary ? 'Execução interrompida.' : row.summary
        return { id: row.id, revision: row.revision, brief: row.brief, status, summary, usage: row.usage ? JSON.parse(String(row.usage)) : null, createdAt: row.createdAt } as AgentTask
      })
    },
    draft(owner: string, id: string, task: string) {
      owned(owner, id)
      const row = db.prepare("SELECT revision,draft FROM agent_tasks WHERE project_id=? AND id=? AND status='review'").get(id, task)
      if (!row?.draft) throw new HttpError(404, 'Proposta não encontrada.')
      return { revision: row.revision as number, scene: JSON.parse(String(row.draft)) as Scene }
    },
    finishDraft(task: string, result?: AgentResult) {
      db.prepare("UPDATE agent_tasks SET status=?, draft=?, summary=?, usage=?, lease=NULL WHERE id=? AND status='running'").run(
        result ? 'review' : 'failed', result ? JSON.stringify(result.draft) : null, result?.summary ?? 'Proposta indisponível. A revisão salva foi preservada.', result?.usage ? JSON.stringify(result.usage) : null, task,
      )
    },
  }
}
export type Store = ReturnType<typeof openStore>
