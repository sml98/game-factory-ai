import { createHash, randomBytes, scrypt, scryptSync, timingSafeEqual } from 'node:crypto'
import type { Store } from '../database/store.ts'

const digest = (value: string) => createHash('sha256').update(value).digest('hex')
const ttl = 12 * 60 * 60
export const usernamePattern = /^[a-z0-9][a-z0-9_.-]{1,39}$/
const fakeSalt = randomBytes(16).toString('hex')

export function setUser(store: Store, username: string, password: string) {
  if (!usernamePattern.test(username) || password.length < 12 || password.length > 128) throw new Error('Usuário inválido ou senha fora do intervalo de 12 a 128 caracteres.')
  const salt = randomBytes(16).toString('hex')
  const hash = scryptSync(password, salt, 64).toString('hex')
  store.db.exec('BEGIN IMMEDIATE')
  try {
    store.db.prepare('INSERT INTO users VALUES(?,?,?) ON CONFLICT(username) DO UPDATE SET salt=excluded.salt,hash=excluded.hash').run(username, salt, hash)
    store.db.prepare('DELETE FROM sessions WHERE owner=?').run(username)
    store.audit(username, 'user.provisioned')
    store.db.exec('COMMIT')
  } catch (error) {
    store.db.exec('ROLLBACK')
    throw error
  }
}

export async function login(store: Store, owner: string, password: string) {
  const row = store.db.prepare('SELECT salt,hash FROM users WHERE username=?').get(owner) as { salt: string; hash: string } | undefined
  const given = await new Promise<Buffer>((resolve, reject) => scrypt(password, row?.salt ?? fakeSalt, 64, (error, key) => error ? reject(error) : resolve(key)))
  if (!row || !timingSafeEqual(given, Buffer.from(row.hash, 'hex'))) return null
  // A concurrent password rotation may have invalidated the password while scrypt yielded.
  if (store.db.prepare('SELECT hash FROM users WHERE username=?').get(owner)?.hash !== row.hash) return null
  const token = randomBytes(32).toString('base64url')
  const current = Date.now()
  store.db.prepare('DELETE FROM sessions WHERE expires<=?').run(current)
  store.db.prepare('INSERT INTO sessions VALUES(?,?,?)').run(digest(token), owner, current + ttl * 1000)
  store.audit(owner, 'session.login')
  return token
}

export function sessionToken(cookie = '') {
  return /(?:^|;\s*)factory_session=([a-zA-Z0-9_-]{43})(?:;|$)/.exec(cookie)?.[1]
}
export function sessionOwner(store: Store, token?: string) {
  if (!token) return null
  return store.db.prepare('SELECT owner FROM sessions WHERE token=? AND expires>?').get(digest(token), Date.now())?.owner as string | undefined
}
export function endSession(store: Store, token?: string) {
  if (token) store.db.prepare('DELETE FROM sessions WHERE token=?').run(digest(token))
}
export function sessionCookie(token = '', secure = true) {
  return 'factory_session=' + token + '; HttpOnly; SameSite=Strict; Path=/; Max-Age=' + (token ? ttl : 0) + (secure ? '; Secure' : '')
}
