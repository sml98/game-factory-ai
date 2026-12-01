import { part, validateScene } from '../../packages/scene-schema/scene.ts'
import type { Part, Scene, SceneObject, Vec3 } from '../../packages/scene-schema/scene.ts'

const waypoints: Vec3[] = [
  [0, 98, -100], [-134, 114, -269], [-284, 142, -443], [-232, 177, -652],
  [5, 172, -755], [242, 131, -625], [344, 95, -423], [295, 69, -191],
  [155, 84, 39], [10, 97, 64],
]

export const v3Stations = ['Stable', 'Workshop', 'Practice', 'Race', 'Ranking', 'Credits'] as const
const pad: Vec3 = [0, 83, 125]
const stone = '#545970'
const cliff = '#353a4e'
const gilt = '#ba945c'
const jade = '#507d67'
const water = '#88b8ca'

function yawBetween(a: Vec3, b: Vec3) {
  return Math.atan2(a[0] - b[0], a[2] - b[2]) * 180 / Math.PI
}

export function makeVendavalV3Scene(name: string): Scene {
  const objects: SceneObject[] = []
  function group(id: string, label: string, parentId: string | null = null) {
    objects.push({ id, parentId, name: label, type: 'Folder' })
  }
  function add(parentId: string, id: string, label: string, position: Vec3, size: Vec3, color: string, options: Partial<Part> = {}) {
    objects.push(part(id, label, position, size, color, { parentId, material: 'Slate', ...options }))
  }
  function shaped(parent: string, id: string, position: Vec3, size: Vec3, asset: NonNullable<Part['asset']>, rotation = 0, color = stone) {
    add(parent, id, id, position, size, color, { asset, canCollide: false, rotation: [0, rotation, 0] })
  }
  function island(parent: string, id: string, [x, y, z]: Vec3, width: number, depth: number, height: number) {
    const hub = parent === 'sanctuary'
    add(parent, id + '-shelf', id + ' terreno físico', [x, y - 4.3, z],
      [width * (hub ? 1 : 0.78), 8, depth * (hub ? 1 : 0.74)], '#5f7664', { material: 'Grass', transparency: 1 })
    shaped(parent, id + '-face', [x, y - height * 0.499, z], [width * (hub ? 1.43 : 1.17), height, depth * (hub ? 1.44 : 1.16)],
      'conclave-island', (x % 23) - 12, '#eeeeed')
    shaped(parent, id + '-talus', [x + width * 0.19, y - height * 0.56, z - depth * 0.14],
      [width * 0.39, height * 0.65, depth * 0.40], 'cave', 31, '#8e9299')
  }
  function falls(parent: string, id: string, x: number, y: number, z: number, height: number, width: number) {
    for (const [i, factor] of [1, 0.94, 0.82, 0.69].entries()) {
      add(parent, id + i, id + ' véu ' + i, [x + (i - 1.5) * width * 0.25, y - height * factor / 2, z + i * 0.75], [width * 0.29, height * factor, 1.1], water,
        { material: 'Glass', transparency: 0.36 + 0.07 * i, canCollide: false, rotation: [-3, 0, 2 - i] })
    }
  }
  function pine(parent: string, id: string, x: number, y: number, z: number, height: number) {
    add(parent, id + '-trunk', id + ' tronco', [x, y + height * 0.38, z], [1.5, height * 0.76, 1.7], '#54424b', { material: 'Wood', canCollide: false })
    for (let i = 0; i < 3; i++) {
      const radius = height * (0.54 - i * 0.116)
      shaped(parent, id + '-leaf' + i, [x, y + height * (0.56 + i * 0.22), z], [radius, height * 0.45, radius], 'rocks', 40 * i, i % 2 === 0 ? jade : '#344e59')
    }
  }
  function ruin(parent: string, id: string, [x, y, z]: Vec3, width: number, angle: number, roof = false) {
    shaped(parent, id + '-arch', [x, y + width * 0.42, z], [width, width * 0.84, width * 0.32], 'arch', angle, stone)
    const across = Math.cos(angle * Math.PI / 180)
    const depth = -Math.sin(angle * Math.PI / 180)
    for (const side of [-1, 1]) {
      const pos: Vec3 = [x + side * width * 0.57 * across, y, z + side * width * 0.57 * depth]
      shaped(parent, id + '-pier' + (side + 1), [pos[0], y + width * 0.38, pos[2]], [width * 0.23, width * 0.76, width * 0.26], 'tower', angle, stone)
      if (roof) shaped(parent, id + '-cap' + (side + 1), [pos[0], y + width * 0.81, pos[2]], [width * 0.32, width * 0.25, width * 0.32], 'roof', angle, '#596078')
    }
  }

  group('sanctuary', 'Santuário das Correntes')
  island('sanctuary', 'ninho', [0, 81, 147], 235, 169, 112)
  add('sanctuary', 'square', 'Praça dos três ventos', [0, 81.5, 147], [88, 1, 58], '#7a776e')
  for (let row = 0; row < 6; row++) for (let column = 0; column < 9; column++) {
    const color = ['#8d8980', '#969286', '#7f807f'][((row * 31 + column * 13) % 12 < 8 ? 0 : 1 + (row + column) % 2)]!
    add('sanctuary', 'paver-' + row + '-' + column, 'Laje ' + row + ' ' + column,
      [-39.1 + column * 9.76, 82.09, 122.6 + row * 9.76], [9.53, 0.18, 9.54], color, { canCollide: false })
  }
  add('sanctuary', 'landing', 'V3Return', [0, 82, 145], [6, 0.25, 5], gilt, { canCollide: false, transparency: 1 })
  add('sanctuary', 'runway-v3', 'Terraço de pouso', [-65, 81.9, 74], [85, 0.7, 19], '#9a8e80')
  add('sanctuary', 'touchdown-v3', 'V3Touchdown', [-62, 87, 74], [4, 1, 4], gilt, { canCollide: false, transparency: 1 })
  add('sanctuary', 'spawn-v3', 'V3Spawn', [0, 82.6, 169], [8, 1, 8], stone, { type: 'SpawnLocation', transparency: 1 })
  add('sanctuary', 'pedestal', 'Fonte das correntes', [0, 83.4, 146], [9, 3, 9], '#6c6e81')
  shaped('sanctuary', 'statue', [0, 88, 146], [7, 8, 7], 'rocks', 38, '#77758c')
  falls('sanctuary', 'salto-santuario', 61, 82, 230, 83, 13)
  for (let i = 0; i < 8; i++) {
    const x = (i % 2 === 0 ? 1 : -1) * (19 + i % 3 * 15)
    const z = 113 + i * 12
    add('sanctuary', 'brazier-base-' + i, 'Pedestal do braseiro ' + i, [x, 83.5, z], [2.1, 3, 2.1], '#51495b', { canCollide: false })
    add('sanctuary', 'brazier-' + i, 'V3Brazier' + i, [x, 85.25, z], [1.6, 0.6, 1.6], '#b37c56', { material: 'Neon', canCollide: false })
  }
  for (let i = 0; i < 13; i++) {
    const x = -102 + i * 16.8
    add('sanctuary', 'rampart-' + i, 'Muralha ' + i, [x, 87, 221], [17, 12 + (i % 2) * 2, 3], stone)
    add('sanctuary', 'inlay-' + i, 'Bronze ' + i, [x, 91.8, 219.25], [16, 0.18, 0.24], gilt, { canCollide: false })
  }
  const quarters: {id: string, label: string, station: typeof v3Stations[number], p: Vec3, accent: string}[] = [
    { id: 'stable', label: 'Estábulos do santuário', station: 'Stable', p: [-48, 82, 123], accent: '#b98773' },
    { id: 'shop', label: 'Oficina do seleiro', station: 'Workshop', p: [48, 82, 123], accent: '#d4aa70' },
    { id: 'practice', label: 'Pátio de voo', station: 'Practice', p: [-59, 82, 178], accent: '#76b8bf' },
    { id: 'portals', label: 'Portal da regata', station: 'Race', p: [0, 82, 83], accent: '#daa55c' },
    { id: 'ranking', label: 'Galeria dos campeões', station: 'Ranking', p: [59, 82, 178], accent: '#baa8e6' },
    { id: 'credits', label: 'Pátio dos cronistas', station: 'Credits', p: [0, 82, 206], accent: '#89aa86' },
  ]
  for (const q of quarters) {
    const [x, y, z] = q.p
    group(q.id, q.label, 'sanctuary')
    add(q.id, q.id + '-foundation', 'Pátio de pedra', [x, y - 0.35, z], [29, 1.1, 17], stone)
    if (q.station === 'Race' || q.station === 'Stable') {
      shaped(q.id, q.id + '-portico', [x, y + 14, z - 9], [30, 29, 10], 'conclave-arch', 0, '#ae9f92')
    } else {
      ruin(q.id, q.id + '-portico', [x, y, z - 7.5], 19, 0, true)
    }
    add(q.id, q.id + '-marker', 'V3' + q.station, [x, y + 2.2, z - 1], [2, 4.4, 2], q.accent, { transparency: 1, canCollide: false })
    for (const sign of [-1, 1]) {
      add(q.id, q.id + '-banner' + (sign + 1), 'Estandarte ' + (sign + 1), [x + sign * 10, y + 7.3, z - 5.9], [3.5, 6.6, 0.22], q.accent, { material: 'Wood', canCollide: false })
      add(q.id, q.id + '-bench' + (sign + 1), 'Banco ' + (sign + 1), [x + sign * 12, y + 1, z + 4.7], [4, 2, 2.4], '#845c4e', { material: 'Wood' })
    }
  }
  for (let i = 0; i < 11; i++) {
    const side = i % 2 === 0 ? 1 : -1
    pine('sanctuary', 'pinheiro' + i, side * (72 + i % 4 * 9), 81, 86 + i * 12, 9 + i % 5 * 1.8)
  }
  for (const [i, key] of ['Fire', 'Ice', 'Storm'].entries()) {
    const x = -79 + i * 17
    add('stable', 'perch' + i, 'V3Show' + key, [x, 88, 102], [12, 0.6, 10], '#66747c', { canCollide: false, transparency: 1 })
    add('stable', 'display' + i, 'Nicho ' + i, [x, 83.5, 102], [13, 3, 11], stone)
  }

  group('route', 'Circuito do Conclave')
  group('checkpoints', 'Planos e rotas', 'route')
  group('obstacles', 'Obstáculos de pedra', 'route')
  add('checkpoints', 'start', 'V3Start', pad, [8, 1, 8], gilt, { canCollide: false, transparency: 1 })
  for (const [i, p] of waypoints.entries()) {
    const previous = i === 0 ? waypoints.at(-1)! : waypoints[i - 1]!
    const next = waypoints[(i + 1) % waypoints.length]!
    const rotation = yawBetween(previous, next)
    const marker = String(i + 1).padStart(2, '0')
    add('checkpoints', 'checkpoint' + marker, 'V3Gate' + marker, p, [i === 5 ? 49 : 76, i === 5 ? 41 : 58, 1], gilt, {
      canCollide: false, transparency: 1, rotation: [0, rotation, 0],
    })
    if (i === 3 || i === 6) {
      const side = rotation * Math.PI / 180
      add('checkpoints', 'shortcut' + marker, 'V3Short' + marker, [p[0] + 51 * Math.cos(side), p[1] - 17, p[2] - 51 * Math.sin(side)], [25, 27, 1], '#75dedc',
        { canCollide: false, transparency: 1, rotation: [0, rotation, 0] })
    }
    if (i === 1 || i === 7) {
      add('checkpoints', 'boost' + marker, 'V3Pad' + marker, [p[0], p[1] - 9, p[2]], [35, 27, 6], '#e1a76a', {
        canCollide: false, transparency: 1, rotation: [0, rotation, 0],
      })
    }
    const rad = rotation * Math.PI / 180
    const distance = i === 5 ? 44 : 62 + i % 3 * 14
    for (const sign of [-1, 1]) {
      const x = p[0] + sign * distance * Math.cos(rad)
      const z = p[2] - sign * distance * Math.sin(rad)
      const id = 'island' + marker + (sign + 1)
      const shelfY = p[1] - 30 - i % 3 * 7
      island('obstacles', id, [x, shelfY, z], 52 + i % 4 * 6, 58 + (i % 3) * 12, 57 + (i % 4) * 10)
      if ((i + sign) % 2 !== 0) {
        ruin('obstacles', id + '-ruin', [x, shelfY, z], 19 + i, rotation - sign * 13)
        add('obstacles', id + '-wall', id + ' colisão', [x, shelfY + 18, z], [20, 36, 18], stone, { transparency: 1 })
      } else {
        shaped('obstacles', id + '-peak', [x, shelfY + 16, z], [37, 49, 32], 'rocks', rotation + i * 18, cliff)
        add('obstacles', id + '-wall', id + ' colisão', [x, shelfY + 6, z], [24, 27, 22], stone, { transparency: 1 })
      }
      if ((i + sign) % 3 === 0) falls('obstacles', id + 'fall', x + 21, shelfY, z + 17, 52 + i * 2, 11)
      if (i % 2 === 0) pine('obstacles', id + 'pine', x - 10, shelfY, z + 9, 13)
    }
    if (i === 5) {
      for (const n of [-1, 0, 1]) {
        const z = p[2] + n * 23
        shaped('obstacles', 'tunnel-' + (n + 1), [p[0] + n * 12, p[1] - 1, z], [95, 79, 23], 'conclave-tunnel', rotation, '#a0a3ae')
        add('obstacles', 'lintel-' + (n + 1), 'Abóbada ' + (n + 1), [p[0] + n * 12, p[1] + 38, z], [65, 8, 14], stone, { rotation: [0, rotation, 0] })
      }
    }
  }
  return validateScene({ schemaVersion: '1.0', scene: { name, objects } })
}

export function validateVendavalV3Course(scene: Scene) {
  const objects = scene.scene.objects
  function requirePart(name: string, kind: Part['type'] = 'Part') {
    const matches = objects.filter((object): object is Part => object.name === name && object.type === kind)
    if (matches.length !== 1 || !matches[0]!.anchored) throw new Error('O circuito V3 exige exatamente um marcador ancorado ' + name + '.')
    return matches[0]!
  }
  requirePart('V3Spawn', 'SpawnLocation')
  requirePart('V3Return')
  requirePart('V3Touchdown')
  requirePart('V3Start')
  for (const station of v3Stations) requirePart('V3' + station)
  for (let i = 1; i <= waypoints.length; i++) {
    const gate = requirePart('V3Gate' + String(i).padStart(2, '0'))
    if (gate.canCollide || gate.size[0] < 28 || gate.size[1] < 25 || gate.rotation[0] !== 0 || gate.rotation[2] !== 0)
      throw new Error('Posição ou dimensões incompatíveis com o circuito V3: ' + gate.name)
  }
}
