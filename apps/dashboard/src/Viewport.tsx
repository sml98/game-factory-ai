import { Component, useEffect, useRef } from 'react'
import type { ReactNode } from 'react'
import { Canvas, useThree } from '@react-three/fiber'
import { OrbitControls } from 'three/addons/controls/OrbitControls.js'
import { TransformControls } from 'three/addons/controls/TransformControls.js'
import { MathUtils } from 'three'
import type { Mesh } from 'three'
import type { Part, Scene, Vec3 } from '../../../packages/scene-schema/scene.ts'

export type Transform = 'translate' | 'rotate' | 'scale'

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

  useEffect(() => {
    camera.position.set(87, 79, 98)
    const controls = new OrbitControls(camera, gl.domElement)
    controls.target.set(0, 0, 0)
    controls.minDistance = 8
    controls.maxDistance = 420
    controls.minZoom = 0.2
    controls.maxZoom = 45
    controls.maxPolarAngle = Math.PI / 2 - 0.025
    controls.update()
    controls.addEventListener('change', () => invalidate())
    orbit.current = controls
    invalidate()
    return () => { controls.dispose(); orbit.current = null }
  }, [camera, gl, invalidate, ortho])

  useEffect(() => {
    if (!ortho || size.width < 1 || size.height < 1) return
    camera.zoom = Math.min(6, size.width / 180, size.height / 136)
    camera.updateProjectionMatrix()
    invalidate()
  }, [camera, invalidate, ortho, size.width, size.height])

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
    <fog attach="fog" args={['#141627', 160, 450]} />
    <hemisphereLight args={['#e1e5ff', '#384257', 2]} />
    <directionalLight args={['#fff0dc', 3.1]} position={[-40, 90, 48]} castShadow shadow-mapSize={[1024, 1024]} shadow-camera-left={-75} shadow-camera-right={75} shadow-camera-top={75} shadow-camera-bottom={-75} shadow-normalBias={0.04} />
    <gridHelper args={[350, 70, '#41445f', '#252840']} position={[0, -4.04, 0]} />
    {scene.scene.objects.filter((item): item is Part => item.type !== 'Folder').map(item => {
      const active = selection.includes(item.id)
      return <mesh key={item.id} ref={mesh => { if (mesh) meshes.current.set(item.id, mesh); else meshes.current.delete(item.id) }}
        position={item.position} rotation={[...item.rotation.map(MathUtils.degToRad), 'XYZ'] as [number, number, number, 'XYZ']} scale={item.size}
        castShadow receiveShadow onClick={event => { event.stopPropagation(); select(item.id, event.shiftKey) }}>
        <boxGeometry args={[1, 1, 1]} />
        <meshStandardMaterial color={item.color} emissive={active || item.material === 'Neon' ? item.color : '#000000'}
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
