import { createHash } from 'node:crypto'
import { join } from 'node:path'
import { readFile } from 'node:fs/promises'
import { openStore } from '../../packages/database/store.ts'
import { configFromEnvironment, robloxCloud } from './client.ts'

const [command, first, second, third] = process.argv.slice(2)
try {
  const config = configFromEnvironment()
  const cloud = robloxCloud(config)
  if (command === 'verify') {
    const result = await cloud.verify()
    console.log('Staging privado confirmado · ' + result.path)
  } else if (command === 'publish' && second === '--approve-place' && third === config.place && first && /^[a-f0-9-]{36}$/.test(first)) {
    const store = openStore()
    try {
      const artifact = store.db.prepare("SELECT sha256 FROM builds WHERE id=? AND format='rbxl' AND status='succeeded'").get(first)
      if (!artifact) throw new Error('Informe o ID de uma compilação RBXL validada.')
      const buffer = await readFile(join(store.dir, 'builds', first, 'game.rbxl'))
      if (createHash('sha256').update(buffer).digest('hex') !== artifact.sha256) throw new Error('O hash do artefato diverge do registro de compilação.')
      const operation = await cloud.startPublication(new Uint8Array(buffer))
      store.audit('staging-cli', 'roblox.publish.requested', first + ' ' + operation)
      console.log('Operação ' + operation)
      const result = await cloud.publication(operation)
      store.audit('staging-cli', 'roblox.publish.completed', first + ' ' + result.version)
      console.log(JSON.stringify(result))
    } finally { store.db.close() }
  } else if (command === 'publication' && first) {
    await cloud.verify()
    console.log(JSON.stringify(await cloud.publication(first)))
  } else if (command === 'test' && first && (second === 'animal' || second === 'blank' || second === 'vendaval')) {
    const task = await cloud.startSmoke(first, second)
    console.log('Tarefa ' + task)
    const result = await cloud.smokeResult(first, task)
    console.log(JSON.stringify(result, null, 2))
    if (!result.passed) process.exitCode = 1
  } else if (command === 'result' && first && second) {
    await cloud.verify()
    const result = await cloud.smokeResult(first, second)
    console.log(JSON.stringify(result, null, 2))
    if (!result.passed) process.exitCode = 1
  } else {
    throw new Error('Comandos: verify | publish <build-id> --approve-place <place-id> | publication <operation> | test <versão> <animal|vendaval|blank> | result <versão> <tarefa>')
  }
} catch (error) {
  console.error(error instanceof Error ? error.message : 'Erro no Open Cloud.')
  process.exitCode = 1
}
