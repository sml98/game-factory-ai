import { Component, useEffect, useRef, useState } from 'react'
import type { ReactNode } from 'react'
import { Canvas, useThree } from '@react-three/fiber'
import { OrbitControls } from 'three/addons/controls/OrbitControls.js'
import { TransformControls } from 'three/addons/controls/TransformControls.js'
import { BufferGeometry, Color, Float32BufferAttribute, MathUtils, SRGBColorSpace, Vector3 } from 'three'
import type { Mesh } from 'three'
import type { Part, Scene, SceneMeshAsset, Vec3 } from '../../../packages/scene-schema/scene.ts'
import originalAssets from '../../../library/templates/vendaval-environment.json'
import conclaveAssets from '../../../library/templates/vendaval-v3-environment.json'
const assets = { ...originalAssets, ...conclaveAssets }

export type Transform = 'translate' | 'rotate' | 'scale'

const assetGeometries = new Map<SceneMeshAsset, BufferGeometry>()
function assetGeometry(id: SceneMeshAsset) {
  const cached = assetGeometries.get(id)
  if (cached) return cached
  const asset = assets[id]
  const position: number[] = []
  const colors: number[] = []
  for (const [a, b, c, colorIndex] of asset.triangles) {
    const [red, green, blue] = asset.palette[colorIndex]
    const color = new Color().setRGB(red / 255, green / 255, blue / 255, SRGBColorSpace)
    for (const vertex of [a, b, c]) {
      position.push(...asset.positions.slice(vertex * 3, vertex * 3 + 3))
      colors.push(color.r, color.g, color.b)
    }
  }
  const geometry = new BufferGeometry()
  geometry.setAttribute('position', new Float32BufferAttribute(position, 3))
  geometry.setAttribute('color', new Float32BufferAttribute(colors, 3))
  geometry.computeVertexNormals()
  assetGeometries.set(id, geometry)
  return geometry
}

function sceneFrame(scene: Scene) {
  const pieces = scene.scene.objects.filter((item): item is Part => item.type !== 'Folder')
  const low = [Infinity, Infinity, Infinity]
  const high = [-Infinity, -Infinity, -Infinity]
  for (const piece of pieces) {
    for (let axis = 0; axis < 3; axis++) {
      low[axis] = Math.min(low[axis], piece.position[axis] - piece.size[axis] / 2)
      high[axis] = Math.max(high[axis], piece.position[axis] + piece.size[axis] / 2)
    }
  }
  const span = Math.max(0, ...high.map((value, axis) => value - low[axis]))
  if (span <= 200) return { center: new Vector3(), span: 136, extended: false }
  return {
    center: new Vector3((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, (low[2] + high[2]) / 2),
    span,
    extended: true,
  }
}

class GraphicsBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false }
  static getDerivedStateFromError() { return { failed: true } }
  render() {
    return this.state.failed ? <div className="viewportFallback">WebGL indisponível. As propriedades da cena continuam editáveis.</div> : this.props.children
  }
}

