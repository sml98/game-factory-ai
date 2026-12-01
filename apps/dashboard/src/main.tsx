import { lazy, Suspense, useEffect, useState } from 'react'
import type { FormEvent } from 'react'
import { createRoot } from 'react-dom/client'
import { ArrowDownToLine, ArrowRight, Boxes, CheckCircle2, ChevronRight, CircleAlert, FlaskConical, FolderOpen, Hammer, Layers3, LayoutDashboard, LogOut, Plus, Sparkles, Terminal, Workflow } from 'lucide-react'
import type { AgentTask, Build, Project } from '../../../packages/database/store.ts'
import type { Scene } from '../../../packages/scene-schema/scene.ts'
import type { templates } from '../../../library/templates/catalog.ts'
import { api, formatTime, message } from './client.ts'
import './style.css'
const Studio = lazy(async () => ({ default: (await import('./Studio.tsx')).Studio }))

type Template = typeof templates[number]
type ProjectDetail = { project: Project; scene: Scene; revisions: { version: number; reason: string; createdAt: string }[] }
const pages = [
  { id: 'overview', name: 'Visão geral', icon: LayoutDashboard },
  { id: 'projects', name: 'Projetos', icon: FolderOpen },
  { id: 'studio', name: 'Game Studio', icon: Boxes },
  { id: 'library', name: 'Biblioteca', icon: Layers3 },
  { id: 'agents', name: 'Agentes', icon: Sparkles },
  { id: 'builds', name: 'Compilação', icon: Hammer },
  { id: 'tests', name: 'Testes', icon: FlaskConical },
  { id: 'integrations', name: 'Integrações', icon: Workflow },
] as const
type Page = typeof pages[number]['id']
const status = { queued: 'Na fila', running: 'Compilando', succeeded: 'Validada', failed: 'Falhou' }

function Brand() {
  return <div className="brand"><div className="brandMark"><Boxes size={24} /></div><div>Game Factory <strong>AI</strong><span>Estúdio Roblox</span></div></div>
}

function Login({ authenticated }: { authenticated: (username: string) => void }) {
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const values = new FormData(event.currentTarget)
    setBusy(true)
    setError('')
    try { authenticated((await api<{ username: string }>('/login', 'POST', Object.fromEntries(values))).username) }
    catch (failure) { setError(message(failure)) }
    finally { setBusy(false) }
  }
  return <div className="loginWrap"><section className="loginCard"><Brand /><h1>Entre no estúdio</h1>
    <form onSubmit={submit} className="formStack">
      <label>Usuário<input name="username" autoComplete="username" required maxLength={40} /></label>
      <label>Senha<input name="password" type="password" autoComplete="current-password" required maxLength={128} /></label>
      {error && <p className="error" role="alert">{error}</p>}
      <button className="primary" disabled={busy}>{busy ? 'Entrando…' : 'Entrar'} <ArrowRight size={17} /></button>
    </form>
  </section></div>
}

function BuildTable({ builds, open, projects, tests = false }: { builds: Build[]; open: (id: string) => void; projects: Project[]; tests?: boolean }) {
  if (!builds.length) return <p className="empty">{tests ? 'Nenhuma compilação terminou com resultado de testes.' : 'Nenhuma compilação registrada.'}</p>
  return <div className="tableScroll"><table><thead><tr><th>Projeto</th><th>Formato</th><th>Estado</th><th>Criada em</th><th>Log e artefato</th></tr></thead>
    <tbody>{builds.map(job => <tr key={job.id}>
      <td><button className="link" onClick={() => open(job.projectId)}>{projects.find(project => project.id === job.projectId)?.name ?? job.projectId}</button><small>Versão {job.revision}</small></td>
      <td><code>{job.format.toUpperCase()}</code></td>
      <td><span className={'status ' + job.status}>{status[job.status]}</span></td>
      <td>{formatTime(job.createdAt)}</td>
      <td className="tableActions"><details><summary><Terminal size={14} /> Log</summary><pre>{job.log || 'Aguardando saída do worker.'}</pre><small>ID da compilação <code>{job.id}</code></small>{job.sha256 && <small>SHA-256 <code>{job.sha256}</code></small>}</details>
        {job.status === 'succeeded' && <a className="button compact" aria-label={'Baixar ' + job.format.toUpperCase()} href={'/api/projects/' + job.projectId + '/builds/' + job.id + '/artifact'}><ArrowDownToLine size={15} /> Baixar</a>}
      </td>
    </tr>)}</tbody></table></div>
}

