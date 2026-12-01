import { mkdir, writeFile } from 'node:fs/promises'
import { join } from 'node:path'
import { NodeIO } from '@gltf-transform/core'
import type { Document, Node, Accessor, Material } from '@gltf-transform/core'
import { EXTMeshoptCompression, KHRMaterialsUnlit, KHRMeshQuantization, KHRTextureTransform } from '@gltf-transform/extensions'
import { MeshoptDecoder, MeshoptSimplifier } from 'meshoptimizer'
import { Matrix4, Quaternion, Vector3, Vector4 } from 'three'
import { PNG } from 'pngjs'
import { root } from '../engine/compiler/build.ts'

type V3 = [number, number, number]
type Face = [number, number, number, number]
type Mesh = { positions: number[]; triangles: Face[]; palette: V3[]; frames?: number[][]; duration?: number; roles?: string[] }

const io = new NodeIO().registerExtensions([EXTMeshoptCompression, KHRMaterialsUnlit, KHRMeshQuantization, KHRTextureTransform])
  .registerDependencies({ 'meshopt.decoder': MeshoptDecoder })
await Promise.all([MeshoptDecoder.ready, MeshoptSimplifier.ready])
const source = join(root, 'third-party', 'vendaval')
const targets = ['arch', 'tower', 'roof', 'rocks', 'cave'] as const
const decimals = (value: number) => Math.round(value * 1000) / 1000
const toByte = (linear: number) => Math.round(255 * (linear <= 0.0031308 ? 12.92 * linear : 1.055 * linear ** (1 / 2.4) - 0.055))
const asMatrix = (arr: number[]) => new Matrix4().fromArray(arr)

function makePose(document: Document, time: number, animate: boolean) {
  const translations = new Map<Node, number[]>()
  const rotations = new Map<Node, number[]>()
  const scales = new Map<Node, number[]>()
  const clip = animate && (document.getRoot().listAnimations().find(item => /flying.idle/i.test(item.getName())) ?? document.getRoot().listAnimations()[0])
  for (const channel of clip ? clip.listChannels() : []) {
    const node = channel.getTargetNode()
    const sampler = channel.getSampler()
    const input = sampler?.getInput()
    const output = sampler?.getOutput()
    const path = channel.getTargetPath()
    if (!node || !sampler || !input || !output || !path) continue
    if (sampler.getInterpolation() === 'CUBICSPLINE') throw new Error('O conversor Vendaval espera canais LINEAR ou STEP.')
    let high = 0
    while (high < input.getCount() - 1 && input.getScalar(high) < time) high++
    const low = Math.max(0, high - 1)
    const duration = input.getScalar(high) - input.getScalar(low)
    const frac = duration > 0 && sampler.getInterpolation() !== 'STEP'
      ? Math.min(1, Math.max(0, (time - input.getScalar(low)) / duration)) : 0
    const first = output.getElement(low, [])
    const last = output.getElement(high, [])
    if (path === 'rotation') rotations.set(node, new Quaternion().fromArray(first).slerp(new Quaternion().fromArray(last), frac).toArray())
    if (path === 'translation' || path === 'scale') {
      const value = new Vector3().fromArray(first).lerp(new Vector3().fromArray(last), frac).toArray()
      ;(path === 'translation' ? translations : scales).set(node, value)
    }
  }
  const world = new Map<Node, Matrix4>()
  function walk(node: Node, parent: Matrix4) {
    const transform = new Matrix4().compose(
      new Vector3().fromArray(translations.get(node) ?? node.getTranslation()),
      new Quaternion().fromArray(rotations.get(node) ?? node.getRotation()),
      new Vector3().fromArray(scales.get(node) ?? node.getScale()),
    ).premultiply(parent)
    world.set(node, transform)
    for (const child of node.listChildren()) walk(child, transform)
  }
  const scene = document.getRoot().getDefaultScene() ?? document.getRoot().listScenes()[0]
  for (const node of scene.listChildren()) walk(node, new Matrix4())
  return world
}

