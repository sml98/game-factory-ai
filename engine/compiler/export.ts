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
  if (template === 'vendaval' || template === 'vendaval-v3') {
    for (const catalog of template === 'vendaval' ? ['vendaval'] : ['vendaval', 'vendaval-v3']) {
      const library = join(root, 'third-party', catalog)
      for (const location of await readdir(library, { recursive: true, withFileTypes: true })) {
        if (!location.isFile()) continue
        const path = join(location.parentPath, location.name)
        files['third-party/' + catalog + '/' + path.slice(library.length + 1).replaceAll('\\', '/')] = await readFile(path)
      }
    }
  }
  return zipSync(files)
}
