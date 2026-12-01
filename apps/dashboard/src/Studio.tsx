import { useState } from 'react'
import type { ChangeEvent } from 'react'
import { Box, Copy, Download, Folder, Grid3X3, Move, Plus, Redo2, RotateCw, Save, Scaling, Trash2, Undo2, Upload } from 'lucide-react'
import { materials, part, validateScene } from '../../../packages/scene-schema/scene.ts'
import type { Part, Scene, SceneObject, Vec3 } from '../../../packages/scene-schema/scene.ts'
import { Viewport } from './Viewport.tsx'
import type { Transform } from './Viewport.tsx'
import { message } from './client.ts'

type Edit = { past: Scene[]; scene: Scene; future: Scene[] }
type History = { version: number; reason: string; createdAt: string }
export type StudioProps = {
  initial: Scene; project: { id: string; current: number; name: string }; revisions: History[];
  draft?: Scene;
  busy: boolean; changed: (isDirty: boolean) => void; save: (scene: Scene) => Promise<void>; restore: (revision: number) => Promise<void>;
}

function numberField(value: number, onValue: (n: number) => void, label: string) {
  return <input aria-label={label} key={label + ':' + value} type="number" step="any" defaultValue={value}
    onBlur={event => {
      const n = event.currentTarget.valueAsNumber
      if (Number.isFinite(n) && n !== value) onValue(n)
      else event.currentTarget.value = String(value)
    }}
    onKeyDown={event => { if (event.key === 'Enter') event.currentTarget.blur() }} />
}

