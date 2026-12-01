import { readFile, readdir } from 'node:fs/promises'
import { join } from 'node:path'
import { strToU8, zipSync } from 'fflate'
import { root } from './build.ts'
import { makeRojoProject } from './rojo.ts'
import type { Scene } from '../../packages/scene-schema/scene.ts'
import type { TemplateId } from '../../library/templates/catalog.ts'

export async function exportProject(scene: Scene, template: TemplateId) {
  const files: Record<string, Uint8Array> = {
    'scene.json': strToU8(JSON.stringify(scene, null, 2)),
    'default.project.json': strToU8(JSON.stringify(makeRojoProject(scene, template), null, 2)),
  }
  const source = join(root, 'library', 'templates', template)
  for (const location of await readdir(source, { recursive: true })) {
    if (location.endsWith('.luau')) files['src/' + location.replaceAll('\\', '/')] = await readFile(join(source, location))
  }
  if (template === 'vendaval') {
    const library = join(root, 'third-party', 'vendaval')
    for (const artifact of await readdir(library, { withFileTypes: true })) {
      if (artifact.isFile()) files['third-party/vendaval/' + artifact.name] = await readFile(join(library, artifact.name))
    }
  }
  return zipSync(files)
}