function View({ scene, selection, mode, snap, ortho, select, update }: {
  scene: Scene; selection: string[]; mode: Transform; snap: boolean; ortho: boolean;
  select: (id: string, multi: boolean) => void; update: (id: string, change: Partial<Part>) => void
}) {
  const { camera, gl, scene: world, size, invalidate } = useThree()
  const orbit = useRef<OrbitControls | null>(null)
  const meshes = useRef(new Map<string, Mesh>())
  const updateRef = useRef(update)
  updateRef.current = update
  const selected = selection.length === 1 ? selection[0] : undefined
  const object = scene.scene.objects.find(item => item.id === selected)
  const [frame] = useState(() => sceneFrame(scene))

  useEffect(() => {
    camera.position.copy(frame.center).add(new Vector3(87, 79, 98).multiplyScalar(frame.extended ? frame.span / 119 : 1))
    camera.far = Math.max(1200, frame.span * 6)
    camera.updateProjectionMatrix()
    const controls = new OrbitControls(camera, gl.domElement)
    controls.target.copy(frame.center)
    controls.minDistance = 8
    controls.maxDistance = Math.max(420, frame.span * 4)
    controls.minZoom = Math.min(0.2, 80 / frame.span)
    controls.maxZoom = 45
    controls.maxPolarAngle = Math.PI / 2 - 0.025
    controls.update()
    controls.addEventListener('change', () => invalidate())
    orbit.current = controls
    invalidate()
    return () => { controls.dispose(); orbit.current = null }
  }, [camera, gl, invalidate, ortho, frame])

  useEffect(() => {
    if (!ortho || size.width < 1 || size.height < 1) return
    camera.zoom = Math.min(6, size.width / (frame.span * 1.32), size.height / frame.span)
    camera.updateProjectionMatrix()
    invalidate()
  }, [camera, invalidate, ortho, size.width, size.height, frame])

  useEffect(() => {
    if (!object || object.type === 'Folder') return
    const mesh = meshes.current.get(object.id)
    if (!mesh) return
    const controls = new TransformControls(camera, gl.domElement)
    const helper = controls.getHelper()
    controls.setMode(mode)
    controls.setTranslationSnap(snap ? 1 : null)
    controls.setRotationSnap(snap ? Math.PI / 12 : null)
    controls.setScaleSnap(snap ? 0.5 : null)
    controls.setSize(0.7)
    controls.attach(mesh)
    world.add(helper)
    const start = () => { if (orbit.current) orbit.current.enabled = false }
    const stop = () => {
      if (orbit.current) orbit.current.enabled = true
      const clamp = (n: number, min: number, max: number) => Number(MathUtils.clamp(n, min, max).toFixed(3))
      const [rx, ry, rz] = [mesh.rotation.x, mesh.rotation.y, mesh.rotation.z].map(n => clamp(MathUtils.radToDeg(n), -360, 360))
      updateRef.current(object.id, {
        position: mesh.position.toArray().map(n => clamp(n, -10000, 10000)) as Vec3,
        rotation: [rx, ry, rz],
        size: mesh.scale.toArray().map(n => clamp(n, 0.05, 2048)) as Vec3,
      })
    }
    controls.addEventListener('change', () => invalidate())
    controls.addEventListener('mouseDown', start)
    controls.addEventListener('mouseUp', stop)
    invalidate()
    return () => {
      controls.detach()
      world.remove(helper)
      controls.dispose()
      if (orbit.current) orbit.current.enabled = true
    }
  }, [camera, gl, world, object, mode, snap, invalidate])

  return <>
    <color attach="background" args={['#141627']} />
    <fog attach="fog" args={['#141627', Math.max(160, frame.span * 1.45), Math.max(450, frame.span * 3)]} />
    <hemisphereLight args={['#e1e5ff', '#384257', 2]} />
    <directionalLight args={['#fff0dc', 3.1]} position={[-40, 90, 48]} castShadow shadow-mapSize={[1024, 1024]} shadow-camera-left={-75} shadow-camera-right={75} shadow-camera-top={75} shadow-camera-bottom={-75} shadow-normalBias={0.04} />
    <gridHelper args={[Math.max(350, frame.span + 80), 70, '#41445f', '#252840']} position={[frame.center.x, -4.04, frame.center.z]} />
    {scene.scene.objects.filter((item): item is Part => item.type !== 'Folder').map(item => {
      const active = selection.includes(item.id)
      return <mesh key={item.id} ref={mesh => { if (mesh) meshes.current.set(item.id, mesh); else meshes.current.delete(item.id) }}
        position={item.position} rotation={[...item.rotation.map(MathUtils.degToRad), 'XYZ'] as [number, number, number, 'XYZ']} scale={item.size}
        castShadow receiveShadow onClick={event => { event.stopPropagation(); select(item.id, event.shiftKey) }}>
        {item.asset ? <primitive attach="geometry" object={assetGeometry(item.asset)} /> : <boxGeometry args={[1, 1, 1]} />}
        <meshStandardMaterial color={item.color} vertexColors={Boolean(item.asset)} emissive={active || item.material === 'Neon' ? item.color : '#000000'}
          emissiveIntensity={active ? 0.68 : item.material === 'Neon' ? 0.45 : 0}
          transparent={item.transparency > 0} opacity={1 - item.transparency} roughness={item.material === 'Glass' ? 0.18 : 0.82} />
      </mesh>
    })}
  </>
}

export function Viewport(props: Parameters<typeof View>[0]) {
  return <GraphicsBoundary><Canvas key={String(props.ortho)} aria-label="Pré-visualização da cena 3D" orthographic={props.ortho}
    camera={{ near: 0.1, far: 1200, fov: 45 }} fallback={<div className="viewportFallback">WebGL indisponível.</div>}
    frameloop="demand" shadows dpr={[1, 1.6]}>
    <View {...props} />
  </Canvas></GraphicsBoundary>
}
