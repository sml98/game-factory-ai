# Progresso em 30/11/2026

## Entregue e verificado

- Repositório Git local inicializado. Dezenove referências auditadas em commits fixos. Licenciamento, direitos conhecidos, limitações e achados documentados.
- Backend autenticado, isolamento de projetos, persistência SQLite, revisões, restauração, fila e worker independente. Dashboard funcional e editor Three.js com snapshots de cena.
- Dois templates originais. Animal Evolution City foi gerado e compilado em RBXL e RBXLX. O Lune abriu ambos e comparou classes, hierarquia, transformações, dimensões, materiais, cor, física e transparência de 49 objetos. O ZIP Rojo e os artefatos ficam em `.factory/demo/`, junto do manifesto com hashes, tamanhos e logs.
- Economia validada em Lune com treinamento, desbloqueio, inventário, restauração lógica e compra repetida com moeda interna. A camada DataStore no motor Roblox permanece sem validação remota.
- Seis testes automatizados de schema, persistência, compilação e contratos. Teste de navegador em Edge real, com WebGL, verificou login, edição, persistência, build, logs, falha real, download, ZIP, restauração, isolamento de conta e viewport mobile.
- CLI Roblox implementada com verificação de privacidade, publicação assíncrona, polling e smoke test por versão. As respostas simuladas das suítes de contrato testam o adaptador e não configuram evidência de execução no Roblox.
- Agente geométrico opt-in via CLI e dashboard, com cota mensal de solicitações, aprovação por chamada, revisão manual e histórico. Teste do adaptador com transporte injetado. Nenhum uso pago do provedor.

## Pendências e limites

- Ausência de credenciais Roblox e de um universe/place privado autorizado. Publicação, Luau remoto, teste humano no Roblox e validação de DataStore real ainda pendentes.
- Docker e WSL indisponíveis neste Windows. Compose Linux e workflow GitHub preparados, ainda sem execução. Nenhum serviço em nuvem contratado ou publicado.
- Ainda faltam um catálogo rico de componentes auditados, importação Roblox/3D, migrations de schema, backend multi-instância, chat de agente com streaming e autocorreção, monetização em Robux, analytics e teste multiplayer. Consulte [o plano](docs/IMPLEMENTATION_PLAN.md).
- SQLite em volume único substitui PostgreSQL durante a primeira implantação. O agente OpenAI integrado fica desativado por padrão. Nenhum asset externo foi incorporado.

## Reproduzir

`npm run tools:install` · `npm run check` · `npm test` · `npm run build` · `npm run test:browser` · `npm run demo`.
