import { part, validateScene } from '../../packages/scene-schema/scene.ts'
import type { Part, Scene, SceneObject, Vec3 } from '../../packages/scene-schema/scene.ts'

const gates = [
  [0, 35, -190], [12, 40, -403], [-12, 43, -621], [3, 42, -845],
  [14, 39, -1050], [-9, 43, -1285], [0, 38, -1500], [0, 37, -1700],
] as const
export const vendavalGates = gates.map((_, i) => 'Gate' + String(i + 1).padStart(2, '0'))
const variants = ['Main', 'High', 'Dive'] as const
export const vendavalMarkers = ['VendavalLobby', 'VendavalStart', ...vendavalGates.flatMap(gate => variants.map(route => gate + route))]

export function makeVendavalScene(name: string): Scene {
  const objects: SceneObject[] = []
  const group = (id: string, label: string) => objects.push({ id, type: 'Folder', parentId: null, name: label })
  const add = (parentId: string, id: string, label: string, position: Vec3, size: Vec3, color: string, settings: Partial<Part> = {}) =>
    objects.push(part(id, label, position, size, color, { parentId, ...settings }))

  group('hideout', 'Estábulo do Vendaval')
  add('hideout', 'lobby-ground', 'Ilha do estábulo', [0, 10, 99], [90, 12, 65], '#504568', { material: 'Slate' })
  add('hideout', 'lobby-deck', 'Pátio', [0, 16, 99], [82, 1, 58], '#354263', { material: 'Concrete' })
  add('hideout', 'lobby-ring', 'Círculo de partida', [0, 16.6, 90], [37, 0.18, 29], '#6b5198', { material: 'Neon', canCollide: false })
  add('hideout', 'lobby', 'VendavalLobby', [0, 17, 100], [7, 0.6, 7], '#65d7e8', { type: 'SpawnLocation', material: 'Neon' })
  add('hideout', 'start', 'VendavalStart', [0, 35, -5], [52, 1, 1], '#a3ebff', { transparency: 0.2, material: 'Neon', canCollide: false })
  for (const x of [-36, 36]) {
    add('hideout', 'column-' + (x + 36), 'Torre ' + (x + 36), [x, 23, 78], [4, 15, 4], '#7b6d9e', { material: 'Slate' })
    add('hideout', 'beacon-' + (x + 36), 'Farol ' + (x + 36), [x, 32, 78], [6, 4, 6], '#f2c080', { material: 'Neon' })
  }
  for (const [i, location] of [[-29, 102], [29, 102], [-31, 122], [31, 122]].entries()) {
    const [x, z] = location
    add('hideout', 'pillar-' + i, 'Pilar ' + (i + 1), [x, 23, z], [3, 14, 3], '#965f92', { material: 'Slate' })
    add('hideout', 'light-' + i, 'Luz ' + (i + 1), [x, 31, z], [4, 2, 4], '#cda0f3', { material: 'Neon' })
  }
  add('hideout', 'roof', 'Cobertura do estábulo', [0, 32, 112], [68, 1, 26], '#3c3d68', { material: 'Slate' })

  const colors = { Main: '#81ecde', High: '#b3a1ff', Dive: '#ffbf82' }
  for (const [i, [x, y, z]] of gates.entries()) {
    const id = vendavalGates[i].toLowerCase()
    group(id, 'Portal ' + (i + 1))
    const alternate = i % 2 === 0 ? -1 : 1
    const routes: { label: typeof variants[number]; x: number; y: number; w: number; h: number }[] = [
      { label: 'Main', x, y, w: 43, h: 30 },
      { label: 'High', x: x + 34 * alternate, y: y + 32, w: 33, h: 21 },
      { label: 'Dive', x: x - 43 * alternate, y: y - 17, w: 24, h: 15 },
    ]
    for (const { label, x, y, w, h } of routes) {
      const base = id + '-' + label.toLowerCase()
      const title = vendavalGates[i] + label
      add(id, base, title, [x, y, z], [w, h, 1], colors[label], { transparency: 1, canCollide: false })
      const edges: [string, Vec3, Vec3][] = [
        ['Left', [x - w / 2, y, z], [1.15, h, 1.2]],
        ['Right', [x + w / 2, y, z], [1.15, h, 1.2]],
        ['Top', [x, y + h / 2, z], [w + 1.1, 1.15, 1.2]],
        ['Bottom', [x, y - h / 2, z], [w + 1.1, 1.15, 1.2]],
      ]
      for (const [edge, position, size] of edges) {
        add(id, base + '-' + edge.toLowerCase(), title + edge, position, size, colors[label], { material: 'Neon', canCollide: false })
      }
    }
    const islandX = 89 * alternate
    const islandY = 8 + (i % 3) * 7
    add(id, id + '-island', 'Ilha ' + (i + 1), [islandX, islandY, z + 31], [49, 10, 51], '#455074', { material: 'Slate' })
    add(id, id + '-stone', 'Rochedo ' + (i + 1), [islandX, islandY - 10, z + 31], [31, 15, 31], '#393956', { material: 'Slate', rotation: [0, i * 16, 11] })
    add(id, id + '-green', 'Crista ' + (i + 1), [islandX, islandY + 5, z + 31], [40, 1.5, 43], '#518781', { material: 'Grass' })
    add(id, id + '-crystal', 'Cristal ' + (i + 1), [islandX, islandY + 14, z + 31], [7, 18, 6], i % 2 ? '#bdadff' : '#72eccf', { material: 'Neon', rotation: [0, i * 15, 13] })
  }
  group('finish', 'Mirante da chegada')
  add('finish', 'finish-platform', 'Ilha da chegada', [0, 18, -1740], [104, 14, 67], '#424866', { material: 'Slate' })
  add('finish', 'finish-deck', 'Plataforma da chegada', [0, 25.2, -1740], [98, 1, 60], '#5f6791', { material: 'Concrete' })
  return validateScene({ schemaVersion: '1.0', scene: { name, objects } })
}

export function validateVendavalCourse(scene: Scene) {
  const markers = vendavalMarkers.map(name => {
    const matches = scene.scene.objects.filter((object): object is Part => object.type !== 'Folder' && object.name === name)
    if (matches.length !== 1) throw new Error('A pista do Vendaval exige uma peça com o nome ' + name + '.')
    return matches[0]
  })
  if (markers[0].type !== 'SpawnLocation') throw new Error('VendavalLobby deve ser um SpawnLocation.')
  let previousZ = markers[1].position[2]
  for (let i = 2; i < markers.length; i += 3) {
    const paths = markers.slice(i, i + 3)
    const z = paths[0].position[2]
    if (z >= previousZ - 60 || paths.some(path => path.type !== 'Part' || !path.anchored || path.canCollide || path.position[2] !== z ||
      path.rotation.some(value => value !== 0) || Math.abs(path.position[0]) + path.size[0] / 2 > 125 ||
      path.position[1] - path.size[1] / 2 < 7 || path.position[1] + path.size[1] / 2 > 145)) {
      throw new Error('As três rotas de ' + paths[0].name.slice(0, 6) + ' precisam dividir o mesmo Z, dentro dos limites de voo e pelo menos 60 studs após o portal anterior.')
    }
    previousZ = z
  }
}
