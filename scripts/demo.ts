import { join } from 'node:path'
import { writeFile } from 'node:fs/promises'
import { compile, root } from '../engine/compiler/build.ts'
import { exportProject } from '../engine/compiler/export.ts'
import { generateScene } from '../library/templates/catalog.ts'

const specs = [
  { name: 'Animal Evolution City', template: 'animal', folder: join(root, '.factory', 'demo') },
  { name: 'Dragões do Vendaval', template: 'vendaval', folder: join(root, '.factory', 'demo', 'vendaval') },
  { name: 'Vendaval V3 Conclave', template: 'vendaval-v3', folder: join(root, '.factory', 'demo', 'vendaval-v3') },
] as const
for (const { name, template, folder } of specs) {
  const scene = generateScene(name, template)
  const evidence: Record<string, unknown> = {}
  for (const format of ['rbxl', 'rbxlx'] as const) {
    const log: string[] = []
    const artifact = await compile({ scene, template, folder, format }, line => { log.push(line); console.log(line) })
    evidence[format] = { artifact, log }
  }
  await writeFile(join(folder, 'project.zip'), await exportProject(scene, template))
  await writeFile(join(folder, 'verification.json'), JSON.stringify(evidence, null, 2) + '\n')
}
