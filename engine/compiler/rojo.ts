import type { Part, Scene } from '../../packages/scene-schema/scene.ts'
import type { TemplateId } from '../../library/templates/catalog.ts'
import { validateScene } from '../../packages/scene-schema/scene.ts'

type Tree = { $className: string; $properties?: object; [name: string]: unknown }

function properties(part: Part) {
  const [x, y, z] = part.rotation.map(degrees => degrees * Math.PI / 180)
  const [a, b, c] = [Math.cos(x), Math.cos(y), Math.cos(z)]
  const [d, e, f] = [Math.sin(x), Math.sin(y), Math.sin(z)]
  const matrix = [b*c, -b*f, e, a*f+d*c*e, a*c-d*f*e, -d*b, d*f-a*c*e, d*c+a*f*e, a*b]
  const color = [1, 3, 5].map(offset => Number.parseInt(part.color.slice(offset, offset + 2), 16) / 255)
  return {
    Anchored: part.anchored,
    CanCollide: part.canCollide,
    Transparency: part.transparency,
    Size: part.size,
    CFrame: [...part.position, ...matrix],
    Color: { Color3: color },
    Material: part.material,
    TopSurface: 'Smooth',
    BottomSurface: 'Smooth',
    ...(part.type === 'SpawnLocation' ? { Neutral: true, Duration: 0 } : {}),
  }
}

export function makeRojoProject(scene: Scene, template: TemplateId) {
  validateScene(scene)
  const nodes = new Map<string | null, Tree>()
  const world = Object.assign(Object.create(null), { $className: 'Folder' }) as Tree
  nodes.set(null, world)
  for (const object of scene.scene.objects) {
    const node = Object.assign(Object.create(null), { $className: object.type }) as Tree
    if (object.type !== 'Folder') node.$properties = properties(object)
    nodes.set(object.id, node)
  }
  for (const object of scene.scene.objects) {
    nodes.get(object.parentId)![object.name] = nodes.get(object.id)
  }
  return {
    name: scene.scene.name,
    tree: {
      $className: 'DataModel',
      Workspace: { $className: 'Workspace', FactoryScene: world },
      Lighting: { $className: 'Lighting', $properties: { ClockTime: 14, Brightness: 2, Ambient: [0.48, 0.48, 0.55] } },
      ServerScriptService: { $className: 'ServerScriptService', $path: 'src/server' },
      ...(template !== 'blank' ? { StarterPlayer: { StarterPlayerScripts: { $path: 'src/client' } } } : {}),
      ...(template === 'vendaval' ? { ReplicatedStorage: { VendavalShared: { $path: 'src/shared' } } } : {}),
    },
  }
}