function transform(source: readonly number[], world: Matrix4, joints?: Matrix4[], weights?: number[], indices?: number[]) {
  const vertex = new Vector3().fromArray(source)
  if (!joints || !weights || !indices) return vertex.applyMatrix4(world)
  const point = new Vector4(vertex.x, vertex.y, vertex.z, 1)
  const total = new Vector4(0, 0, 0, 0)
  for (const [i, weight] of weights.entries()) {
    if (weight > 0 && joints[indices[i]]) total.addScaledVector(point.clone().applyMatrix4(joints[indices[i]]), weight)
  }
  return total.w > 0 ? new Vector3(total.x / total.w, total.y / total.w, total.z / total.w) : vertex.applyMatrix4(world)
}

const decoded = new Map<Uint8Array, PNG>()
function rgb(material: Material | null, uv: Accessor | null, vertices: number[], dragon: boolean): V3 {
  if (dragon) {
    const name = material?.getName() ?? ''
    if (/eye/i.test(name)) return name === 'Eye_Black' ? [25, 19, 28] : [255, 183, 112]
    if (/horn|claws/i.test(name)) return [238, 214, 170]
    if (/secondary|belly/i.test(name)) return [255, 248, 239]
    return [206, 220, 255]
  }
  const factor = material?.getBaseColorFactor() ?? [1, 1, 1, 1]
  const texture = material?.getBaseColorTexture()
  const data = texture?.getImage()
  if (!uv || !data) return [toByte(factor[0]), toByte(factor[1]), toByte(factor[2])]
  if (texture?.getMimeType() !== 'image/png') throw new Error('Textura fora do contrato PNG dos modelos aprovados.')
  let image = decoded.get(data)
  if (!image) { image = PNG.sync.read(Buffer.from(data)); decoded.set(data, image) }
  const coordinates = vertices.map(index => uv.getElement(index, []))
  const transform = material?.getBaseColorTextureInfo()?.getExtension<import('@gltf-transform/extensions').Transform>('KHR_texture_transform')
  const scale = transform?.getScale() ?? [1, 1]
  const angle = transform?.getRotation() ?? 0
  const offsetUV = transform?.getOffset() ?? [0, 0]
  const uRaw = coordinates.reduce((sum, v) => sum + v[0], 0) * scale[0] / 3
  const vRaw = coordinates.reduce((sum, p) => sum + p[1], 0) * scale[1] / 3
  const u = uRaw * Math.cos(angle) - vRaw * Math.sin(angle) + offsetUV[0]
  const v = uRaw * Math.sin(angle) + vRaw * Math.cos(angle) + offsetUV[1]
  const x = Math.min(image.width - 1, Math.floor((u - Math.floor(u)) * image.width))
  const y = Math.min(image.height - 1, Math.floor((v - Math.floor(v)) * image.height))
  const offset = 4 * (x + y * image.width)
  return [0, 1, 2].map(i => Math.round(image.data[offset + i] * factor[i] / 4) * 4).map(value => Math.min(255, value)) as V3
}