export function Studio({ initial, project, revisions, busy, changed, save, restore, draft }: StudioProps) {
  const [edit, setEdit] = useState<Edit>({ past: draft ? [initial] : [], scene: draft ?? initial, future: [] })
  const [selection, setSelection] = useState<string[]>([])
  const [mode, setMode] = useState<Transform>('translate')
  const [snap, setSnap] = useState(false)
  const [ortho, setOrtho] = useState(true)
  const [error, setError] = useState('')
  const objects = edit.scene.scene.objects
  const selected = selection.length === 1 ? objects.find(item => item.id === selection[0]) : undefined
  const dirty = JSON.stringify(initial) !== JSON.stringify(edit.scene)
  const select = (id: string, multi = false) => setSelection(previous => multi ? (previous.includes(id) ? previous.filter(item => item !== id) : [...previous, id]) : [id])

  function apply(scene: Scene) {
    if (busy || JSON.stringify(scene) === JSON.stringify(edit.scene)) return false
    try { validateScene(scene) }
    catch (failure) { setError(message(failure)); return false }
    setError('')
    setEdit({ past: [...edit.past.slice(-49), edit.scene], scene, future: [] })
    changed(JSON.stringify(initial) !== JSON.stringify(scene))
    return true
  }
  const replace = (entries: SceneObject[]) => apply({ ...edit.scene, scene: { ...edit.scene.scene, objects: entries } })
  const update = (id: string, change: Partial<Part> | Pick<SceneObject, 'name'>) =>
    replace(objects.map(item => item.id === id ? { ...item, ...change } as SceneObject : item))

  function history(redo: boolean) {
    const next = redo ? edit.future[0] : edit.past.at(-1)
    if (!next) return
    setError('')
    setEdit(redo ? { past: [...edit.past, edit.scene], scene: next, future: edit.future.slice(1) } :
      { past: edit.past.slice(0, -1), scene: next, future: [edit.scene, ...edit.future] })
    changed(JSON.stringify(initial) !== JSON.stringify(next))
    setSelection([])
  }

  function addPart() {
    const id = crypto.randomUUID()
    if (replace([...objects, part(id, 'Peça ' + id.slice(0, 6), [0, 3, 7], [4, 4, 4], '#a89aff', { parentId: selected?.type === 'Folder' ? selected.id : null })])) select(id)
  }

  function duplicate() {
    const created = objects.flatMap(item => {
      if (item.type === 'Folder' || !selection.includes(item.id)) return []
      const id = crypto.randomUUID()
      return [{ ...item, id, name: item.name.slice(0, 49) + ' ' + id.slice(0, 6), position: [item.position[0] + 2, item.position[1], item.position[2] + 2] as Vec3 }]
    })
    if (created.length && replace([...objects, ...created])) setSelection(created.map(item => item.id))
  }

  function group() {
    const id = crypto.randomUUID()
    const groupObject: SceneObject = { id, parentId: null, type: 'Folder', name: 'Grupo ' + id.slice(0, 6) }
    if (replace([...objects.map(item => selection.includes(item.id) ? { ...item, parentId: id } : item), groupObject])) select(id)
  }

  function remove() {
    const deleting = new Set(selection)
    for (let pass = 0; pass < 12; pass++) {
      for (const item of objects) if (item.parentId && deleting.has(item.parentId)) deleting.add(item.id)
    }
    if (replace(objects.filter(item => !deleting.has(item.id)))) setSelection([])
  }

  async function importFile(event: ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return
    try {
      if (file.size > 512 * 1024) throw new Error('Limite de 512 KiB por cena.')
      if (apply(validateScene(JSON.parse(await file.text())))) setSelection([])
    } catch (failure) { setError(message(failure)) }
  }

  function tree(parent: string | null, depth = 0) {
    return objects.filter(item => item.parentId === parent).map(item =>
      <div key={item.id}>
        <button className={'treeRow ' + (selection.includes(item.id) ? 'selected' : '')} style={{ paddingLeft: 10 + depth * 14 }}
          aria-pressed={selection.includes(item.id)} onClick={event => select(item.id, event.shiftKey || event.ctrlKey || event.metaKey)}>
          {item.type === 'Folder' ? <Folder size={15} /> : <Box size={15} />} <span>{item.name}</span>
        </button>
        {item.type === 'Folder' && tree(item.id, depth + 1)}
      </div>)
  }

  return <>
    <div className="pageHead"><div><h1>{project.name}</h1><p>Game Studio · versão {project.current}{dirty ? ' · alterações locais' : ''}</p></div>
      <button className="primary" disabled={busy || !dirty} onClick={() => void save(edit.scene)}><Save size={16} /> Salvar cena</button></div>
    {error && <p className="error" role="alert">{error}</p>}
    <div className="studio">
      <section className="pane hierarchy"><div className="paneTitle"><h2>Hierarquia</h2><span>{objects.length}</span></div>
        <div className="treeRoot"><Folder size={16} /> Workspace</div><div className="tree">{tree(null)}</div>
      </section>
      <section className="pane viewport">
        <div className="toolRow">
          <button title="Adicionar peça" aria-label="Adicionar peça" onClick={addPart}><Plus size={17} /></button>
          <button title="Duplicar peças" aria-label="Duplicar peças" disabled={!selection.length} onClick={duplicate}><Copy size={15} /></button>
          <button title="Agrupar seleção" aria-label="Agrupar seleção" disabled={!selection.length} onClick={group}><Folder size={16} /></button>
          <button title="Excluir seleção" aria-label="Excluir seleção" disabled={!selection.length} onClick={remove}><Trash2 size={15} /></button>
          <span className="toolDivider" />
          {([['translate', Move, 'Mover'], ['rotate', RotateCw, 'Rotacionar'], ['scale', Scaling, 'Redimensionar']] as const).map(([value, Icon, label]) =>
            <button key={value} title={label} aria-label={label} aria-pressed={mode === value} onClick={() => setMode(value)}><Icon size={16} /></button>)}
          <button title="Ajustar à grade" aria-label="Ajustar à grade" aria-pressed={snap} onClick={() => setSnap(!snap)}><Grid3X3 size={16} /></button>
          <button className="cameraMode" onClick={() => setOrtho(!ortho)}>{ortho ? 'Ortográfica' : 'Perspectiva'}</button>
        </div>
        <div className="canvas"><Viewport scene={edit.scene} selection={selection} mode={mode} ortho={ortho} snap={snap} select={select} update={update} /></div>
        <div className="viewportFoot">Pré-visualização aproximada — não representa integralmente o motor gráfico Roblox.</div>
      </section>
      <section className="pane properties">
        <div className="paneTitle"><h2>Propriedades</h2>{selected && <span>{selected.type}</span>}</div>
        {!selected && <p className="muted panePad">{selection.length ? selection.length + ' objetos selecionados.' : 'Selecione um objeto para editar.'}</p>}
        {selected && <div className="panePad formStack">
          <label>Nome<input key={selected.id + selected.name} defaultValue={selected.name} onBlur={event => { if (event.currentTarget.value !== selected.name && !update(selected.id, { name: event.currentTarget.value })) event.currentTarget.value = selected.name }} onKeyDown={event => { if (event.key === 'Enter') event.currentTarget.blur() }} /></label>
          {selected.type !== 'Folder' && <>
            {([['position', 'Posição'], ['rotation', 'Rotação'], ['size', 'Dimensões']] as const).map(([key, label]) =>
              <div key={key} className="vector"><span>{label}</span><div>{selected[key].map((value, index) =>
                numberField(value, n => { const vector = [...selected[key]] as Vec3; vector[index] = n; update(selected.id, { [key]: vector }) }, label + ' ' + 'XYZ'[index]))}</div></div>)}
            <label>Material<select value={selected.material} onChange={event => update(selected.id, { material: event.target.value as Part['material'] })}>{materials.map(value => <option key={value}>{value}</option>)}</select></label>
            <label className="check">Cor<input type="color" value={selected.color} onChange={event => update(selected.id, { color: event.target.value })} /></label>
            <label>Transparência{numberField(selected.transparency, n => update(selected.id, { transparency: n }), 'Transparência')}</label>
            <label className="check"><input type="checkbox" checked={selected.anchored} onChange={event => update(selected.id, { anchored: event.target.checked })} /> Ancorado</label>
            <label className="check"><input type="checkbox" checked={selected.canCollide} onChange={event => update(selected.id, { canCollide: event.target.checked })} /> Colisão</label>
          </>}
        </div>}
      </section>
    </div>
    <div className="pane studioFoot">
      <div className="inlineActions">
        <button aria-label="Desfazer" disabled={!edit.past.length || busy} onClick={() => history(false)}><Undo2 size={16} /> Desfazer</button>
        <button aria-label="Refazer" disabled={!edit.future.length || busy} onClick={() => history(true)}><Redo2 size={16} /> Refazer</button>
        <label className="button"><Upload size={16} /> Importar cena<input type="file" accept=".json,application/json" onChange={event => void importFile(event)} /></label>
        <a className="button" href={'/api/projects/' + project.id + '/export/' + project.current}><Download size={16} /> Exportar Rojo</a>
      </div>
      <div className="inlineActions"><label htmlFor="restore">Histórico</label>
        <select id="restore" value="" disabled={busy || dirty || revisions.length < 2} onChange={event => { if (event.target.value) void restore(Number(event.target.value)) }}>
          <option value="">Restaurar versão salva</option>{revisions.filter(item => item.version !== project.current).map(item => <option key={item.version} value={item.version}>v{item.version} · {item.reason}</option>)}
        </select>
      </div>
    </div>
  </>
}
