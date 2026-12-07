import { part, validateScene } from '../../packages/scene-schema/scene.ts'
import type { Part, Scene, SceneObject, Vec3 } from '../../packages/scene-schema/scene.ts'

const waypoints: Vec3[] = [
  [0, 98, -100], [-134, 114, -269], [-284, 142, -443], [-232, 177, -652],
  [5, 172, -755], [242, 131, -625], [344, 95, -423], [295, 69, -191],
  [155, 84, 39], [10, 97, 64],
]

export const v3Stations = ['Stable', 'Workshop', 'Practice', 'Race', 'Ranking', 'Credits', 'Powers', 'Hearth', 'Nursery', 'Wings'] as const
const pad: Vec3 = [0, 114, 28]
const stone = '#474c60'
const cliff = '#2e3346'
const gilt = '#c89e5c'
const jade = '#426b5c'
const water = '#74afc9'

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
    const thickness = hub || parent === 'launch' ? 8 : height * 0.51
    add(parent, id + '-shelf', id + ' terreno físico', [x, y - thickness * 0.5 - 0.3, z],
      [width * (hub ? 1 : 0.72), thickness, depth * (hub ? 1 : 0.68)], '#4d6456', { material: 'Grass', transparency: 1 })
    shaped(parent, id + '-face', [x, y - height * 0.499, z], [width * (hub ? 1.43 : 1.17), height, depth * (hub ? 1.44 : 1.16)],
      'conclave-island', (x % 23) - 12, '#cfd6e4')
  }
  function falls(parent: string, id: string, x: number, y: number, z: number, height: number, width: number) {
    for (const [i, factor] of [1, 0.94, 0.82, 0.69].entries()) {
      add(parent, id + i, id + ' véu ' + i, [x + (i - 1.5) * width * 0.25, y - height * factor / 2, z + i * 0.75], [width * 0.29, height * factor, 1.1], water,
        { material: 'Glass', transparency: 0.34 + 0.07 * i, canCollide: false, rotation: [-3, 0, 2 - i] })
    }
    add(parent, id + '-mist', 'V3Mist ' + id, [x, y - height * 0.68, z + 2], [width, 2, 2], water,
      { transparency: 1, canCollide: false })
  }
  function pine(parent: string, id: string, x: number, y: number, z: number, height: number) {
    add(parent, id + '-trunk', id + ' tronco', [x, y + height * 0.38, z], [1.5, height * 0.76, 1.7], '#463842', { material: 'Wood', canCollide: false })
    for (let i = 0; i < 3; i++) {
      const radius = height * (0.54 - i * 0.116)
      shaped(parent, id + '-leaf' + i, [x, y + height * (0.56 + i * 0.22), z], [radius, height * 0.45, radius], 'rocks', 40 * i, i % 2 === 0 ? jade : '#2d4550')
    }
  }
  function ruin(parent: string, id: string, [x, y, z]: Vec3, width: number, angle: number, roof = false) {
    shaped(parent, id + '-arch', [x, y + width * 0.42, z], [width, width * 0.84, width * 0.32], 'arch', angle, stone)
    const across = Math.cos(angle * Math.PI / 180)
    const depth = -Math.sin(angle * Math.PI / 180)
    for (const side of [-1, 1]) {
      const pos: Vec3 = [x + side * width * 0.57 * across, y, z + side * width * 0.57 * depth]
      shaped(parent, id + '-pier' + (side + 1), [pos[0], y + width * 0.38, pos[2]], [width * 0.23, width * 0.76, width * 0.26], 'tower', angle, stone)
      if (roof) shaped(parent, id + '-cap' + (side + 1), [pos[0], y + width * 0.81, pos[2]], [width * 0.32, width * 0.25, width * 0.32], 'roof', angle, '#4b536b')
    }
  }

  function medievalBridge(parent: string, id: string, label: string, from: Vec3, to: Vec3, width: number) {
    const dx = to[0] - from[0]
    const dy = to[1] - from[1]
    const dz = to[2] - from[2]
    const horiz = Math.hypot(dx, dz)
    const length = Math.hypot(horiz, dy)
    const yaw = Math.atan2(-dx, -dz) * 180 / Math.PI
    const pitch = Math.atan2(dy, horiz) * 180 / Math.PI
    const yr = yaw * Math.PI / 180
    const xr = pitch * Math.PI / 180
    const rightX = Math.cos(yr)
    const rightZ = -Math.sin(yr)
    const upX = 0
    const upY = Math.cos(xr)
    const upZ = Math.sin(xr)
    const upRx = Math.sin(yr) * Math.sin(xr)
    const upRz = Math.cos(yr) * Math.sin(xr)
    const mid: Vec3 = [(from[0] + to[0]) * 0.5, (from[1] + to[1]) * 0.5, (from[2] + to[2]) * 0.5]
    add(parent, id + '-deck', label + ' Passarela', [mid[0] - upRx * 0.6, mid[1] - upY * 0.6, mid[2] - upRz * 0.6],
      [width, 1.2, length], '#563c2e', { material: 'Wood', rotation: [pitch, yaw, 0] })
    add(parent, id + '-marker', 'V3Bridge_' + id, [mid[0], mid[1], mid[2]], [width, 1.2, length], gilt,
      { transparency: 1, canCollide: false, rotation: [pitch, yaw, 0] })
    for (const side of [-1, 1]) {
      const rx = side * (width * 0.5 - 0.35) * rightX
      const rz = side * (width * 0.5 - 0.35) * rightZ
      add(parent, id + '-rail-' + (side + 1), label + ' Parapeito ' + (side + 1),
        [mid[0] + rx + upRx * 1.4, mid[1] + upY * 1.4, mid[2] + rz + upRz * 1.4],
        [0.65, 2.8, length], '#473125', { material: 'Wood', rotation: [pitch, yaw, 0] })
    }
    for (const [endIdx, pt] of [from, to].entries()) {
      for (const side of [-1, 1]) {
        const px = pt[0] + side * (width * 0.5 + 0.5) * rightX
        const pz = pt[2] + side * (width * 0.5 + 0.5) * rightZ
        add(parent, id + '-bollard-' + endIdx + '-' + (side + 1), label + ' Pilar ' + endIdx + ' ' + (side + 1),
          [px, pt[1] + 0.5, pz], [1.8, 7.0, 1.8], stone, { material: 'Slate' })
      }
    }
    void upX; void upZ
  }

  // Grand Symmetrical Citadel centered at [0, 81, 188] with flat grounded terrace top at Y = 82.0
  group('sanctuary', 'Cidadela das Correntes')
  island('sanctuary', 'ninho', [0, 79.0, 188], 266, 214, 118)
  add('sanctuary', 'terrace-base', 'Cidadela Terrace', [0, 78.5, 188], [204, 7.0, 166], '#3e4356')
  add('sanctuary', 'square', 'Praça das Correntes', [0, 81.9, 188], [76, 0.4, 76], '#4b4e5e')
  add('sanctuary', 'ave-ns', 'Alameda Norte-Sul', [0, 81.95, 188], [18, 0.4, 162], '#66626a')
  add('sanctuary', 'ave-ew', 'Alameda Leste-Oeste', [0, 81.95, 188], [194, 0.4, 18], '#66626a')
  for (const [i, [bx, bz, sx, sz]] of [
    [0, 150, 78, 2.2], [0, 226, 78, 2.2], [-38, 188, 2.2, 78], [38, 188, 2.2, 78],
  ].entries()) {
    add('sanctuary', 'plaza-trim-' + i, 'Moldura ' + i, [bx!, 82.05, bz!], [sx!, 0.3, sz!], '#7b6c5c', { canCollide: false })
  }

  add('sanctuary', 'landing', 'V3Return', [0, 82.2, 214], [6, 0.25, 5], gilt, { canCollide: false, transparency: 1 })
  add('sanctuary', 'runway-v3', 'Terraço de pouso', [-72, 81.9, 98], [76, 0.7, 18], '#7c746e')
  add('sanctuary', 'touchdown-v3', 'V3Touchdown', [-68, 87, 98], [4, 1, 4], gilt, { canCollide: false, transparency: 1 })
  add('sanctuary', 'spawn-v3', 'V3Spawn', [0, 82.6, 232], [8, 1, 8], stone, { type: 'SpawnLocation', transparency: 1 })
  add('sanctuary', 'pedestal', 'Fonte das correntes', [0, 82.6, 188], [11, 2.2, 11], '#53586b')

  // Twin illuminated waterfalls framing the South overlook (anchored on terrace rock edge)
  falls('sanctuary', 'salto-santuario', 76, 82, 272, 90, 15)
  falls('sanctuary', 'salto-jardim', -76, 82, 272, 90, 15)

  // Royal Avenue Braziers & Walkway Lanterns (all seated flush on Y = 82.0)
  for (const [i, [x, z]] of [
    [-16, 148], [16, 148], [-16, 168], [16, 168],
    [-16, 208], [16, 208], [-16, 228], [16, 228],
  ].entries()) {
    add('sanctuary', 'brazier-base-' + i, 'Pedestal do braseiro ' + i, [x!, 83.2, z!], [2.2, 3.0, 2.2], '#443e4f')
    add('sanctuary', 'brazier-' + i, 'V3Brazier' + i, [x!, 84.95, z!], [1.7, 0.6, 1.7], '#d48244', { material: 'Neon', canCollide: false })
  }
  for (const [i, [x, z]] of [
    [-46, 174], [-46, 202], [46, 174], [46, 202],
    [-54, 138], [54, 138], [-54, 240], [54, 240],
  ].entries()) {
    add('sanctuary', 'lightpost-' + i, 'Haste ' + i, [x!, 84.3, z!], [0.55, 5.2, 0.55], '#5c4439', { material: 'Wood' })
    add('sanctuary', 'path-light-' + i, 'V3Lantern ' + i, [x!, 87.3, z!], [1.4, 1.6, 1.4], '#ffb868', { material: 'Neon', canCollide: false })
  }

  // 4 Corner Citadel Watchtowers seated on solid stone bases inside terrace + South Ramparts (leaving gap for South bridge)
  for (const [i, [tx, tz]] of [
    [-91, 117], [91, 117], [-91, 259], [91, 259],
  ].entries()) {
    add('sanctuary', 'citadel-plinth-' + i, 'Base Torre ' + i, [tx!, 79.0, tz!], [16, 8.0, 16], stone)
    shaped('sanctuary', 'citadel-tower-' + i, [tx!, 92, tz!], [14, 22, 14], 'tower', i * 90, stone)
    shaped('sanctuary', 'citadel-roof-' + i, [tx!, 105.5, tz!], [17, 10, 17], 'roof', i * 90, '#4f5773')
    add('sanctuary', 'citadel-beacon-' + i, 'V3Brazier Torre ' + i, [tx!, 103.5, tz!], [2.2, 1.0, 2.2], '#ffaa55', { material: 'Neon', canCollide: false })
  }
  for (const [i, rx] of [-64, -28, 28, 64].entries()) {
    add('sanctuary', 'rampart-' + i, 'Muralha ' + i, [rx, 84.5, 270], [22, 7.0, 3], stone)
    add('sanctuary', 'inlay-' + i, 'Bronze ' + i, [rx, 87.6, 268.3], [20, 0.22, 0.24], gilt, { canCollide: false })
  }

  // West Grand Dragon Amphitheater (flush on solid terrace, facing East toward plaza)
  group('stable', 'Baia dos Dragões', 'sanctuary')
  add('stable', 'stable-marker', 'V3Stable', [-46, 82.0, 188], [2, 4.4, 2], '#d4875e', { transparency: 1, canCollide: false, rotation: [0, 90, 0] })
  for (const [i, cfg] of ([
    { key: 'Fire', pos: [-74, 80.8, 150] as Vec3, showY: 87.8, rot: 72, sizeY: 4.0, padColor: '#4f3534', light: '#ff9652' },
    { key: 'Ice', pos: [-80, 80.8, 188] as Vec3, showY: 88.2, rot: 90, sizeY: 4.0, padColor: '#314858', light: '#6be0f0' },
    { key: 'Storm', pos: [-74, 80.8, 226] as Vec3, showY: 86.2, rot: 108, sizeY: 4.0, padColor: '#3e3558', light: '#b896ff' },
  ]).entries()) {
    const [dx, dy, dz] = cfg.pos
    add('stable', 'display' + i, 'Nicho ' + cfg.key, [dx, dy, dz], [26, cfg.sizeY, 26], cfg.padColor)
    add('stable', 'step' + i, 'Degrau ' + cfg.key, [dx + 14.5, 81.9, dz], [3.5, 1.0, 16], '#585d72')
    add('stable', 'perch' + i, 'V3Show' + cfg.key, [dx, cfg.showY, dz], [0.7, 0.6, 0.7], '#66747c', { canCollide: false, transparency: 1, rotation: [0, cfg.rot, 0] })
    for (const [end, zSign] of [-1, 1].entries()) {
      add('stable', 'pen-light-' + i + '-' + end, 'V3Lantern Baia ' + i + ' ' + end,
        [dx - 10, 83.4, dz + zSign * 11], [1.2, 1.3, 1.2], cfg.light, { material: 'Neon', canCollide: false })
    }
  }

  // North Grand Portal da Regata
  group('portals', 'Portal da Regata', 'sanctuary')
  add('portals', 'portals-foundation', 'Pátio da Regata', [0, 81.2, 124], [38, 2.0, 24], stone)
  shaped('portals', 'portals-portico', [0, 96, 114], [32, 31, 10], 'conclave-arch', 0, '#968b85')
  add('portals', 'portals-marker', 'V3Race', [0, 83.2, 126], [2, 4.4, 2], '#daa55c', { transparency: 1, canCollide: false })
  for (const sign of [-1, 1]) {
    add('portals', 'portals-banner' + (sign + 1), 'Estandarte Regata ' + (sign + 1), [sign * 16, 89.5, 122], [3.5, 6.6, 0.24], '#daa55c', { material: 'Wood', canCollide: false })
    add('portals', 'portals-brazier' + (sign + 1), 'V3Brazier Regata ' + (sign + 1), [sign * 16, 82.9, 128], [1.8, 1.4, 1.8], '#ffaa55', { material: 'Neon', canCollide: false })
  }

  // North-West Sky Pier: Pátio de Voo
  group('practice', 'Pátio de Voo', 'sanctuary')
  add('practice', 'practice-deck', 'Deck de Voo', [-42, 81.2, 120], [32, 2.0, 24], '#6c4e3d', { material: 'Wood' })
  add('practice', 'practice-marker', 'V3Practice', [-42, 83.2, 122], [2, 4.4, 2], '#76b8bf', { transparency: 1, canCollide: false })
  for (const sign of [-1, 1]) {
    add('practice', 'practice-banner' + (sign + 1), 'Estandarte Voo ' + (sign + 1), [-42 + sign * 12, 89.5, 112], [3.2, 6.0, 0.24], '#76b8bf', { material: 'Wood', canCollide: false })
    add('practice', 'practice-lantern' + (sign + 1), 'V3Lantern Voo ' + (sign + 1), [-42 + sign * 13, 82.85, 128], [1.1, 1.3, 1.1], '#76b8bf', { material: 'Neon', canCollide: false })
  }

  // East Wing Districts (Oficina, Salão dos Elementos, Galeria dos Campeões)
  const eastDistricts: { id: string; label: string; station: 'Workshop' | 'Powers' | 'Ranking'; p: Vec3; accent: string }[] = [
    { id: 'shop', label: 'Oficina do Seleiro', station: 'Workshop', p: [72, 81.2, 150], accent: '#d4aa70' },
    { id: 'powers', label: 'Salão dos Elementos', station: 'Powers', p: [74, 81.2, 188], accent: '#8db4eb' },
    { id: 'ranking', label: 'Galeria dos Campeões', station: 'Ranking', p: [72, 81.2, 226], accent: '#baa8e6' },
  ]
  for (const q of eastDistricts) {
    const [x, y, z] = q.p
    group(q.id, q.label, 'sanctuary')
    add(q.id, q.id + '-foundation', 'Pátio ' + q.station, [x, y, z], [28, 2.0, 24], stone)
    ruin(q.id, q.id + '-portico', [x + 8, y + 1.0, z], 19, -90, true)
    add(q.id, q.id + '-marker', 'V3' + q.station, [x - 8, y + 2.6, z], [2, 4.4, 2], q.accent, { transparency: 1, canCollide: false, rotation: [0, -90, 0] })
    for (const sign of [-1, 1]) {
      add(q.id, q.id + '-banner' + (sign + 1), 'Estandarte ' + q.station + ' ' + (sign + 1), [x + 3.5, y + 7.8, z + sign * 10], [0.24, 6.2, 3.4], q.accent, { material: 'Wood', canCollide: false })
      add(q.id, q.id + '-lantern' + (sign + 1), 'V3Lantern ' + q.station + ' ' + (sign + 1), [x - 9, y + 1.65, z + sign * 10], [1.1, 1.3, 1.1], q.accent, { material: 'Neon', canCollide: false })
    }
  }

  // South-East Social Deck: Varanda das Lanternas
  group('hearth', 'Varanda das Lanternas', 'sanctuary')
  add('hearth', 'hearth-deck', 'Deck da varanda', [42, 81.2, 254], [38, 2.0, 24], '#644537', { material: 'Wood' })
  add('hearth', 'hearth-marker', 'V3Hearth', [36, 83.2, 246], [2, 4.4, 2], '#e2a672', { transparency: 1, canCollide: false, rotation: [0, 180, 0] })
  add('hearth', 'hearth-firepit', 'Lareira', [42, 82.9, 260], [6.2, 2.3, 4.6], '#524648')
  add('hearth', 'hearth-flame', 'V3Brazier Varanda', [42, 84.3, 260], [3.6, 0.5, 2.8], '#ff9b48', { material: 'Neon', canCollide: false })
  for (const [i, [x, z, turn]] of [[33, 258, -90], [37, 265, 180], [42, 266, 180], [47, 265, 180], [51, 258, 90]].entries()) {
    add('hearth', 'seat-' + i, 'V3Seat ' + i, [x!, 82.6, z!], [4.1, 0.55, 3.1], '#734f3e',
      { material: 'Wood', canCollide: false, transparency: 1, rotation: [0, turn!, 0] })
    const angle = turn! * Math.PI / 180
    add('hearth', 'chair-back-' + i, 'Encosto ' + i, [x! + Math.sin(angle) * 1.4, 83.58, z! + Math.cos(angle) * 1.4],
      [4.1, 2.3, 0.48], '#573c33', { material: 'Wood', canCollide: false, rotation: [0, turn!, 0] })
  }

  // South-West Waterfall Garden: Jardim dos Cronistas
  group('credits', 'Jardim dos Cronistas', 'sanctuary')
  add('credits', 'credits-terrace', 'Terraço dos Cronistas', [-42, 81.2, 254], [36, 2.0, 24], '#4b5856')
  add('credits', 'credits-marker', 'V3Credits', [-36, 83.2, 246], [2, 4.4, 2], '#7bc4a4', { transparency: 1, canCollide: false, rotation: [0, 180, 0] })
  for (const sign of [-1, 1]) {
    add('credits', 'credits-lantern' + (sign + 1), 'V3Lantern Jardim ' + (sign + 1), [-42 + sign * 12, 82.85, 248], [1.1, 1.3, 1.1], '#7bc4a4', { material: 'Neon', canCollide: false })
  }

  // 3 Walkable Medieval Bridges connecting Citadel to New Districts & Launch Islet
  group('bridges', 'Pontes do Conclave', 'sanctuary')
  medievalBridge('bridges', 'bridge-east', 'Ponte do Berçário', [94, 82.0, 188], [157, 82.0, 188], 12)
  medievalBridge('bridges', 'bridge-south', 'Ponte das Asas', [0, 82.0, 268], [0, 82.0, 326], 12)
  medievalBridge('bridges', 'bridge-north', 'Ponte da Decolagem', [0, 82.2, 112], [0, 107.6, 63], 12)

  // East Satellite Island: Berçário de Ovos (Egg Nursery & Baby Dragon Pets)
  group('nursery', 'Berçário de Ovos', 'sanctuary')
  island('nursery', 'nursery-islet', [190, 79.0, 188], 84, 84, 62)
  add('nursery', 'nursery-terrace', 'Terraço do Berçário', [190, 78.5, 188], [70, 7.0, 70], '#474c60')
  add('nursery', 'nursery-transit-dock', 'Cais do Berçário', [224, 81.3, 178], [12, 1.4, 16], '#644537', { material: 'Wood' })
  add('nursery', 'transit-lobby-marker', 'V3TransitLobby', [222, 82.8, 178], [4, 4, 4], gilt, { transparency: 1, canCollide: false })
  shaped('nursery', 'nursery-arch', [159, 93, 188], [22, 22, 8], 'conclave-arch', 90, '#968b85')
  add('nursery', 'nursery-marker', 'V3Nursery', [176, 83.2, 188], [2, 4.4, 2], '#f0a668', { transparency: 1, canCollide: false, rotation: [0, -90, 0] })
  for (const [i, cfg] of ([
    { key: 'Fire', pos: [198, 82.4, 166] as Vec3, color: '#ee6f41' },
    { key: 'Ice', pos: [206, 82.4, 188] as Vec3, color: '#79d2e8' },
    { key: 'Storm', pos: [198, 82.4, 210] as Vec3, color: '#ae9afb' },
  ]).entries()) {
    add('nursery', 'egg-nest-' + i, 'V3EggNest' + cfg.key, cfg.pos, [6, 1.2, 6], cfg.color)
  }

  // South Satellite Island: Vitrine de Asas (Personal Wings & Gliding Overlook)
  group('wings_hall', 'Vitrine de Asas', 'sanctuary')
  island('wings_hall', 'wings-islet', [0, 79.0, 358], 84, 84, 62)
  add('wings_hall', 'wings-terrace', 'Terraço das Asas', [0, 78.5, 358], [70, 7.0, 70], '#474c60')
  shaped('wings_hall', 'wings-arch', [0, 93, 327], [22, 22, 8], 'conclave-arch', 180, '#968b85')
  add('wings_hall', 'wings-marker', 'V3Wings', [0, 83.2, 344], [2, 4.4, 2], '#8ec2e6', { transparency: 1, canCollide: false, rotation: [0, 180, 0] })
  for (const [i, [wx, wz, col]] of ([
    [-18, 362, '#c43e26'], [-6, 370, '#4eb8e0'], [6, 370, '#7656d6'], [18, 362, '#e4b65c'],
  ] as [number, number, string][]).entries()) {
    add('wings_hall', 'wing-stand-' + i, 'V3WingDisplay' + (i + 1), [wx, 82.5, wz], [4.5, 1.2, 4.5], col)
  }
  add('wings_hall', 'wings-glide-ramp', 'Mirante de Voo Livre', [0, 82.9, 386], [16, 1.0, 14], '#684e3d', { material: 'Wood', rotation: [-12, 0, 0] })

  // Perimeter Twilight Pines (strictly inside terrace floor |x|<=92, 114<=z<=256, grounded at y=82.0)
  for (const [i, [px, pz, ph]] of [
    [-92, 134, 11], [-92, 242, 11],
    [92, 134, 11], [92, 242, 11],
    [-66, 256, 10], [-22, 258, 9.5], [22, 258, 9.5],
    [-62, 114, 10], [62, 114, 10],
  ].entries()) {
    pine('sanctuary', 'pinheiro' + i, px!, 82, pz!, ph!)
  }

  // Course Route
  group('route', 'Circuito do Conclave')
  group('checkpoints', 'Planos e rotas', 'route')
  group('obstacles', 'Obstáculos de pedra', 'route')
  group('launch', 'Terraço de decolagem', 'route')
  island('launch', 'launch-islet', [0, 104.8, 34], 88, 44, 50)
  add('launch', 'launch-terrace', 'Terraço de Lançamento', [0, 104.1, 36], [86, 7.0, 44], '#474c60')
  add('launch', 'launch-landing', 'Patamar da Ponte', [0, 106.8, 60], [16, 1.6, 8], '#474c60')
  add('launch', 'launch-deck', 'Pista de lançamento', [0, 107.7, 36], [80, 0.6, 32], '#6d5c55')
  for (const [i, x] of [-28, -18, -8, 2, 12, 22, 32].entries()) {
    add('launch', 'launch-mark-' + i, 'Marca de lançamento ' + i, [x, 108.08, 28], [0.48, 0.1, 18], '#d2b683',
      { material: 'Wood', canCollide: false })
  }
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
    // Skip flanking obstacle islands on final gate (i === 9) approaching the Citadel so nothing overlaps the Sanctuary!
    if (i !== 9) {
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
    }
    if (i === 5) {
      const tunRad = rotation * Math.PI / 180
      const tunRightX = Math.cos(tunRad)
      const tunRightZ = -Math.sin(tunRad)
      for (const n of [-1, 0, 1]) {
        const z = p[2] + n * 23
        const tx = p[0] + n * 12
        shaped('obstacles', 'tunnel-' + (n + 1), [tx, p[1] - 1, z], [95, 79, 23], 'conclave-tunnel', rotation, '#8e93a4')
        add('obstacles', 'lintel-' + (n + 1), 'Abóbada ' + (n + 1), [tx, p[1] + 38, z], [65, 8, 14], stone, { rotation: [0, rotation, 0], transparency: 1 })
        for (const side of [-1, 1]) {
          add('obstacles', 'beacon-g06-' + (n + 1) + '-' + (side + 1), 'V3RouteBeacon_G06_' + (n + 1) + '_' + (side + 1),
            [tx + side * 24.5 * tunRightX, p[1] - 3, z + side * 24.5 * tunRightZ], [1.8, 2.2, 1.8], '#ffaa55',
            { transparency: 1, canCollide: false, rotation: [0, rotation + (side > 0 ? 90 : -90), 0] })
        }
      }
    }
    if (i === 4) {
      // Trecho escuro 1: borda do paredão e ruína de island052 (apoiados no solo/arco sem flutuar)
      for (const [bIdx, bPos] of ([[-10, 136.8, -666], [1, 152.6, -679], [12, 136.8, -666]] as Vec3[]).entries()) {
        add('obstacles', 'beacon-g05-' + bIdx, 'V3RouteBeacon_G05_' + bIdx, bPos, [1.8, 2.2, 1.8], '#ffaa55',
          { transparency: 1, canCollide: false })
      }
    }
    if (i === 7) {
      // Trecho escuro 3: curvas dos paredões de island080 e island082 apoiados no platô (Y=33.6)
      for (const [bIdx, bPos] of ([
        [347, 34.0, -172], [350, 34.0, -150],
        [243, 34.0, -210], [236, 34.0, -196],
      ] as Vec3[]).entries()) {
        add('obstacles', 'beacon-g08-' + bIdx, 'V3RouteBeacon_G08_' + bIdx, bPos, [1.8, 2.2, 1.8], '#8cd8ff',
          { transparency: 1, canCollide: false })
      }
    }
  }
  const vistas = [
    { id: 'verdant', name: 'Jardins Suspensos', center: [-261, 99, -279] as Vec3, color: '#4d6f5c', rock: '#687669', width: 114 },
    { id: 'silver', name: 'Cataratas de Prata', center: [-410, 157, -583] as Vec3, color: '#5b7f94', rock: '#697e8e', width: 119 },
    { id: 'amber', name: 'Vigília Âmbar', center: [6, 143, -930] as Vec3, color: '#9c784c', rock: '#8b635a', width: 135 },
    { id: 'blue', name: 'Desfiladeiro de Safira', center: [417, 98, -604] as Vec3, color: '#55698f', rock: '#5f6482', width: 108 },
    { id: 'moss', name: 'Ruínas da Névoa', center: [449, 70, -98] as Vec3, color: '#566a58', rock: '#6b7a77', width: 118 },
  ]
  for (const [i, vista] of vistas.entries()) {
    const [x, y, z] = vista.center
    group(vista.id, vista.name, 'route')
    if (vista.id === 'moss') {
      // Ilha das Lanternas expandida em 4 zonas conectadas, preservando a torre de vigia e mantendo o cais livre de rochas
      island(vista.id, vista.id + '-islet', [474, y, -96], 158, 99, 146)
      shaped(vista.id, vista.id + '-summit', [418, y + 16, -138], [40, 58, 36], 'rocks', 19 + i * 27, vista.rock)
      shaped(vista.id, vista.id + '-ridge', [496, y + 12, -142], [34, 42, 30], 'rocks', -18 + i * 31, vista.rock)
      shaped(vista.id, vista.id + '-watchtower', [x + 12, y + 15, z - 23], [24, 39, 24], 'tower', i * 32, vista.color)
      shaped(vista.id, vista.id + '-roof', [x + 12, y + 35, z - 23], [29, 17, 28], 'roof', i * 32, vista.color)
      for (const [n, [gx, gy, gz, gs]] of ([
        [414, y + 4, -84, [9, 13, 9]],
        [410, y + 5, -102, [11, 15, 10]],
        [422, y + 4, -68, [12, 16, 11]],
      ] as [number, number, number, Vec3][]).entries()) {
        shaped(vista.id, vista.id + '-grove-' + n, [gx, gy, gz], gs, 'rocks', n * 41, vista.color)
      }
      const walkway = (id: string, label: string, from: Vec3, to: Vec3, width: number) => {
        const dx = to[0] - from[0]
        const dy = to[1] - from[1]
        const dz = to[2] - from[2]
        const horiz = Math.hypot(dx, dz)
        const length = Math.hypot(horiz, dy)
        const yaw = Math.atan2(-dx, -dz) * 180 / Math.PI
        const pitch = Math.atan2(dy, horiz) * 180 / Math.PI
        add(vista.id, id, label, [(from[0] + to[0]) * 0.5, (from[1] + to[1]) * 0.5 - 0.6, (from[2] + to[2]) * 0.5],
          [width, 1.2, length], '#644537', { material: 'Wood', rotation: [pitch, yaw, 0] })
      }
      // 1. Cais das Lanternas (chegada ampla e sem obstruções)
      add(vista.id, 'lantern-dock-deck', 'Cais das Lanternas', [455, 69.8, -60], [24, 1.4, 22], '#644537', { material: 'Wood' })
      add(vista.id, 'transit-island-marker', 'V3TransitIsland', [455, 71.3, -60], [4, 4, 4], gilt, { transparency: 1, canCollide: false })
      add(vista.id, 'lantern-entry-walk', 'Passarela do Cais', [459, 70.1, -76], [14, 1.2, 16], '#644537', { material: 'Wood' })

      // 2. Praça da Lagoa dos Cristais
      add(vista.id, 'lantern-plaza-west', 'Praça das Lanternas', [442, 70.1, -94], [26, 1.2, 34], '#4b5364')
      add(vista.id, 'lantern-plaza-south', 'Passeio Sul da Lagoa', [468, 70.1, -78], [30, 1.2, 14], '#4b5364')
      add(vista.id, 'lantern-plaza-north', 'Passeio Norte da Lagoa', [468, 70.1, -108], [30, 1.2, 14], '#4b5364')
      add(vista.id, 'lantern-lagoon-bed', 'Lagoa dos Cristais', [468, 69.65, -93], [24, 0.7, 18], '#42c8c4', { material: 'Neon' })
      add(vista.id, 'lantern-lagoon-bridge', 'Ponte da Lagoa', [468, 70.9, -93], [28, 0.9, 6.5], '#74503c', { material: 'Wood' })
      add(vista.id, 'lantern-plaza-marker', 'V3LanternPlaza', [468, 72.0, -93], [4, 4, 4], '#7ce4cc', { transparency: 1, canCollide: false })

      // 3. Mirante Panorâmico da Corrida (amplo platô leste)
      walkway('lantern-east-steps', 'Escadaria do Mirante', [482, 70.7, -93], [496, 73.2, -93], 10)
      add(vista.id, 'lantern-overlook-base', 'Base do Mirante das Lanternas', [514, 69.0, -93], [34, 8.2, 36], stone)
      add(vista.id, 'lantern-overlook', 'Mirante das Lanternas', [514, 73.2, -93], [36, 1.4, 38], '#4e5368')
      add(vista.id, 'lantern-overlook-marker', 'V3LanternOverlook', [514, 75.5, -93], [4, 4, 4], '#7ce4cc', { transparency: 1, canCollide: false })

      // 4. Subida e Varanda da Torre de Vigia
      walkway('lantern-tower-walk-1', 'Rampa Inferior da Torre', [454, 70.8, -110], [442, 77.5, -121], 7)
      add(vista.id, 'lantern-tower-landing', 'Patamar da Torre', [442, 77.2, -124], [10, 1.2, 10], '#644537', { material: 'Wood' })
      walkway('lantern-tower-walk-2', 'Rampa Superior da Torre', [444, 77.8, -129], [461, 84.5, -135], 7)
      add(vista.id, 'lantern-tower-balcony', 'Varanda da Torre de Vigia', [461, 84.2, -138], [22, 1.2, 12], '#684838', { material: 'Wood' })

      for (const [pIdx, [px, py, pz, ph]] of ([
        [432, 70.5, -74, 11],
        [432, 70.5, -108, 12],
        [526, 73.9, -110, 11],
        [526, 73.9, -76, 10.5],
      ] as [number, number, number, number][]).entries()) {
        pine(vista.id, 'lantern-pine-' + pIdx, px, py, pz, ph)
      }
      continue
    }
    island(vista.id, vista.id + '-islet', vista.center, vista.width, 83 + i * 4, 93 + i * 7)
    shaped(vista.id, vista.id + '-summit', [x - 18, y + 26, z + 12], [68, 97, 62], 'rocks', 19 + i * 27, vista.rock)
    shaped(vista.id, vista.id + '-ridge', [x + 35, y + 13, z - 10], [47, 57, 44], 'rocks', -18 + i * 31, vista.rock)
    if (i % 2 === 0) {
      shaped(vista.id, vista.id + '-watchtower', [x + 12, y + 15, z - 23], [24, 39, 24], 'tower', i * 32, vista.color)
      shaped(vista.id, vista.id + '-roof', [x + 12, y + 35, z - 23], [29, 17, 28], 'roof', i * 32, vista.color)
    } else falls(vista.id, vista.id + '-cascade', x + 42, y + 3, z + 28, 88 + i * 10, 19)
    for (let n = 0; n < 3; n++) {
      shaped(vista.id, vista.id + '-grove-' + n, [x + 32 - n * 15, y + 7 + n, z + 23 + (n % 2) * 6],
        [8 + n * 3, 17 + n * 3, 9 + n * 2], 'rocks', n * 41, vista.color)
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
