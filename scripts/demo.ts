import { join } from 'node:path'
import { writeFile } from 'node:fs/promises'
import { compile, root } from '../engine/compiler/build.ts'
import { exportProject } from '../engine/compiler/export.ts'
import { generateScene } from '../library/templates/catalog.ts'

const name = 'Animal Evolution City'
const scene = generateScene(name, 'animal')
const folder = join(root, '.factory', 'demo')
const evidence: Record<string, unknown> = {}
for (const format of ['rbxl', 'rbxlx'] as const) {
  const log: string[] = []
  const artifact = await compile({ scene, template: 'animal', folder, format }, line => { log.push(line); console.log(line) })
  evidence[format] = { artifact, log }
}
await writeFile(join(folder, 'project.zip'), await exportProject(scene, 'animal'))
await writeFile(join(folder, 'verification.json'), JSON.stringify(evidence, null, 2) + '\n')