function collect(document: Document, animation: boolean, time: number, faces: Face[], palette: V3[], roles: string[]) {
  const world = makePose(document, time, animation)
  const positions: number[] = []
  for (const [node, matrix] of world) {
    const mesh = node.getMesh()
    const skin = node.getSkin()
    const ibms = skin?.getInverseBindMatrices()
    const joints = skin?.listJoints().map((joint, i) => {
      const worldJoint = world.get(joint)
      if (!worldJoint) throw new Error('Junta ausente da cena GLTF: ' + joint.getName())
      return worldJoint.clone().multiply(ibms ? asMatrix(ibms.getElement(i, [])) : new Matrix4())
    })
    for (const primitive of mesh?.listPrimitives() ?? []) {
      const position = primitive.getAttribute('POSITION')
      const weights = primitive.getAttribute('WEIGHTS_0')
      const jointsAccessor = primitive.getAttribute('JOINTS_0')
      if (!position || primitive.getMode() !== 4) throw new Error('O pacote deve conter apenas triângulos.')
      const offset = positions.length / 3
      for (let i = 0; i < position.getCount(); i++) {
        const vertex = transform(position.getElement(i, []), matrix, joints, weights?.getElement(i, []), jointsAccessor?.getElement(i, []))
        positions.push(vertex.x, vertex.y, vertex.z)
      }
      if (time === 0) {
        const indices = primitive.getIndices()
        const uv = primitive.getAttribute('TEXCOORD_0')
        const name = primitive.getMaterial()?.getName() ?? ''
        const role = !animation ? 'static' : /eye/i.test(name) ? 'eye' : /horn|claws/i.test(name) ? 'horn' : /secondary|belly/i.test(name) ? 'contrast' : 'body'
        const count = indices?.getCount() ?? position.getCount()
        for (let i = 0; i < count; i += 3) {
          const tri = [i, i + 1, i + 2].map(index => indices?.getScalar(index) ?? index)
          const color = rgb(primitive.getMaterial(), uv, tri, animation)
          let colorId = palette.findIndex((sample, index) => roles[index] === role && color.every((value, channel) => value === sample[channel]))
          if (colorId < 0) { colorId = palette.length; palette.push(color); roles.push(role) }
          faces.push([tri[0] + offset, tri[1] + offset, tri[2] + offset, colorId])
        }
      }
    }
  }
  const head = [...world].find(([node]) => node.getName() === 'Head')?.[1]
  const torso = [...world].find(([node]) => ['Torso', 'Body'].includes(node.getName()))?.[1]
  return { positions, head: head ? new Vector3().setFromMatrixPosition(head) : null, torso: torso ? new Vector3().setFromMatrixPosition(torso) : null }
}

function bounds(points: number[]) {
  const low = [Infinity, Infinity, Infinity]
  const high = [-Infinity, -Infinity, -Infinity]
  for (const [index, value] of points.entries()) {
    const axis = index % 3
    low[axis] = Math.min(low[axis], value)
    high[axis] = Math.max(high[axis], value)
  }
  return { center: low.map((value, axis) => (value + high[axis]) / 2), size: low.map((value, axis) => high[axis] - value) }
}

function compact(mesh: Mesh) {
  const frames = mesh.frames ?? [mesh.positions]
  const welded = new Map<string, number>()
  const remap = new Map<number, number>()
  const original: number[] = []
  for (let index = 0; index < mesh.positions.length / 3; index++) {
    const key = frames.map(frame => frame.slice(3 * index, 3 * index + 3).join(',')).join(';')
    let mapped = welded.get(key)
    if (mapped === undefined) {
      mapped = original.length
      welded.set(key, mapped)
      original.push(index)
    }
    remap.set(index, mapped)
  }
  let triangles = mesh.triangles.map(([a, b, c, color]) => [remap.get(a)!, remap.get(b)!, remap.get(c)!, color] as Face)
    .filter(([a, b, c]) => a !== b && b !== c && a !== c)
  const merged = frames.map(frame => original.flatMap(index => frame.slice(3 * index, 3 * index + 3)))
  if (mesh.frames && triangles.length > 1700) {
    const points = Float32Array.from(merged[0])
    triangles = mesh.palette.flatMap((_, color) => {
      const indices = Uint32Array.from(triangles.filter(tri => tri[3] === color).flatMap(tri => tri.slice(0, 3)))
      if (indices.length === 0) return []
      const target = Math.min(indices.length, Math.max(60, 3 * Math.floor(indices.length * 0.3 / 3)))
      const [reduced] = MeshoptSimplifier.simplify(indices, points, 3, target, 0.012)
      return Array.from({ length: reduced.length / 3 }, (_, index) =>
        [reduced[3 * index], reduced[3 * index + 1], reduced[3 * index + 2], color] as Face)
    })
  }
  const used = [...new Set(triangles.flatMap(tri => tri.slice(0, 3)))].sort((a, b) => a - b)
  const compactIndex = new Map(used.map((index, compact) => [index, compact]))
  const result = merged.map(frame => used.flatMap(index => frame.slice(3 * index, 3 * index + 3)))
  mesh.positions = result[0]
  if (mesh.frames) mesh.frames = result
  mesh.triangles = triangles.map(([a, b, c, color]) => [compactIndex.get(a)!, compactIndex.get(b)!, compactIndex.get(c)!, color])
}

