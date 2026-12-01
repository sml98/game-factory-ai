import { readFile, writeFile, mkdir } from 'node:fs/promises'
import { createHash } from 'node:crypto'
import { dirname, join, resolve } from 'node:path'
import { zstdCompressSync, constants } from 'node:zlib'
import { NodeIO } from '@gltf-transform/core'
import type { Accessor, Animation, Node, Texture } from '@gltf-transform/core'
import { ALL_EXTENSIONS } from '@gltf-transform/extensions'
import { Matrix4, Quaternion, Vector3 } from 'three'
import { PNG } from 'pngjs'
import jpeg from 'jpeg-js'
import { MeshoptDecoder, MeshoptSimplifier } from 'meshoptimizer'

const args = process.argv.slice(2)
const root = resolve(args.find(arg => !arg.startsWith('--')) ?? '.factory/audit')
const vendor = join(root, 'sky-files')
const output = resolve('library/templates/vendaval-v3/shared/Art')
const config = {
  fire: {
    source: join(root, 'european/scene.gltf'), center: 'DEF-Spine.003_05', scale: 12, turn: Math.PI,
    clips: { fly: 'Fly', idle: 'Idle Stand', walk: 'Walk' },
  },
  ice: {
    source: join(vendor, 'assets/models/bosses/dino_boss/anim/out/anim.glb'), center: 'Body', scale: 9.3, turn: 0,
    clips: { fly: 'fly', glide: 'glide', roar: 'roar' },
  },
  storm: {
    source: join(vendor, 'assets/models/vehicles_v4/void_dragon/anim/export/anim.glb'), center: 'Spine2', scale: 22, turn: 0,
    clips: { fly: 'fly', glide: 'glide', idle: 'hover', takeoff: 'intro', left: 'bankL', right: 'bankR', boost: 'boost', roar: 'roar' },
  },
} as const
type Species = keyof typeof config
type Source = {file: string, url: string, bytes: number, sha256: string}
const manifest = JSON.parse(await readFile('third-party/vendaval-v3/MODEL-SOURCES.json', 'utf8')) as {files: Source[]}
for (const entry of manifest.files) {
  const target = join(root, entry.file)
  let bytes = await readFile(target).catch(() => undefined)
  if (!bytes && args.includes('--download')) {
    const response = await fetch(entry.url, { signal: AbortSignal.timeout(60_000) })
    if (!response.ok) throw new Error(entry.file + ' respondeu HTTP ' + response.status)
    bytes = Buffer.from(await response.arrayBuffer())
  }
  if (!bytes || bytes.length !== entry.bytes || createHash('sha256').update(bytes).digest('hex') !== entry.sha256) {
    throw new Error('Fonte ausente ou diferente do manifesto: ' + entry.file)
  }
  if (args.includes('--download')) {
    await mkdir(dirname(target), { recursive: true })
    await writeFile(target, bytes)
  }
}
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder })
await Promise.all([MeshoptDecoder.ready, MeshoptSimplifier.ready])
await mkdir(output, { recursive: true })
const round = (n: number) => Number(n.toFixed(5))

function compressed(bytes: string | Buffer) {
  return zstdCompressSync(bytes, {
    params: { [constants.ZSTD_c_compressionLevel]: 12, [constants.ZSTD_c_contentSizeFlag]: 1 },
  }).toString('base64')
}

function lua(value: unknown): string {
  if (typeof value === 'number' || typeof value === 'boolean') return String(value)
  if (typeof value === 'string') return value.length > 48_000
    ? 'table.concat({' + value.match(/.{1,48000}/g)!.map(part => JSON.stringify(part)).join(',\n') + '})'
    : JSON.stringify(value)
  if (Array.isArray(value)) return '{' + value.map(lua).join(',') + '}'
  if (value && typeof value === 'object') return '{' + Object.entries(value).map(([key, child]) => '[' + JSON.stringify(key) + ']=' + lua(child)).join(',') + '}'
  throw new Error('Valor inválido durante a conversão')
}

function pixels(bytes: Uint8Array, mime: string) {
  return mime === 'image/jpeg' ? jpeg.decode(bytes, { useTArray: true }) : PNG.sync.read(Buffer.from(bytes))
}

