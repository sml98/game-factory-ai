import { part, validateScene } from '../../packages/scene-schema/scene.ts'
import type { Scene, SceneObject, Vec3 } from '../../packages/scene-schema/scene.ts'
import { makeVendavalScene } from './vendaval-map.ts'
import { makeVendavalV3Scene } from './vendaval-v3-map.ts'

export const templates = [
  { id: 'blank', title: 'Cena inicial', description: 'Base e ponto de entrada para um projeto original.', category: 'Template', author: 'Game Factory AI', version: '1.0', origin: 'Original do projeto', license: 'Sem assets de terceiros' },
  { id: 'animal', title: 'Animal Evolution City', description: 'Praça, treinamento, loja de acessórios e pátio desbloqueável.', category: 'Jogo', author: 'Game Factory AI', version: '1.0', origin: 'Original do projeto', license: 'Sem assets de terceiros' },
  { id: 'vendaval', title: 'Dragões do Vendaval', description: 'Corrida aérea entre ilhas, três rotas, estábulo personalizável e disputa ranqueada.', category: 'Jogo', author: 'Game Factory AI', version: '1.1', origin: 'Jogo original com modelos de Quaternius e Kenney', license: 'Assets CC0 e código MIT' },
  { id: 'vendaval-v3', title: 'Vendaval V3 Conclave', description: 'Protótipo local de regata em duas voltas, santuário medieval e montarias elementais com rig.', category: 'Jogo', author: 'Game Factory AI', version: '3.0 prévia', origin: 'Jogo original com recursos de SkyRally e Regina Cachoa', license: 'Assets CC BY 4.0 e CC0, código MIT' },
] as const
export type TemplateId = (typeof templates)[number]['id']

export function generateScene(name: string, template: TemplateId): Scene {
  if (template === 'vendaval') return makeVendavalScene(name)
  if (template === 'vendaval-v3') return makeVendavalV3Scene(name)
  const objects: SceneObject[] = [
    part('ground', 'Ilha', [0, -2, 0], [112, 4, 94], '#507d64', { material: 'Grass' }),
    part('spawn', 'Entrada', [0, 0.5, 23], [7, 1, 7], '#63d7e8', { type: 'SpawnLocation', material: 'Neon' }),
  ]
  if (template === 'animal') {
    const group = (id: string, name: string) => objects.push({ type: 'Folder', id, name, parentId: null })
    const add = (groupId: string, id: string, label: string, position: Vec3, size: Vec3, color: string, options = {}) =>
      objects.push(part(id, label, position, size, color, { parentId: groupId, ...options }))
    group('plaza', 'Praça Central')
    add('plaza', 'path', 'Caminho', [0, 0.12, 8], [12, 0.24, 64], '#b7b6aa', { material: 'Concrete' })
    add('plaza', 'square', 'Praça', [0, 0.24, 0], [35, 0.46, 23], '#d1c9b7', { material: 'Concrete' })
    add('plaza', 'fountain-base', 'Base da fonte', [0, 1, 0], [9, 1.3, 9], '#758baf', { material: 'Slate' })
    add('plaza', 'fountain-light', 'Espelho da fonte', [0, 1.7, 0], [7, 0.2, 7], '#51bedc', { material: 'Neon' })
    add('plaza', 'fountain-pillar', 'Farol', [0, 3.1, 0], [1.5, 3, 1.5], '#c9f9ff', { material: 'Glass' })
    group('training', 'Treinamento')
    add('training', 'training-floor', 'Piso', [-32, 0.3, 2], [24, 0.6, 24], '#3b5780', { material: 'Concrete' })
    add('training', 'train-pad', 'TrainPad', [-32, 1.15, 2], [9, 1.1, 9], '#6c9bf6', { material: 'Neon' })
    group('shop', 'Loja')
    add('shop', 'shop-floor', 'Piso', [31, 0.4, 1], [25, 0.8, 21], '#b38176', { material: 'Wood' })
    add('shop', 'shop-roof', 'Telhado', [31, 8.7, 1], [25, 0.8, 22], '#b66889')
    for (const x of [20, 42]) for (const z of [-8, 10]) {
      add('shop', 'post-' + x + '-' + (z + 10), 'Coluna ' + x + ' ' + (z + 10), [x, 4.6, z], [1.3, 8, 1.3], '#78465f')
    }
    for (const [index, color] of ['#ffd474', '#73e5ce', '#e898ed'].entries()) {
      add('shop', 'style-' + (index + 1), 'Style' + (index + 1), [24 + index * 7, 1.5, 2], [3, 1.4, 4], color, { material: 'Neon' })
    }
    group('garden', 'Jardim da Evolução')
    add('garden', 'yard', 'Jardim', [0, 16, -31], [42, 1.3, 22], '#688558', { material: 'Grass' })
    add('garden', 'gate', 'EvolutionGate', [0, 2, -15], [6, 4, 2], '#c4aafa', { material: 'Neon', canCollide: false })
    add('garden', 'arrival', 'GardenArrival', [0, 17, -33], [5, 1, 5], '#c4aafa', { material: 'Glass' })
    add('garden', 'return', 'GardenExit', [0, 17, -39], [5, 1, 5], '#77c4e2', { material: 'Glass' })
    group('trees', 'Vegetação')
    for (const [i, [x, z]] of [[-45,-34],[-40,-22],[-24,-32],[26,-34],[41,-32],[45,22],[29,32],[-29,31],[-45,24],[-20,15],[20,15]].entries()) {
      const height = 4 + ((i * 7) % 5)
      add('trees', 'trunk-' + i, 'Tronco ' + (i + 1), [x, height / 2, z], [1.3, height, 1.3], '#73543f', { material: 'Wood' })
      add('trees', 'crown-' + i, 'Copa ' + (i + 1), [x, height + 0.4, z], [4.6, 3.6, 4.6], i % 2 === 0 ? '#76b97e' : '#80ad63', { material: 'Grass', canCollide: false })
    }
  }
  return validateScene({ schemaVersion: '1.0', scene: { name, objects } })
}
