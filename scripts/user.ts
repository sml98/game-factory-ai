import { openStore } from '../packages/database/store.ts'
import { setUser } from '../packages/security/auth.ts'

const username = process.argv[2] ?? ''
const password = process.env.FACTORY_SETUP_PASSWORD ?? ''
if (!password) throw new Error('Defina FACTORY_SETUP_PASSWORD no ambiente temporário antes de criar ou atualizar uma conta.')
const store = openStore()
try {
  setUser(store, username, password)
  console.log('Conta configurada: ' + username)
} finally {
  store.db.close()
}