function map(texture: Texture, size: number, kind: 'color' | 'normal' | 'roughness', style: Species) {
  const image = pixels(texture.getImage()!, texture.getMimeType())
  const output = Buffer.alloc(size * size * 4)
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const dest = (y * size + x) * 4
    const sample = [0, 0, 0]
    for (const dy of [0.25, 0.75]) for (const dx of [0.25, 0.75]) {
      const index = (Math.floor((y + dy) * image.height / size) * image.width + Math.floor((x + dx) * image.width / size)) * 4
      for (let channel = 0; channel < 3; channel++) sample[channel] += image.data[index + channel]! / 4
    }
    const [r, g, b] = sample as [number, number, number]
    let color = [r, g, b]
    if (kind === 'roughness') {
      const rough = Math.max(style === 'fire' ? 148 : 171, g)
      color = [rough, rough, rough]
    } else if (kind === 'color' && style === 'ice') {
      const luminance = r * 0.30 + g * 0.52 + b * 0.18
      const vein = Math.max(0, r - b) * 0.40
      color = [luminance * 0.62, luminance * 0.92 + 12 + vein, luminance * 1.06 + 25 + vein]
    } else if (kind === 'color' && style === 'storm') {
      const luminance = r * 0.25 + g * 0.51 + b * 0.24
      color = [r * 0.65 + luminance * 0.13, g * 0.71 + luminance * 0.15, b * 0.83 + 8]
    }
    for (const [channel, value] of color.entries()) output[dest + channel] = Math.min(255, Math.round(value))
    output[dest + 3] = 255
  }
  return compressed(output)
}

function sampleChannel(time: number, input: Accessor, output: Accessor, cubic: boolean, step: boolean, quaternion: boolean) {
  const count = input.getCount()
  let low = 0
  let high = count - 1
  while (low + 1 < high) {
    const middle = (low + high) >> 1
    if (input.getScalar(middle) <= time) low = middle
    else high = middle
  }
  if (time >= input.getScalar(high)) low = high
  const index = (i: number) => cubic ? 3 * i + 1 : i
  const left = output.getElement(index(low), [])
  if (high === low || step) return left
  const right = output.getElement(index(high), [])
  const fraction = Math.max(0, (time - input.getScalar(low)) / (input.getScalar(high) - input.getScalar(low)))
  if (quaternion) return new Quaternion().fromArray(left).slerp(new Quaternion().fromArray(right), fraction).toArray()
  return left.map((number, i) => number + (right[i]! - number) * fraction)
}

function sampled(animation: Animation, time: number, nodes: Node[]) {
  const transforms = new Map<Node, Map<string, number[]>>()
  for (const channel of animation.listChannels()) {
    const node = channel.getTargetNode()
    const sampler = channel.getSampler()
    const path = channel.getTargetPath()
    if (!node || !sampler || !path || path === 'weights') continue
    if (!transforms.has(node)) transforms.set(node, new Map())
    transforms.get(node)!.set(path, sampleChannel(time, sampler.getInput()!, sampler.getOutput()!,
      sampler.getInterpolation() === 'CUBICSPLINE', sampler.getInterpolation() === 'STEP', path === 'rotation'))
  }
  const matrices = new Map<Node, Matrix4>()
  function matrix(node: Node) {
    const found = matrices.get(node)
    if (found) return found
    const channel = transforms.get(node)
    const local = new Matrix4().compose(new Vector3().fromArray(channel?.get('translation') ?? node.getTranslation()),
      new Quaternion().fromArray(channel?.get('rotation') ?? node.getRotation()),
      new Vector3().fromArray(channel?.get('scale') ?? node.getScale()))
    const parent = node.getParentNode()
    if (parent) local.premultiply(matrix(parent))
    matrices.set(node, local)
    return local
  }
  return nodes.map(matrix)
}

function matrixRecord(matrix: Matrix4) {
  const p = new Vector3(), q = new Quaternion(), s = new Vector3()
  matrix.decompose(p, q, s)
  return [...p.toArray(), ...q.normalize().toArray()].map(round)
}