async function build(name: string, animated = false) {
  const document = await io.read(join(source, name + '.glb'))
  const triangles: Face[] = []
  const palette: V3[] = []
  const roles: string[] = []
  const pose = collect(document, animated, 0, triangles, palette, roles)
  if (!pose.positions.length || triangles.length === 0 || triangles.length > 8000) throw new Error('Limite de geometria excedido: ' + name)
  const extents = bounds(pose.positions)
  const center = animated && pose.torso ? pose.torso.toArray() : extents.center
  const opposite = animated && pose.head && pose.torso && pose.head.z > pose.torso.z
  const scale = animated ? [0, 1, 2].map(() => 16 / Math.max(extents.size[2], 0.01)) : extents.size.map(size => 1 / Math.max(size, 0.01))
  const normalize = (array: number[]) => array.map((value, index) => {
    const axis = index % 3
    const direction = opposite && axis !== 1 ? -1 : 1
    return decimals((value - center[axis]) * scale[axis] * direction)
  })
  const mesh: Mesh & {roles?: string[]} = {positions: normalize(pose.positions), triangles, palette}
  if (animated) {
    const clip = document.getRoot().listAnimations().find(item => /flying.idle/i.test(item.getName())) ?? document.getRoot().listAnimations()[0]
    const duration = Math.max(...clip.listSamplers().map(item => {
      const input = item.getInput()
      return input ? input.getScalar(input.getCount() - 1) : 0
    }))
    if (!Number.isFinite(duration) || duration <= 0) throw new Error('Animação de voo indisponível: ' + name)
    mesh.frames = [mesh.positions]
    mesh.duration = duration
    mesh.roles = roles
    for (let index = 1; index < 8; index++) {
      mesh.frames.push(normalize(collect(document, true, duration * index / 8, [], [], []).positions))
    }
  }
  compact(mesh)
  console.log(name + ': ' + (mesh.positions.length / 3) + ' vértices · ' + mesh.triangles.length + ' faces')
  return mesh
}

function lua(value: unknown): string {
  if (Array.isArray(value)) return '{' + value.map(lua).join(',') + '}'
  if (value !== null && typeof value === 'object') return '{' + Object.entries(value).map(([key, item]) => '[' + JSON.stringify(key) + ']=' + lua(item)).join(',') + '}'
  if (typeof value === 'number' && !Number.isFinite(value)) throw new Error('Coordenada de malha inválida.')
  return JSON.stringify(value)
}
const scenery = Object.fromEntries(await Promise.all(targets.map(async name => [name, await build(name)] as const)))
const dragons = Object.fromEntries(await Promise.all(['dragon', 'dragon-evolved'].map(async name => [name, await build(name, true)] as const)))
const game = join(root, 'library', 'templates', 'vendaval', 'shared')
await mkdir(game, { recursive: true })
await writeFile(join(game, 'AssetMeshes.luau'), '-- Gerado por scripts/vendaval-models.ts a partir dos GLB em third-party/vendaval.\nreturn ' + lua({ scenery, dragons }) + '\n')
await writeFile(join(root, 'library', 'templates', 'vendaval-environment.json'), JSON.stringify(scenery) + '\n')
