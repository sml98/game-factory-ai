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
    ...(part.asset ? { Attributes: { VendavalAsset: { String: part.asset } } } : {}),
  }
}

export function makeRojoProject(scene: Scene, template: TemplateId) {
  validateScene(scene)
  const isV3 = template === 'vendaval-v3'
  const vendaval = template === 'vendaval' || isV3
  if (!vendaval && scene.scene.objects.some(object => object.type !== 'Folder' && object.asset)) {
    throw new Error('As malhas decorativas são exclusivas do template Vendaval.')
  }
  if (!isV3 && scene.scene.objects.some(object => object.type !== 'Folder' && object.asset?.startsWith('conclave-'))) {
    throw new Error('Os modelos do Conclave exigem o template Vendaval V3.')
  }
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
      Workspace: {
        $className: 'Workspace',
        FactoryScene: world,
        ...(vendaval ? {
          Terrain: { $className: 'Terrain', Clouds: { $className: 'Clouds', $properties: { Cover: 0.53, Density: 0.55, Color: [0.94, 0.95, 1] } } },
        } : {}),
      },
      Lighting: vendaval ? {
        $className: 'Lighting',
        $properties: isV3
          ? { ClockTime: 16.25, Brightness: 2.45, Ambient: [0.42, 0.42, 0.48], OutdoorAmbient: [0.49, 0.54, 0.69], EnvironmentDiffuseScale: 0.65, EnvironmentSpecularScale: 0.52 }
          : { ClockTime: 15.3, Brightness: 2.5, Ambient: [0.46, 0.48, 0.62], OutdoorAmbient: [0.6, 0.67, 0.78] },
        VendavalAtmosphere: { $className: 'Atmosphere', $properties: { Density: 0.225, Offset: 0.1, Color: [0.77, 0.84, 1], Decay: [0.56, 0.55, 0.68], Haze: 0.75, Glare: 0.08 } },
      } : { $className: 'Lighting', $properties: { ClockTime: 14, Brightness: 2, Ambient: [0.48, 0.48, 0.55] } },
      ServerScriptService: { $className: 'ServerScriptService', $path: 'src/server' },
      ...(template !== 'blank' ? { StarterPlayer: { StarterPlayerScripts: { $path: 'src/client' } } } : {}),
      ...(vendaval ? { ReplicatedStorage: { [isV3 ? 'VendavalV3Shared' : 'VendavalShared']: { $path: 'src/shared' } } } : {}),
      ...(isV3 ? { TextChatService: { $className: 'TextChatService', $properties: { CreateDefaultTextChannels: true } } } : {}),
    },
  }
}