for (const species of Object.keys(config) as Species[]) {
  const entry = config[species]
  const doc = (await io.read(entry.source)).getRoot()
  const skin = doc.listSkins()[0]!
  const sourceJoints = skin.listJoints()
  const center = sourceJoints.find(joint => joint.getName() === entry.center)!
  const space = new Matrix4().makeRotationY(entry.turn).multiply(new Matrix4().makeScale(entry.scale, entry.scale, entry.scale))
    .multiply(new Matrix4().makeTranslation(...center.getWorldTranslation().map(x => -x) as [number, number, number]))
  // Preserve the nearest joint relationship, including intermediate glTF nodes.
  const parents = new Map<Node, Node>()
  for (const joint of sourceJoints) {
    let parent = joint.getParentNode()
    while (parent && !sourceJoints.includes(parent)) parent = parent.getParentNode()
    if (parent) parents.set(joint, parent)
  }
  const bones: Node[] = []
  function insert(joint: Node) {
    if (bones.includes(joint)) return
    const parent = parents.get(joint)
    if (parent) insert(parent)
    bones.push(joint)
  }
  sourceJoints.forEach(insert)
  const indexOf = (node?: Node) => node ? bones.indexOf(node) + 1 : 0
  const toGame = (world: Matrix4) => {
    const p = new Vector3(), q = new Quaternion(), s = new Vector3()
    world.decompose(p, q, s)
    return new Matrix4().compose(p.applyMatrix4(space), q.premultiply(new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), entry.turn)), new Vector3(1, 1, 1))
  }
  const rest = bones.map(node => toGame(new Matrix4().fromArray(node.getWorldMatrix())))
  const relations = bones.map((bone, i) => {
    const parent = indexOf(parents.get(bone))
    const transform = parent ? rest[parent - 1]!.clone().invert().multiply(rest[i]!) : rest[i]!.clone()
    return { name: bone.getName(), parent, transform, absolute: rest[i]! }
  })
  const animations = {}
  for (const [key, name] of Object.entries(entry.clips)) {
    const animation = doc.listAnimations().find(a => a.getName() === name)!
    const duration = Math.max(...animation.listSamplers().map(s => s.getInput()!.getMax([])[0]!))
    const frames = Math.max(4, Math.ceil(duration * 18))
    const rows = []
    for (let i = 0; i <= frames; i++) {
      const absolute = sampled(animation, duration * i / frames, bones).map(toGame)
      rows.push(absolute.flatMap((pose, j) => {
        const bone = relations[j]!
        const relative = bone.parent ? absolute[bone.parent - 1]!.clone().invert().multiply(pose) : pose.clone()
        const delta = bone.transform.clone().invert().multiply(relative)
        // Root translation is reserved for the flight controller.
        if (!bone.parent) delta.setPosition(0, 0, 0)
        return matrixRecord(delta)
      }))
    }
    Object.assign(animations, { [key]: { duration: round(duration), frames: rows } })
  }

  const parts = []
  const materials: Record<string, unknown> = {}
  const normalMatrix = new Quaternion().setFromAxisAngle(new Vector3(0, 1, 0), entry.turn)
  for (const node of doc.listNodes().filter(node => node.getMesh() && node.getSkin() === skin)) {
    const meshWorld = new Matrix4().fromArray(node.getWorldMatrix())
    const qMesh = new Quaternion().setFromRotationMatrix(meshWorld.clone().extractRotation(meshWorld))
    for (const primitive of node.getMesh()!.listPrimitives()) {
      const position = primitive.getAttribute('POSITION')!, normal = primitive.getAttribute('NORMAL')!
      const uv = primitive.getAttribute('TEXCOORD_0')!, joints = primitive.getAttribute('JOINTS_0')!
      const weights = primitive.getAttribute('WEIGHTS_0')!
      let indices: Uint32Array = Uint32Array.from(primitive.getIndices()?.getArray() ?? Array.from({ length: position.getCount() }, (_, i) => i))
      const originalMat = primitive.getMaterial()!
      const texture = originalMat.getBaseColorTexture()!
      const material = String(doc.listMaterials().indexOf(originalMat) + 1)
      const size = originalMat.getNormalTexture() ? 512 : 128
      if (!materials[material]) {
        const normalMap = originalMat.getNormalTexture()
        const roughnessMap = originalMat.getMetallicRoughnessTexture()
        materials[material] = {
          size, color: map(texture, size, 'color', originalMat.getNormalTexture() ? species : 'fire'),
          ...(normalMap ? { normal: map(normalMap, size, 'normal', species) } : {}),
          ...(roughnessMap ? { roughness: map(roughnessMap, size, 'roughness', species) } : {}),
        }
      }
      if (indices.length > 54_000) {
        const verts = Float32Array.from(position.getArray()!)
        ;[indices] = MeshoptSimplifier.simplify(indices, verts, 3, 36_000, 0.013, ['LockBorder'])
      }
      for (let base = 0; base < indices.length; base += 54_000) {
        const segment = indices.subarray(base, base + 54_000)
        const remap = new Map<number, number>()
        const geometry: number[][] = []
        const faces: number[] = []
        let lo = new Vector3(Infinity, Infinity, Infinity), hi = new Vector3(-Infinity, -Infinity, -Infinity)
        for (const index of segment) {
          let next = remap.get(index)
          if (next === undefined) {
            next = geometry.length + 1
            remap.set(index, next)
            const p = new Vector3().fromArray(position.getElement(index, [])).applyMatrix4(meshWorld).applyMatrix4(space)
            lo = lo.min(p); hi = hi.max(p)
            const n = new Vector3().fromArray(normal.getElement(index, [])).applyQuaternion(qMesh).applyQuaternion(normalMatrix).normalize()
            const t = uv.getElement(index, [])
            const j = joints.getElement(index, []).map(v => indexOf(sourceJoints[v]))
            const w = weights.getElement(index, [])
            geometry.push([...p.toArray(), ...n.toArray(), ...t, ...j, ...w])
          }
          faces.push(next)
        }
        const anchor = lo.clone().add(hi).multiplyScalar(0.5)
        for (const vertex of geometry) {
          vertex[0]! -= anchor.x
          vertex[1]! -= anchor.y
          vertex[2]! -= anchor.z
        }
        parts.push({ anchor: anchor.toArray().map(round), material, geometry: geometry.map(v => v.map(round)), faces })
      }
    }
  }
  if (!parts.length || !bones.length || !Object.keys(animations).length) throw new Error('Modelo incompleto: ' + species)
  const partsData = { parts, bones: relations.map(bone => ({
    name: bone.name, parent: bone.parent, rest: matrixRecord(bone.transform), absolute: matrixRecord(bone.absolute),
  })), animations }
  await writeFile(join(output, species + '.luau'),
    '-- Converted from the attributed glTF source by scripts/vendaval-v3-assets.ts.\nreturn ' +
    lua({ geometry: compressed(JSON.stringify(partsData)), materials }) + '\n')
  console.log(species, parts.reduce((sum, part) => sum + part.faces.length / 3, 0), 'triângulos', bones.length, 'ossos', Object.keys(animations).join(','))
}

