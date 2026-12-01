import { spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import { cp, mkdir, readFile, readdir, rename, writeFile } from 'node:fs/promises'
import { existsSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import type { Scene } from '../../packages/scene-schema/scene.ts'
import type { TemplateId } from '../../library/templates/catalog.ts'
import { validateVendavalCourse } from '../../library/templates/vendaval-map.ts'
import { validateVendavalV3Course } from '../../library/templates/vendaval-v3-map.ts'
import { makeRojoProject } from './rojo.ts'

export const root = fileURLToPath(new URL('../../', import.meta.url))
const templates = join(root, 'library', 'templates')

export function tool(name: string) {
  const executable = name + (process.platform === 'win32' ? '.exe' : '')
  const local = join(root, '.tools', executable)
  return process.env[name.toUpperCase().replaceAll('-', '_') + '_BIN'] || (existsSync(local) ? local : executable)
}

export function runTool(name: string, args: string[], cwd: string, timeoutMs = 30_000): Promise<string> {
  return new Promise((resolveResult, reject) => {
    const env: NodeJS.ProcessEnv = {}
    for (const key of ['PATH', 'Path', 'SystemRoot', 'WINDIR', 'TEMP', 'TMP', 'TMPDIR']) if (process.env[key]) env[key] = process.env[key]
    const child = spawn(tool(name), args, { cwd, env, shell: false, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'], timeout: timeoutMs })
    let output = ''
    const capture = (chunk: Buffer) => { output = (output + chunk.toString()).slice(-16_000) }
    child.stdout.on('data', capture)
    child.stderr.on('data', capture)
    child.once('error', error => reject(new Error(name + ': ' + error.message)))
    child.once('close', (code, signal) => code === 0 ? resolveResult(output.trim()) : reject(new Error(name + ' falhou (' + (signal ?? code) + ')\n' + output.trim())))
  })
}

export type BuildFormat = 'rbxl' | 'rbxlx'
export const artifactName = (format: BuildFormat) => 'game.' + format

export async function compile(options: { scene: Scene; template: TemplateId; folder: string; format: BuildFormat }, log: (message: string) => void = console.log) {
  if (options.template === 'vendaval') validateVendavalCourse(options.scene)
  if (options.template === 'vendaval-v3') validateVendavalV3Course(options.scene)
  const folder = resolve(options.folder)
  const source = join(folder, 'source')
  await mkdir(source, { recursive: true })
  await cp(join(templates, options.template), join(source, 'src'), { recursive: true })
  await writeFile(join(source, 'scene.json'), JSON.stringify(options.scene, null, 2))
  await writeFile(join(source, 'default.project.json'), JSON.stringify(makeRojoProject(options.scene, options.template), null, 2))
  if (options.template === 'animal') {
    const index = options.scene.scene.objects
    for (const name of ['Entrada', 'TrainPad', 'Style1', 'Style2', 'Style3', 'EvolutionGate', 'GardenArrival', 'GardenExit']) {
      const matches = index.filter(object => object.type !== 'Folder' && object.name === name)
      if (matches.length !== 1) throw new Error('O template Animal Evolution City exige uma peça com o nome ' + name + '.')
    }
  }
  const files = await readdir(join(source, 'src'), { recursive: true, withFileTypes: true })
  for (const entry of files.filter(entry => entry.isFile() && entry.name.endsWith('.luau'))) {
    await runTool('luau-compile', ['--null', join(entry.parentPath, entry.name)], source)
    log('Luau validado: ' + entry.name)
  }
  const artifact = artifactName(options.format)
  const temp = 'building.' + options.format
  log(await runTool('rojo', ['build', 'default.project.json', '--output', join(folder, temp)], source))
  log(await runTool('lune', ['run', join(root, 'tests', 'inspect-place.luau'), join(folder, temp), options.template, join(source, 'scene.json')], source))
  if (options.template === 'animal') log(await runTool('lune', ['run', join(root, 'tests', 'economy.luau')], source))
  if (options.template === 'vendaval') log(await runTool('lune', ['run', join(root, 'tests', 'vendaval.luau'), join(source, 'scene.json')], source))
  if (options.template === 'vendaval-v3') log(await runTool('lune', ['run', join(root, 'tests', 'vendaval-v3.luau'), join(source, 'scene.json')], source))
  const bytes = await readFile(join(folder, temp))
  const result = { file: artifact, bytes: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') }
  await rename(join(folder, temp), join(folder, artifact))
  log('SHA-256 ' + result.sha256 + ' · ' + result.bytes + ' bytes')
  return result
}
