import { join } from 'node:path'
import { setTimeout as delay } from 'node:timers/promises'
import { compile } from '../../engine/compiler/build.ts'
import { openStore } from '../../packages/database/store.ts'

const store = openStore()
let stopping = false
process.on('SIGINT', () => { stopping = true })
process.on('SIGTERM', () => { stopping = true })
console.log('Worker de compilação disponível.')
try {
  while (!stopping) {
    const job = store.claim()
    if (!job) {
      await delay(750)
      continue
    }
    const folder = join(store.dir, 'builds', job.id)
    try {
      store.log(job.id, 'Compilando revisão ' + job.revision + ' · ' + job.format)
      const artifact = await compile({ scene: job.scene, template: job.template, folder, format: job.format }, message => store.log(job.id, message))
      store.finish(job.id, artifact)
    } catch (error) {
      store.log(job.id, error instanceof Error ? error.message : 'Falha de compilação.')
      store.finish(job.id)
    }
  }
} finally {
  store.db.close()
}
