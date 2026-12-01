import { readFile, stat, writeFile } from 'node:fs/promises'
import { draftScene } from '../integrations/openai/scene-draft.ts'
import { validateScene } from '../packages/scene-schema/scene.ts'

const [source, destination, brief, approval] = process.argv.slice(2)
try {
  if (!source || !destination || !brief || approval !== '--approve-api-use') {
    throw new Error('Uso: npm run agent:draft -- <scene.json> <proposta.json> "<briefing>" --approve-api-use')
  }
  const key = process.env.OPENAI_API_KEY?.trim()
  const model = process.env.FACTORY_OPENAI_MODEL?.trim()
  if (!key || !model) throw new Error('Configure OPENAI_API_KEY e FACTORY_OPENAI_MODEL no ambiente da CLI.')
  if ((await stat(source)).size > 48_000) throw new Error('Limite de 48 KiB para a entrada do agente.')
  if (await stat(destination).then(() => true, error => {
    if (error.code === 'ENOENT') return false
    throw error
  })) throw new Error('Escolha um arquivo de saída novo.')
  const scene = validateScene(JSON.parse(await readFile(source, 'utf8')))
  const result = await draftScene({ key, model, scene, brief })
  await writeFile(destination, JSON.stringify(result.draft, null, 2) + '\n', { flag: 'wx' })
  console.log(JSON.stringify({ summary: result.summary, usage: result.usage, file: destination }))
} catch (error) {
  console.error(error instanceof Error ? error.message : 'Falha ao gerar proposta.')
  process.exitCode = 1
}
