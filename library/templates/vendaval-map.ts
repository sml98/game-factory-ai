import { part, validateScene } from '../../packages/scene-schema/scene.ts'
import type { Part, Scene, SceneMeshAsset, SceneObject, Vec3 } from '../../packages/scene-schema/scene.ts'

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
  const prop = (parent: string, id: string, label: string, asset: SceneMeshAsset, position: Vec3, size: Vec3, color: string, yaw = 0) =>
    add(parent, id, label, position, size, color, { asset, material: 'Slate', canCollide: false, rotation: [0, yaw, 0] })
  const tower = (parent: string, id: string, x: number, base: number, z: number, scale: number, stone: string, tile: string) => {
    prop(parent, id + '-base', 'Torre ' + id, 'tower', [x, base + 0.5 * scale, z], [0.67 * scale, scale, 0.67 * scale], stone)
    prop(parent, id + '-roof', 'Telhado ' + id, 'roof', [x, base + 1.25 * scale, z], [0.82 * scale, 0.50 * scale, 0.82 * scale], tile)
  }
  const rocks = (parent: string, id: string, x: number, y: number, z: number, span: number, color: string, direction: number) => {
    prop(parent, id + '-core', 'Rochedo ' + id, 'rocks', [x, y, z], [span, span * 0.56, span * 0.83], color, direction)
    prop(parent, id + '-tip', 'Raiz de pedra ' + id, 'rocks', [x + span * 0.14, y - span * 0.31, z - span * 0.08], [span * 0.65, span * 0.44, span * 0.6], '#6a7497', direction + 43)
    prop(parent, id + '-spur', 'Esporão ' + id, 'rocks', [x - span * 0.24, y + span * 0.08, z + span * 0.18], [span * 0.59, span * 0.47, span * 0.51], color, direction - 51)
  }
  const crystals = (parent: string, id: string, x: number, y: number, z: number, color: string) => {
    const beams: [number, number, number, number][] = [[-5, 13, -23, 12], [1, 23, 13, -7], [7, 16, 27, -13]]
    for (const [i, [offset, height, tilt, yaw]] of beams.entries()) {
      add(parent, id + '-' + i, 'Cristal ' + id + ' ' + (i + 1), [x + offset, y + height * 0.39, z - i * 3],
        [4.4 - i * 0.7, height, 4.4 - i * 0.45], color, { material: i === 1 ? 'Neon' : 'Glass', rotation: [6, yaw + 45, tilt], canCollide: false })
    }
  }

  group('hideout', 'Fortaleza do Ninho')
  add('hideout', 'lobby-ground', 'Ilha da fortaleza', [0, 10, 99], [90, 12, 65], '#414a6d', { material: 'Slate' })
  add('hideout', 'lobby-deck', 'Pátio de basalto', [0, 16, 99], [86, 1, 60], '#45465f', { material: 'Concrete' })
  add('hideout', 'lobby-ring', 'Piso do picadeiro', [0, 16.6, 90], [37, 0.18, 29], '#526687', { material: 'Slate', canCollide: false })
  add('hideout', 'lobby', 'VendavalLobby', [0, 17, 100], [7, 0.6, 7], '#65d7e8', { type: 'SpawnLocation', material: 'Neon' })
  add('hideout', 'start', 'VendavalStart', [0, 35, -5], [52, 1, 1], '#a3ebff', { transparency: 0.2, material: 'Neon', canCollide: false })
  rocks('hideout', 'ilha-ninho', 0, -2, 109, 109, '#878cae', 8)
  tower('hideout', 'oeste', -41, 12, 77, 44, '#ced6e2', '#879dcc')
  tower('hideout', 'leste', 41, 12, 77, 44, '#ced6e2', '#879dcc')
  tower('hideout', 'vigia', -30, 15, 118, 37, '#dde3ed', '#a0aed7')
  tower('hideout', 'estabulo', 27, 15, 119, 37, '#dde3ed', '#a0aed7')
  prop('hideout', 'entrada-arco', 'Arco do estábulo', 'arch', [0, 34, 113], [48, 38, 15], '#e0cad4', 180)
  prop('hideout', 'largada-arco', 'Arco de saída', 'arch', [0, 41, 46], [67, 62, 18], '#c6d2e5')
  add('hideout', 'largada-ponte', 'Ponte da fortaleza', [0, 14.5, 54], [27, 3, 41], '#5c6080', { material: 'Slate' })
  crystals('hideout', 'brasa-norte', -25, 17, 90, '#ffa567')
  crystals('hideout', 'brasa-sul', 25, 17, 90, '#f1aa7f')
  rocks('hideout', 'vigia-do-vento-oeste', -61, 1, -67, 63, '#949bb9', 20)
  rocks('hideout', 'vigia-do-vento-leste', 61, -4, -82, 58, '#8498b3', 187)
  tower('hideout', 'vento-oeste', -59, 18, -62, 41, '#cfd6e5', '#879dcc')
  tower('hideout', 'vento-leste', 55, 11, -80, 38, '#dfd4dc', '#a19ac3')
  crystals('hideout', 'vigia-cristal', 42, 8, -82, '#8fe6dd')

  const colors = { Main: '#23c3ae', High: '#9464e9', Dive: '#f79a4b' }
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
        const border: Vec3 = size[0] < 2 ? [3.7, size[1] + 2, 2.3] : [size[0] + 2.7, 3.7, 2.3]
        add(id, base + '-' + edge.toLowerCase() + '-stone', title + edge + 'Stone', [position[0], position[1], position[2] - 1.2], border, '#483f60', { material: 'Slate', canCollide: false })
        add(id, base + '-' + edge.toLowerCase(), title + edge, position, size, colors[label], { material: 'Neon', canCollide: false })
      }
    }
    if (i <= 2) {
      const x = (75 + i * 11) * alternate
      const height = 1 + i * 11
      rocks(id, id + '-cristas', x, height, z + 58, 66 + i * 12, '#829db6', 17 + i * 37)
      rocks(id, id + '-satelite', -100 * alternate, -14 + i * 4, z - 40, 52, '#8f96b2', 27)
      rocks(id, id + '-coluna', 110 * alternate, 41 + i * 11, z - 24, 55, '#8d8ba8', 77 + i * 29)
      prop(id, id + '-viaduto', 'Viaduto de vigia ' + (i + 1), 'arch', [-71 * alternate, 30, z + 34], [46, 55, 23], '#b7a4c7', 16 * alternate)
      crystals(id, id + '-cristais', x + 15, height + 19, z + 46, i === 1 ? '#b09df0' : '#6aedde')
      crystals(id, id + '-cristais-altos', 112 * alternate, 58 + i * 11, z - 20, '#9de3f1')
      add(id, id + '-cascata', 'Cascata ' + (i + 1), [x - 5, height - 21, z + 79], [6, 63, 0.6], '#8ad8ef', { material: 'Glass', transparency: 0.32, canCollide: false })
      add(id, id + '-cascata-central', 'Veio da cascata ' + (i + 1), [x - 5, height - 15, z + 79.5], [2.6, 50, 0.22], '#c2eeff', { material: 'Neon', transparency: 0.51, canCollide: false })
    } else if (i <= 4) {
      const low = routes[2]
      rocks(id, id + '-abismo', low.x + 87 * alternate, 8, z - 42, 97, '#7b748c', 54)
      rocks(id, id + '-borda', low.x - 43 * alternate, 28, z + 2, 43, '#9993ac', 21)
      prop(id, id + '-cova', 'Caverna da ilha ' + (i + 1), 'cave', [low.x, low.y + 14, z + 7], [48, 51, 35], '#a8a0bc', alternate < 0 ? 180 : 0)
      prop(id, id + '-entrada', 'Arco do rasante ' + (i + 1), 'arch', [low.x, low.y + 2, z + 31], [39, 32, 13], '#c9b6ca')
      rocks(id, id + '-subsolo', low.x, low.y - 36, z - 4, 62, '#786a91', 47)
      prop(id, id + '-arco-alto', 'Varanda da caverna ' + (i + 1), 'arch', [96 * alternate, 62, z - 43], [50, 48, 23], '#b3a1c8', 27 * alternate)
      crystals(id, id + '-ambar', low.x - 23, low.y + 3, z + 22, '#f6a467')
    } else {
      const x = 84 * alternate
      rocks(id, id + '-templo-ilha', x, 14, z + 46, 83, '#aaa1bb', 13 + i * 19)
      tower(id, id + '-vigia', x, 26, z + 34, 39, '#e3d1c2', '#c4a69b')
      prop(id, id + '-ruinas', 'Ruínas do templo ' + (i + 1), 'arch', [-x, 30, z + 6], [37, 54, 21], '#bdb1c9', 23)
      prop(id, id + '-rochas', 'Escarpa do templo ' + (i + 1), 'rocks', [-x, -6, z + 4], [62, 36, 48], '#91839c', i * 29)
      crystals(id, id + '-portico', x - 15, 29, z + 54, '#f4c280')
      tower(id, id + '-torre-irma', -x, 13, z - 22, 31, '#d5bdb6', '#c49fae')
      add(id, id + '-estandarte-leste', 'Estandarte do templo ' + (i + 1), [x - 9, 43, z + 50], [5, 17, 0.6], '#892f64', { canCollide: false })
    }
  }
  group('finish', 'Templo do Alto')
  add('finish', 'finish-platform', 'Ilha da chegada', [0, 18, -1740], [104, 14, 67], '#424866', { material: 'Slate' })
  add('finish', 'finish-deck', 'Pátio do templo', [0, 25.2, -1740], [98, 1, 60], '#6f718b', { material: 'Concrete' })
  rocks('finish', 'ilha-templo', 0, 3, -1750, 132, '#9286a5', 86)
  tower('finish', 'guardiao-oeste', -51, 17, -1727, 51, '#eee3dd', '#b57875')
  tower('finish', 'guardiao-leste', 51, 17, -1727, 51, '#eee3dd', '#b57875')
  prop('finish', 'arco-final', 'Pórtico da chegada', 'arch', [0, 52, -1750], [77, 64, 27], '#f2d9c5')
  crystals('finish', 'vitoria', 0, 27, -1763, '#ffd39a')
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
