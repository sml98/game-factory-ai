export async function api<T>(url: string, method = 'GET', data?: unknown): Promise<T> {
  const response = await fetch('/api' + url, {
    method,
    headers: data === undefined ? undefined : { 'content-type': 'application/json' },
    body: data === undefined ? undefined : JSON.stringify(data),
  })
  const payload = await response.json()
  if (!response.ok) throw new Error(payload.error ?? 'Falha na solicitação.')
  return payload as T
}

export const formatTime = (value: string) => new Intl.DateTimeFormat('pt-BR', { dateStyle: 'short', timeStyle: 'short' }).format(new Date(value))
export const message = (error: unknown) => error instanceof Error ? error.message : 'Ocorreu um erro.'