const icons: Record<string, string> = {}
for (const key of ['boom_bomb', 'rocket_rush', 'golden_wings', 'frost_shot', 'bubble_guard', 'orbit_missiles', 'storm_bolt', 'spring', 'coin_burst']) {
  const png = PNG.sync.read(await readFile(join(vendor, 'assets/ui/v2/icons/item_' + key + '.png')))
  const size = 96
  const rgba = Buffer.alloc(size * size * 4)
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const source = (Math.floor(y * png.height / size) * png.width + Math.floor(x * png.width / size)) * 4
    png.data.copy(rgba, (y * size + x) * 4, source, source + 4)
  }
  icons[key] = compressed(rgba)
}
await writeFile(join(output, 'Icons.luau'), '-- Adapted SkyRally art by Waku Worldwide, CC BY 4.0.\nreturn ' + lua(icons) + '\n')

const scenery = JSON.parse(await readFile('library/templates/vendaval-environment.json', 'utf8'))
const detail: Record<string, unknown> = {}
{
  const palette = [
    [112, 137, 102], [132, 150, 110], [88, 117, 95], [154, 155, 126],
    [125, 130, 137], [94, 102, 118], [106, 117, 127], [139, 131, 121], [74, 81, 102],
  ]
  const layers = [[0.49, 0.12], [0.5, 0.34], [0.475, 0.52], [0.24, 0.53], [-0.07, 0.47], [-0.31, 0.32], [-0.50, 0.035]]
  const positions: number[] = [0, 0.497, 0]
  const triangles: number[][] = []
  const spokes = 36
  for (const [height, radius] of layers) {
    for (let i = 0; i < spokes; i++) {
      const theta = i / spokes * Math.PI * 2
      const variation = 1 + Math.sin(5 * theta + Math.PI * height) * 0.14 + Math.cos(9 * theta + 1.6) * 0.073
      const twist = theta + height * 0.15
      const bevel = Math.sin(9 * theta + 1.5 * height) * (height > 0.45 ? 0.008 : 0.055)
      positions.push(round(Math.cos(twist) * radius * variation + (0.49 - height) * 0.11),
        round(height + bevel), round(Math.sin(twist) * radius * variation))
    }
  }
  for (let i = 0; i < spokes; i++) {
    const next = (i + 1) % spokes
    triangles.push([0, 1 + next, 1 + i, (i * 17) % 4])
    for (let level = 0; level < layers.length - 1; level++) {
      const first = 1 + level * spokes
      const second = first + spokes
      const color = level <= 1 ? (i * 7 + level) % 4 : 4 + (i * 7 + level * 3) % 5
      triangles.push([first + i, first + next, second + i, color], [first + next, second + next, second + i, color])
    }
  }
  detail['conclave-island'] = { positions, triangles, palette }
}
for (const id of ['conclave-arch', 'conclave-tunnel']) {
  const scene = (await io.read('third-party/vendaval-v3/geometry/' + id + '.glb')).getRoot()
  const positions: number[] = []
  const triangles: number[][] = []
  const palette: number[][] = []
  const tintIndices = new Map<string, number>()
  const lo = new Vector3(Infinity, Infinity, Infinity), hi = new Vector3(-Infinity, -Infinity, -Infinity)
  for (const node of scene.listNodes()) {
    const matrix = new Matrix4().fromArray(node.getWorldMatrix())
    for (const primitive of node.getMesh()?.listPrimitives() ?? []) {
      const position = primitive.getAttribute('POSITION')!, uv = primitive.getAttribute('TEXCOORD_0')
      const material = primitive.getMaterial()
      const texture = material?.getBaseColorTexture()
      const image = texture ? pixels(texture.getImage()!, texture.getMimeType()) : undefined
      const buffer = Uint32Array.from(primitive.getIndices()?.getArray() ?? Array.from({ length: position.getCount() }, (_, i) => i))
      const [indices] = buffer.length > 5700
        ? MeshoptSimplifier.simplify(buffer, Float32Array.from(position.getArray()!), 3, 5700, 0.012)
        : [buffer]
      const map = new Map<number, number>()
      for (let n = 0; n < indices.length; n += 3) {
        const face = [...indices.subarray(n, n + 3)]
        const mapped = face.map(index => {
          const found = map.get(index)
          if (found !== undefined) return found
          const p = new Vector3().fromArray(position.getElement(index, [])).applyMatrix4(matrix)
          lo.min(p); hi.max(p)
          const next = positions.length / 3
          positions.push(...p.toArray())
          map.set(index, next)
          return next
        })
        if (new Set(mapped).size !== 3) continue
        let color = (material?.getBaseColorFactor() ?? [0.8, 0.8, 0.8]).slice(0, 3).map(x => x * 255)
        if (image && uv) {
          const t = face.map(index => uv.getElement(index, []))
          const avg = (channel: number) => (((t[0]![channel]! + t[1]![channel]! + t[2]![channel]!) / 3) % 1 + 1) % 1
          const pixel = (Math.floor(avg(1) * image.height) * image.width + Math.floor(avg(0) * image.width)) * 4
          color = color.map((v, i) => v * image.data[pixel + i]! / 255)
        }
        color = color.map(value => Math.min(255, Math.round(value / 25) * 25))
        const key = color.join(',')
        if (!tintIndices.has(key)) { tintIndices.set(key, palette.length); palette.push(color) }
        triangles.push([...mapped, tintIndices.get(key)!])
      }
    }
  }
  const center = lo.clone().add(hi).multiplyScalar(0.5).toArray()
  const extent = hi.sub(lo).toArray()
  detail[id] = {
    positions: positions.map((value, i) => round((value - center[i % 3]!) / Math.max(0.001, extent[i % 3]!))),
    triangles, palette,
  }
}
await writeFile(join(output, 'Scenery.luau'), '-- Kenney kits (CC0) and two SkyRally meshes by Waku Worldwide (CC BY 4.0).\nreturn ' +
  lua({ ...scenery, ...detail }) + '\n')
await writeFile('library/templates/vendaval-v3-environment.json', JSON.stringify(detail) + '\n')
