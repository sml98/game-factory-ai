export const materials = ['SmoothPlastic', 'Grass', 'Concrete', 'Wood', 'Neon', 'Slate', 'Sand', 'Glass'] as const
export type Material = typeof materials[number]
export const sceneMeshAssets = ['arch', 'tower', 'roof', 'rocks', 'cave', 'conclave-arch', 'conclave-tunnel', 'conclave-island'] as const
export type SceneMeshAsset = typeof sceneMeshAssets[number]
export type Vec3 = [number, number, number]
export type Part = {
  id: string
  parentId: string | null
  type: 'Part' | 'SpawnLocation'
  name: string
  position: Vec3
  rotation: Vec3
  size: Vec3
  color: string
  material: Material
  anchored: boolean
  canCollide: boolean
  transparency: number
  asset?: SceneMeshAsset
}
export type Group = { id: string; parentId: string | null; type: 'Folder'; name: string }
export type SceneObject = Part | Group
export type Scene = { schemaVersion: '1.0'; scene: { name: string; objects: SceneObject[] } }

export class SceneError extends Error {}

export function validateScene(input: unknown): Scene {
  const fail = (message: string): never => { throw new SceneError(message) }
  function record(value: unknown, keys: string[], label: string): Record<string, unknown> {
    if (value === null || typeof value !== 'object' || Array.isArray(value)) fail(label + ' deve ser um objeto.')
    const result = value as Record<string, unknown>
    if (Object.keys(result).some(key => !keys.includes(key))) fail(label + ' contém propriedades não suportadas nesta versão.')
    return result
  }
  const idPattern = /^[a-z0-9][a-z0-9_-]{0,63}$/
  const isName = (value: unknown): value is string =>
    typeof value === 'string' && value.trim() === value && /^[\p{L}\p{N}][\p{L}\p{N} _.-]{0,63}$/u.test(value)
  const vector = (value: unknown, min: number, max: number): value is Vec3 =>
    Array.isArray(value) && value.length === 3 && value.every(n => typeof n === 'number' && Number.isFinite(n) && n >= min && n <= max)

  const root = record(input, ['schemaVersion', 'scene'], 'Documento')
  if (root.schemaVersion !== '1.0') fail('Versão de cena incompatível. A versão suportada é 1.0.')
  const scene = record(root.scene, ['name', 'objects'], 'Cena')
  if (!isName(scene.name)) fail('Nome de cena inválido.')
  const objects = scene.objects
  if (!Array.isArray(objects) || objects.length > 600) return fail('A cena aceita até 600 objetos.')
  const byId = new Map<string, SceneObject>()
  const siblings = new Set<string>()

  for (const [index, raw] of objects.entries()) {
    const label = 'Objeto ' + (index + 1)
    const base = ['id', 'parentId', 'type', 'name']
    const object = record(raw, raw?.type === 'Folder' ? base : [...base, 'position', 'rotation', 'size', 'color', 'material', 'anchored', 'canCollide', 'transparency', 'asset'], label)
    if (typeof object.id !== 'string' || !idPattern.test(object.id) || byId.has(object.id)) return fail(label + ' tem ID inválido ou repetido.')
    if (object.parentId !== null && (typeof object.parentId !== 'string' || !idPattern.test(object.parentId))) fail(label + ' tem pai inválido.')
    if (!isName(object.name)) return fail(label + ' tem nome inválido.')
    const siblingKey = JSON.stringify([object.parentId, object.name.toLowerCase()])
    if (siblings.has(siblingKey)) fail('Nome duplicado no mesmo grupo: ' + object.name)
    siblings.add(siblingKey)
    if (object.type !== 'Folder') {
      if (object.type !== 'Part' && object.type !== 'SpawnLocation') fail(label + ' tem classe não suportada.')
      if (!vector(object.position, -10000, 10000) || !vector(object.rotation, -360, 360) || !vector(object.size, 0.05, 2048)) fail(label + ' tem transformação inválida.')
      if (typeof object.color !== 'string' || !/^#[\da-f]{6}$/i.test(object.color)) fail(label + ' tem cor inválida.')
      if (!materials.includes(object.material as Material)) fail(label + ' tem material inválido.')
      if (typeof object.anchored !== 'boolean' || typeof object.canCollide !== 'boolean') fail(label + ' tem propriedades físicas inválidas.')
      if (typeof object.transparency !== 'number' || !Number.isFinite(object.transparency) || object.transparency < 0 || object.transparency > 1) fail(label + ' tem transparência inválida.')
      if (object.asset !== undefined && (object.type !== 'Part' || !sceneMeshAssets.includes(object.asset as SceneMeshAsset) ||
        object.canCollide !== false || object.anchored !== true)) fail(label + ' tem um modelo decorativo incompatível.')
    }
    byId.set(object.id, object as SceneObject)
  }

  for (const object of byId.values()) {
    const ancestors = new Set([object.id])
    let cursor = object
    while (cursor.parentId !== null) {
      const parent = byId.get(cursor.parentId)
      if (parent?.type !== 'Folder') return fail('Pai ausente ou incompatível de ' + object.name + '.')
      if (ancestors.has(parent.id) || ancestors.size >= 12) fail('Hierarquia cíclica ou profunda demais.')
      ancestors.add(parent.id)
      cursor = parent
    }
  }
  return input as Scene
}

export function part(id: string, name: string, position: Vec3, size: Vec3, color: string, options: Partial<Part> = {}): Part {
  return { id, name, position, size, color, parentId: null, type: 'Part', rotation: [0, 0, 0], material: 'SmoothPlastic', anchored: true, canCollide: true, transparency: 0, ...options }
}
