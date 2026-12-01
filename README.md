# Game Factory AI

Estúdio web para criar e editar cenas Roblox, versioná-las e gerar arquivos reais com Rojo. O primeiro template jogável é **Animal Evolution City**, com praça, treinamento, compra de acessórios com moeda do jogo e jardim desbloqueável. A validação atual está registrada em [PROGRESS.md](PROGRESS.md).

O template [**Dragões do Vendaval**](docs/VENDAVAL.md) inclui voo, treino, ranqueada, estábulo e loja. O comando `demo` coloca seus artefatos em `.factory/demo/vendaval/`.

## Rodar no Windows

Use Node.js 24.22.3 x64 e npm. Se o npm não estiver no PATH, use a instalação do Node que inclui `npm.cmd`. As ferramentas Roblox são baixadas de releases fixadas e verificadas por SHA-256.

```powershell
npm.cmd ci --ignore-scripts
npm.cmd run tools:install
npm.cmd run build

$env:FACTORY_SETUP_PASSWORD = Read-Host -MaskInput 'Senha do estúdio, mínimo 12 caracteres'
npm.cmd run user -- operador
Remove-Item Env:FACTORY_SETUP_PASSWORD
```

Execute `npm.cmd start` em um terminal e `npm.cmd run worker` em outro. Abra [o estúdio local](http://127.0.0.1:4173) e entre com a conta criada. Crie um projeto, edite e salve a cena, abra **Compilação** e escolha RBXL ou RBXLX. O resultado mostra log, ID, hash e botão de download. O Game Studio oferece exportação Rojo em ZIP e restauração de versões. Alterações no editor só viram uma revisão ao salvar.

O app usa `.factory/` por padrão. Configure `FACTORY_DATA` no ambiente dos dois processos para usar outro diretório. Use `.env.example` como referência. A gravação de senha por CLI também pode rotacionar uma conta existente. Para desenvolvimento com Vite, rode `npm run dev` e configure a API com `FACTORY_ORIGIN=http://127.0.0.1:5173`, mantendo a porta da API em 4173.

## Rodar em um host Linux com Compose

```sh
docker compose build api
read -rs FACTORY_SETUP_PASSWORD
export FACTORY_SETUP_PASSWORD
docker compose run --rm -e FACTORY_SETUP_PASSWORD api node scripts/user.ts operador
unset FACTORY_SETUP_PASSWORD
docker compose up -d
```

O worker usa volume persistente e rede desabilitada. Conecte a porta local a um proxy reverso com TLS para servir usuários remotos e configure `FACTORY_ORIGIN` com o domínio HTTPS. Docker e GitHub Actions estão preparados no repositório e aguardam execução em Linux. O workflow de CI é manual e gera os artefatos sem publicar no Roblox.

## Criar artefatos e verificar

```sh
npm run check
npm test
npm run build
npx --no-install playwright install chromium
npm run test:browser
npm run demo
```

No Windows, o teste pode usar Edge já instalado com `FACTORY_TEST_BROWSER` apontado para o executável. O comando `demo` grava `game.rbxl`, `game.rbxlx`, `project.zip` e `verification.json` em `.factory/demo/`. O ZIP contém os scripts Luau, a cena JSON e o projeto Rojo prontos para compilar de novo. A pré-visualização do estúdio usa Three.js. O Lune verifica os artefatos serializados e a lógica de economia. Playtest visual, rede e DataStore Roblox requerem o motor do Roblox.

## Publicar e testar em staging privado

1. Disponibilize uma experiência **privada**, separada de produção. Use a interface oficial para criar a experiência inicial se ainda não houver uma. A revisão da referência estável não encontrou uma operação de criação de universo adequada à estratégia de chave usada aqui.
2. No ambiente da CLI, defina `ROBLOX_UNIVERSE_ID`, `ROBLOX_PLACE_ID` (place inicial) e `ROBLOX_API_KEY`. Use uma chave de usuário restrita ao universo de staging, com `universe:publish` e, para Luau, `universe.place.luau-execution-session:write` e `universe.place.luau-execution-session:read`. A permissão efetiva é confirmada pelo retorno do Roblox.
3. Execute a verificação de destino, publique uma build RBXL validada e teste a versão retornada. Obtenha o ID da build abrindo **Log** na página **Compilação**.

```sh
npm run publish:staging -- verify
npm run publish:staging -- publish <build-id> --approve-place <place-id>
npm run publish:staging -- test <versao> animal
```

Para projeto de cena inicial use `blank` no teste. A publicação confirma o número de versão e fornece o link para usuários autorizados no universo. Se uma consulta exceder o tempo, use `publication <operation>` ou `result <versao> <tarefa>` com os identificadores emitidos para consultar novamente. Se o envio perder conexão antes de retornar um identificador, confira a versão no Creator Dashboard antes de reenviar. Para rollback em staging, publique novamente o RBXL conhecido de uma build anterior. Esta instalação não altera visibilidade. [Publicação oficial](https://create.roblox.com/docs/cloud/guides/usage-place-publishing) · [Luau Execution](https://create.roblox.com/docs/cloud/reference/features/luau-execution).

## Fluxos com agentes

Para o **agente externo**, exporte o ZIP, revise mudanças em Git e importe a cena JSON no Game Studio. Enquanto a importação de código Luau externo estiver pendente, as alterações nos scripts exportados devem ser compiladas e revisadas no repositório externo. O worker web ainda usa scripts dos templates instalados.

Para uma proposta geométrica pela OpenAI, configure `OPENAI_API_KEY` e `FACTORY_OPENAI_MODEL` no ambiente da CLI. Execute somente com autorização para usar a API e compartilhar a cena fornecida com o provedor.

```sh
npm run agent:draft -- scene.json proposta.json "Adicione uma área de descanso à praça" --approve-api-use
```

A CLI propõe até 16 peças, registra os tokens retornados e grava um arquivo novo. Importe a proposta no estúdio, revise e salve para aplicar.

Para habilitar a mesma operação na página **Agentes**, o operador deve fornecer `OPENAI_API_KEY`, `FACTORY_OPENAI_MODEL` e um número inteiro positivo em `FACTORY_AGENT_MONTHLY_CALLS` ao processo da API. A cota é compartilhada entre contas e conta tentativas pelo mês UTC. Cada envio requer consentimento no formulário. O histórico mostra os tokens retornados e permite revisar a proposta no editor antes de salvar. O valor da chave permanece no servidor.

[Arquitetura](docs/ARCHITECTURE.md) · [Auditoria dos repositórios](docs/REPOSITORY_AUDIT.md) · [Segurança](docs/SECURITY_AUDIT.md) · [Custos](docs/COSTS.md) · [Plano](docs/IMPLEMENTATION_PLAN.md) · [Licenças](THIRD_PARTY_NOTICES.md).
