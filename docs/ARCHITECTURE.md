# Arquitetura

O monorepo tem um dashboard React/Vite, uma API HTTP em Node 24 e um worker separado. O direcionamento inicial é uma instância em nuvem com volume local persistente. O mesmo pacote executa no Windows para desenvolvimento. A versão usa SQLite WAL em vez de PostgreSQL para permitir validar o motor sem serviço externo. O banco e os artefatos ficam fora da árvore de código versionada.

```mermaid
flowchart LR
  Browser[Dashboard e editor 3D] --> API[API autenticada]
  API --> DB[(SQLite)]
  DB --> Worker[Worker Rojo e Luau]
  Worker --> Volume[Artefatos no volume]
  Volume --> API
  Volume --> Operator[CLI do operador]
  Operator --> Roblox[Staging Roblox privado]
```

- **Editor e cena.** `packages/scene-schema` valida o documento v1.0. O editor renderiza Part e SpawnLocation em coordenadas globais e usa Folder para organizar a hierarquia. Suporta propriedades e transformações, importação JSON com falha explícita para propriedades desconhecidas, além de exportação de projeto Rojo. Dimensões, posição, rotação XYZ, cor, material e colisão são confirmados no DataModel pelo Lune.
- **Persistência.** Uma gravação insere uma revisão imutável e avança o ponteiro de projeto em uma transação. Restaurar insere uma revisão nova. Escritas baseadas em revisão antiga recebem 409. Uma compilação referencia a revisão exata da cena.
- **Execução.** O worker reivindica uma tarefa atomicamente e cria um diretório por UUID. O pipeline usa scripts Luau fixos provenientes do template versionado, gera o projeto Rojo, executa três ferramentas verificadas, valida a serialização e registra saída e SHA-256. O download só é liberado ao concluir. Um worker interrompido deixa um lease que expira. Uma nova tentativa pode ser solicitada a partir da mesma revisão.
- **Autenticação.** Contas são provisionadas por CLI. Sessões são curtas, revogáveis e vinculadas ao proprietário do projeto. Cada recurso é consultado com verificação de propriedade.
- **Integrações.** O operador de staging usa um processo distinto para as credenciais Roblox. A API web não disponibiliza publicação, execução arbitrária ou cookies Roblox. Codex ou outro agente externo pode trabalhar no ZIP exportado. O agente OpenAI na CLI ou API só envia cena e briefing mediante consentimento explícito. A API registra cota, revisão de origem, estado e uso de tokens. A proposta contém até 16 adições geométricas e a cena só avança após revisão e salvamento.

## Evolução

Uma instalação com várias réplicas requer PostgreSQL, workers com leases renováveis e armazenamento de objetos. Os artefatos preservam o snapshot compilado e seu hash. A exportação de uma revisão usa a cena histórica e os scripts do template atualmente instalado. Antes de alterar a biblioteca de templates, a evolução deve fixar o hash de suas fontes também no banco. O schema só aceita a versão 1.0. A introdução de um schema novo deve incluir uma migração com round trip para as propriedades suportadas.
