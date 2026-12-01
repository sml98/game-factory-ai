import { createHash } from 'node:crypto'
import { chmod, mkdir, readFile, writeFile } from 'node:fs/promises'
import { join } from 'node:path'
import { unzipSync } from 'fflate'
import { root } from '../engine/compiler/build.ts'

const windows = process.platform === 'win32'
if ((!windows && process.platform !== 'linux') || process.arch !== 'x64') throw new Error('O instalador atende Windows e Linux x64. Para outro ambiente, configure ROJO_BIN, LUNE_BIN e LUAU_COMPILE_BIN.')
const platform = windows ? 'windows-x86_64' : 'linux-x86_64'
const sources = [
  ['rojo-rbx/rojo', 'v7.7.1', 'rojo-7.7.1-' + platform + '.zip', 'rojo',
    windows ? 'd4dfa3493a1613a43fc87312d6dac660d7c8bf38e6a99aa5dcd0d26154ba0b82' : '00feb4fa0829a1dd72b49df2639da519a352bfe13cadcd83969e2ba2bb5693c4'],
  ['lune-org/lune', 'v0.11.2', 'lune-0.11.2-' + platform + '.zip', 'lune',
    windows ? '6d57c0becb358e5865abc60a5b8c442f4a48e3882439c6e7c39f24216b623790' : '319d7ffaca3a0c18ce3bea918f05a9c4d92baec66b9dde4b497d528bdead6b7e'],
  ['luau-lang/luau', '0.748', 'luau-' + (windows ? 'windows' : 'ubuntu') + '.zip', 'luau-compile',
    windows ? '072b06454fb0fa5c355a6aaae361a01c4d35d120a37d0fe4fd1a880a9ffebeab' : 'e6905c04dbccaeff54ca4986b0017f125db5aa301bcb34d0446355cbfee5bc83'],
]
const directory = join(root, '.tools')
await mkdir(directory, { recursive: true })
for (const [repo, version, archiveName, tool, sha256] of sources) {
  const path = join(directory, archiveName)
  let pack: Uint8Array
  try { pack = await readFile(path) }
  catch {
    const url = 'https://github.com/' + repo + '/releases/download/' + version + '/' + archiveName
    const response = await fetch(url, { signal: AbortSignal.timeout(60_000) })
    if (!response.ok) throw new Error('Download HTTP ' + response.status + ' de ' + archiveName)
    pack = new Uint8Array(await response.arrayBuffer())
  }
  if (createHash('sha256').update(pack).digest('hex') !== sha256) throw new Error('SHA-256 divergente de ' + archiveName)
  const executable = tool + (windows ? '.exe' : '')
  const binary = unzipSync(pack, { filter: file => file.name === executable })[executable]
  if (!binary) throw new Error('Executável ausente no pacote ' + archiveName)
  const destination = join(directory, executable)
  await writeFile(destination, binary)
  if (!windows) await chmod(destination, 0o755)
  console.log(tool + ' ' + version + ' · SHA-256 do pacote verificado')
}