function App() {
  const [username, setUsername] = useState<string | null | undefined>(undefined)
  const [page, setPage] = useState<Page>('overview')
  const [projects, setProjects] = useState<Project[]>([])
  const [library, setLibrary] = useState<Template[]>([])
  const [builds, setBuilds] = useState<Build[]>([])
  const [buildCounts, setBuildCounts] = useState<Record<Build['status'], number>>({ queued: 0, running: 0, succeeded: 0, failed: 0 })
  const [detail, setDetail] = useState<ProjectDetail | null>(null)
  const [busy, setBusy] = useState(false)
  const [dirty, setDirty] = useState(false)
  const [error, setError] = useState('')
  const [notice, setNotice] = useState('')
  const [create, setCreate] = useState(false)
  const [template, setTemplate] = useState<Template['id']>('animal')
  const [format, setFormat] = useState<'rbxl' | 'rbxlx'>('rbxl')
  const [search, setSearch] = useState('')
  const [agentEnabled, setAgentEnabled] = useState(false)
  const [drafts, setDrafts] = useState<AgentTask[]>([])
  const [activeDraft, setActiveDraft] = useState<{ id: string; scene: Scene } | null>(null)
  const projectId = detail?.project.id

  useEffect(() => {
    api<{ username: string }>('/me').then(result => setUsername(result.username), () => setUsername(null))
  }, [])
  useEffect(() => {
    if (!username) return
    let current = true
    Promise.all([api<Project[]>('/projects'), api<Template[]>('/templates'), api<{ enabled: boolean }>('/agent')]).then(([items, templates, agent]) => {
      if (current) { setProjects(items); setLibrary(templates); setAgentEnabled(agent.enabled) }
    }, failure => { if (current) setError(message(failure)) })
    const load = () => api<{ builds: Build[]; counts: Record<Build['status'], number> }>('/builds').then(result => {
      if (current) { setBuilds(result.builds); setBuildCounts(result.counts) }
    }, failure => { if (current) setError(message(failure)) })
    void load()
    const timer = setInterval(() => void load(), 2200)
    return () => { current = false; clearInterval(timer) }
  }, [username])
  useEffect(() => {
    if (!projectId || page !== 'agents') return
    let current = true
    setDrafts([])
    api<AgentTask[]>('/projects/' + projectId + '/drafts').then(items => {
      if (current) setDrafts(items)
    }, failure => { if (current) setError(message(failure)) })
    return () => { current = false }
  }, [projectId, page])
  useEffect(() => {
    if (!dirty) return
    const warn = (event: BeforeUnloadEvent) => { event.preventDefault(); event.returnValue = '' }
    window.addEventListener('beforeunload', warn)
    return () => window.removeEventListener('beforeunload', warn)
  }, [dirty])

  async function action(work: () => Promise<void>) {
    setBusy(true)
    setError('')
    setNotice('')
    try { await work() }
    catch (failure) { setError(message(failure)) }
    finally { setBusy(false) }
  }
  async function open(id: string) {
    if (busy || (dirty && id !== detail?.project.id && !window.confirm('Descartar alterações locais da cena?'))) return
    if (id === detail?.project.id) { setPage('studio'); return }
    await action(async () => {
      setDetail(await api<ProjectDetail>('/projects/' + id))
      setActiveDraft(null)
      setDirty(false)
      setPage('studio')
    })
  }

  async function newProject(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (dirty && !window.confirm('Descartar alterações locais da cena atual?')) return
    const name = new FormData(event.currentTarget).get('name')
    await action(async () => {
      const project = await api<Project>('/projects', 'POST', { name, template })
      setProjects(previous => [project, ...previous])
      setDetail(await api<ProjectDetail>('/projects/' + project.id))
      setActiveDraft(null)
      setCreate(false)
      setDirty(false)
      setPage('studio')
    })
  }

  async function saveScene(scene: Scene | number) {
    if (!detail) return
    const { id, current } = detail.project
    await action(async () => {
      if (typeof scene === 'number') await api('/projects/' + id + '/restore', 'POST', { expected: current, version: scene })
      else await api('/projects/' + id + '/scene', 'PUT', { expected: current, scene })
      const updated = await api<ProjectDetail>('/projects/' + id)
      setDetail(updated)
      setActiveDraft(null)
      setProjects(previous => previous.map(item => item.id === id ? updated.project : item))
      setDirty(false)
      setNotice('Versão ' + updated.project.current + ' salva.')
    })
  }

  async function compile() {
    if (!detail) return
    await action(async () => {
      const { id, current } = detail.project
      const job = await api<Build>('/projects/' + id + '/builds', 'POST', { revision: current, format })
      setBuilds(items => [job, ...items.filter(item => item.id !== job.id)])
      setNotice('Versão ' + current + ' enfileirada.')
    })
  }

  function newDialog(value: Template['id'] = 'animal') {
    setTemplate(value)
    setCreate(true)
    setError('')
  }

  async function propose(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!detail) return
    const form = event.currentTarget
    const values = new FormData(form)
    const { id, current } = detail.project
    await action(async () => {
      try {
        await api('/projects/' + id + '/drafts', 'POST', { brief: values.get('brief'), revision: current, approve: values.has('approve') })
        form.reset()
        setNotice('Proposta disponível para revisão.')
      } finally {
        setDrafts(await api<AgentTask[]>('/projects/' + id + '/drafts'))
      }
    })
  }

  async function review(task: AgentTask) {
    if (!detail || busy || dirty) return
    await action(async () => {
      const { id } = detail.project
      const proposal = await api<{ revision: number; scene: Scene }>('/projects/' + id + '/drafts/' + task.id)
      const latest = await api<ProjectDetail>('/projects/' + id)
      if (proposal.revision !== latest.project.current) throw new Error('A proposta usa uma revisão antiga. Gere outra para a versão atual.')
      setDetail(latest)
      setActiveDraft({ id: task.id, scene: proposal.scene })
      setDirty(JSON.stringify(proposal.scene) !== JSON.stringify(latest.scene))
      setPage('studio')
      setNotice('Proposta aberta no editor. Salve a cena para aplicá-la.')
    })
  }

  if (username === undefined) return <div className="loginWrap"><p>Carregando estúdio…</p></div>
  if (username === null) return <Login authenticated={setUsername} />

  const activePage = pages.find(item => item.id === page)!
  const running = buildCounts.running + buildCounts.queued
  const succeed = buildCounts.succeeded
  const failures = buildCounts.failed

  return <div className="shell">
    <aside className="sidebar"><Brand /><nav aria-label="Navegação principal">
      {pages.map(({ id, name, icon: Icon }) => <button key={id} aria-label={name} aria-current={id === page ? 'page' : undefined} onClick={() => { setPage(id); setNotice('') }}><Icon size={18} /><span>{name}</span></button>)}
    </nav><div className="account"><span className="avatar">{username.slice(0, 2).toUpperCase()}</span><div>{username}<span>Conta do estúdio</span></div>
      <button aria-label="Sair" title="Sair" className="icon" disabled={busy} onClick={() => {
        if (dirty && !window.confirm('Sair e descartar alterações locais?')) return
        void action(async () => {
          await api('/logout', 'POST')
          setUsername(null)
          setProjects([])
          setBuilds([])
          setBuildCounts({ queued: 0, running: 0, succeeded: 0, failed: 0 })
          setDetail(null)
          setActiveDraft(null)
          setDirty(false)
          setPage('overview')
        })
      }}><LogOut size={17} /></button></div></aside>
    <div className="main"><header className="topbar"><span>Espaço de trabalho</span><ChevronRight size={13} /><span>{activePage.name}</span></header>
      <main>
        {!create && error && <p className="error" role="alert"><CircleAlert size={17} /> {error}</p>}
        {notice && <p className="notice" role="status"><CheckCircle2 size={16} /> {notice}</p>}
        {page === 'overview' && <>
          <section className="hero"><div><h1>Game Factory AI</h1><p>Crie cenas Roblox, valide o DataModel e exporte builds do seu projeto.</p>
            <button className="primary" onClick={() => newDialog()}><Plus size={18} /> Novo projeto</button></div><Boxes strokeWidth={0.8} size={110} aria-hidden="true" /></section>
          <div className="metrics">{[
            ['Projetos', projects.length, FolderOpen],
            ['Na fila ou em execução', running, Hammer],
            ['Builds validadas', succeed, CheckCircle2],
            ['Falhas de compilação', failures, CircleAlert],
          ].map(([label, count, Icon]) => { const MetricIcon = Icon as typeof Hammer; return <section key={String(label)} className="pane metric"><MetricIcon size={20} /><strong>{String(count)}</strong><span>{String(label)}</span></section> })}</div>
          <section className="pane"><div className="paneTitle"><h2>Compilações recentes</h2><button className="link" onClick={() => setPage('builds')}>Ver histórico <ArrowRight size={15} /></button></div>
            <BuildTable builds={builds.slice(0, 6)} projects={projects} open={id => void open(id)} />
          </section>
        </>}
        {page === 'projects' && <>
          <div className="pageHead"><div><h1>Projetos</h1><p>Abra uma cena ou crie um projeto.</p></div><button className="primary" onClick={() => newDialog()}><Plus size={17} /> Novo projeto</button></div>
          <div className="cardGrid">{projects.map(project => <button className="pane projectCard" key={project.id} onClick={() => void open(project.id)} disabled={busy}>
            <FolderOpen size={23} /><h2>{project.name}</h2><span>Versão {project.current} · {formatTime(project.createdAt)}</span><span className="cardLink">Abrir no estúdio <ArrowRight size={16} /></span></button>)}</div>
          {!projects.length && <p className="empty pane">Nenhum projeto cadastrado.</p>}
        </>}
        {detail && <div hidden={page !== 'studio'}><Suspense fallback={<p>Carregando editor 3D…</p>}><Studio key={detail.project.id + ':' + detail.project.current + ':' + (activeDraft?.id ?? '')} initial={detail.scene} project={detail.project} draft={activeDraft?.scene}
          revisions={detail.revisions} changed={setDirty} busy={busy} save={saveScene} restore={saveScene} /></Suspense></div>}
        {page === 'studio' && !detail && <section className="pane empty"><h1>Game Studio</h1><p>Selecione um projeto para abrir a cena 3D.</p><button onClick={() => setPage('projects')}>Ver projetos</button></section>}
        {page === 'library' && <>
          <div className="pageHead"><div><h1>Biblioteca</h1><p>Templates originais instalados neste estúdio.</p></div><input aria-label="Buscar na biblioteca" placeholder="Buscar templates" value={search} onChange={event => setSearch(event.target.value)} /></div>
          <div className="cardGrid">{library.filter(item => (item.title + ' ' + item.description).toLowerCase().includes(search.toLowerCase())).map(item =>
            <section className="pane projectCard" key={item.id}><Layers3 size={23} /><h2>{item.title}</h2><p>{item.description}</p><span>{item.author} · v{item.version} · {item.license}</span>
              <button onClick={() => newDialog(item.id)}>Usar template <ArrowRight size={16} /></button></section>)}</div>
        </>}
        {page === 'agents' && <>
          <div className="pageHead"><div><h1>Agentes</h1><p>Solicite uma proposta de geometria e revise-a no estúdio.</p></div></div>
          {!detail && <section className="pane empty"><p>Abra um projeto para solicitar ou revisar propostas.</p><button onClick={() => setPage('projects')}>Ver projetos</button></section>}
          {detail && <>
            <section className="pane">
              <div className="paneTitle"><h2>{detail.project.name}</h2><span>Versão {detail.project.current}</span></div>
              {agentEnabled ? <form className="formStack panePad" onSubmit={propose}>
                <label>Pedido<textarea name="brief" rows={4} maxLength={2000} required placeholder="Descreva as peças que deseja acrescentar à cena." /></label>
                <label className="check"><input name="approve" type="checkbox" required /> Autorizo o envio da cena à OpenAI e o consumo da API para esta solicitação.</label>
                <div><button className="primary" disabled={busy || dirty}><Sparkles size={16} /> {busy ? 'Aguarde…' : 'Gerar proposta'}</button></div>
              </form> : <p className="empty">O operador ainda não configurou o provedor e o limite mensal de chamadas. A exportação Rojo continua disponível para agentes externos.</p>}
              {dirty && <p className="empty">Salve ou desfaça as alterações locais antes de usar uma proposta.</p>}
            </section>
            <section className="pane agentHistory"><div className="paneTitle"><h2>Histórico de propostas</h2></div>
              {!drafts.length && <p className="empty">Nenhuma proposta registrada.</p>}
              {drafts.map(task => <div className="panePad agentEntry" key={task.id}><strong>{task.brief}</strong>
                <p>{task.summary ?? 'Gerando proposta…'}</p>
                <small>v{task.revision} · {formatTime(task.createdAt)}{task.usage && ' · ' + (task.usage.input_tokens + task.usage.output_tokens) + ' tokens'}</small>
                {task.status === 'review' && <button onClick={() => void review(task)} disabled={busy || dirty || task.revision !== detail.project.current}>Revisar no estúdio <ArrowRight size={15} /></button>}
              </div>)}
            </section>
          </>}
        </>}
        {page === 'builds' && <>
          <div className="pageHead"><div><h1>Compilação</h1><p>O Rojo gera arquivos a partir da versão salva.</p></div></div>
          <div className="pane buildForm">
            <label>Projeto<select value={detail?.project.id ?? ''} disabled={busy} onChange={event => {
              const id = event.target.value
              if (!id || (dirty && !window.confirm('Descartar alterações locais da cena?'))) return
              void action(async () => { setDetail(await api<ProjectDetail>('/projects/' + id)); setActiveDraft(null); setDirty(false) })
            }}><option value="" disabled>Selecione um projeto</option>{projects.map(item => <option key={item.id} value={item.id}>{item.name} · v{item.current}</option>)}</select></label>
            <label>Formato<select value={format} onChange={event => setFormat(event.target.value as 'rbxl' | 'rbxlx')}><option value="rbxl">RBXL</option><option value="rbxlx">RBXLX</option></select></label>
            <button className="primary" disabled={!detail || busy || dirty} onClick={() => void compile()}><Hammer size={17} /> Compilar</button>
          </div>
          {dirty && <p className="muted">Salve as alterações da cena para compilar.</p>}
          <section className="pane"><BuildTable builds={builds} projects={projects} open={id => void open(id)} /></section>
        </>}
        {page === 'tests' && <>
          <div className="pageHead"><div><h1>Testes</h1><p>Compilação Luau, verificação do DataModel e economia dos templates aplicáveis.</p></div></div>
          <section className="pane"><BuildTable tests builds={builds.filter(job => job.status === 'succeeded' || job.status === 'failed')} projects={projects} open={id => void open(id)} /></section>
        </>}
        {page === 'integrations' && <>
          <div className="pageHead"><div><h1>Integrações</h1><p>Ferramentas do fluxo de produção.</p></div></div>
          <div className="cardGrid"><section className="pane projectCard"><Hammer size={23} /><h2>Rojo</h2><p>Enfileire uma revisão e acompanhe a saída do worker na página de compilação.</p><button onClick={() => setPage('builds')}>Abrir compilação <ArrowRight size={16} /></button></section>
            <section className="pane projectCard"><Workflow size={23} /><h2>Roblox Open Cloud</h2><p>A publicação em staging e o teste remoto são operados pela CLI com credenciais do servidor. Consulte as instruções em <code>README.md</code>.</p></section>
            <section className="pane projectCard"><Terminal size={23} /><h2>Agente externo</h2><p>Exporte o projeto Rojo para editar em um repositório com Codex e reimporte a cena JSON no estúdio.</p></section></div>
        </>}
      </main>
    </div>
    {create && <div className="backdrop"><section className="dialog pane" role="dialog" aria-modal="true" aria-labelledby="newTitle">
      <h2 id="newTitle">Novo projeto</h2>
      <form className="formStack" onSubmit={newProject}>
        <label>Nome do projeto<input name="name" autoFocus required maxLength={64} defaultValue={library.find(item => item.id === template && item.category === 'Jogo')?.title ?? ''} /></label>
        <label>Template<select value={template} onChange={event => setTemplate(event.target.value as Template['id'])}>{library.map(item => <option key={item.id} value={item.id}>{item.title}</option>)}</select></label>
        {error && <p className="error" role="alert">{error}</p>}
        <div className="inlineActions"><button type="button" disabled={busy} onClick={() => { setCreate(false); setError('') }}>Cancelar</button><button className="primary" disabled={busy}><Plus size={17} /> Criar projeto</button></div>
      </form>
    </section></div>}
  </div>
}

createRoot(document.getElementById('root')!).render(<App />)
