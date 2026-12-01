# Progresso em 30/11/2026

## Atualização de 01/12/2026 · Publicação privada do Conclave

- A pedido do operador, a build V3 foi publicada pelo Studio 0.748.0.7481526 como uma experiência nova para teste, com telefone habilitado e compartilhamento de dados para treino de IA desativado na criação. O Studio confirmou acesso restrito ao criador e aos colaboradores.
- Mesh/Image APIs foram habilitadas apenas nessa experiência. A opção permaneceu ativa ao reabrir as configurações após salvar. O serviço oficial do Roblox confirmou o vínculo do place `111765164413992` com o universo `10780242018`. A execução em celular físico ainda está pendente. [Link para o teste privado](https://www.roblox.com/games/111765164413992).

## Atualização de 01/12/2026 · Vendaval V3 Conclave

- A V2 foi preservada no tag Git `vendaval-v2`, no projeto anterior do painel e em um RBXL de recuperação com SHA-256 verificado. A auditoria atribuiu os saltos a reposicionamentos deliberados pelos portais e poderes, além da leitura do CFrame replicado pela câmera. O novo template tem simulação fixa, renderização interpolada e circuito de duas voltas.
- O HEAD público do SkyRally examinado foi `4e1a95797d6f7a207ec57c901d6961643252fec9`. Quatro módulos MIT, dois rigs de Waku Worldwide, dois modelos de cenário, nove ícones e oito gravações CC BY 4.0 foram reutilizados ou preparados. European Dragon de Regina Cachoa completa o trio de montarias. Os avisos de crédito e o manifesto de origem acompanham o projeto.
- Rojo 7.7.1, Lune 0.11.2, Luau 0.748 e Node 24.22.3 validaram 433 objetos em RBXL e RBXLX. Na simulação, o percurso de 20 passagens terminou em 53,95 s e o ensaio verificou pouso, recuperação sem salto de posição e varredura de colisão. O download autenticado pelo worker retornou HTTP 200 com o mesmo SHA-256 do demo.
- Passaram `npm run check`, `npm test` (7 testes), `npm run build`, `npm run demo` e `npm run test:browser` no Edge. O teste de navegador criou e compilou os templates V2 e V3 pela fila. O build web manteve os avisos de tamanho de chunk e das diretivas do Lucide.
- Roblox Studio 0.748.0.7481526 executou o RBXL `c9aee3626d08adfadcc68aa41e261d8db38c3412473f69a4031b5557e6b0e243` com dois clientes. Os dois confirmaram três modelos PBR no santuário, movimento dos ossos em voo, 20 passagens, recebimento de eventos de habilidade, resultados, fichas e retorno. A captura do circuito foi gravada durante esse teste. A rodada anterior expôs um erro no tempo de disparo do teste, corrigido fazendo o harness aguardar a largada do servidor.
- Restam revisão humana de controle, conforto de câmera, direção de arte, animações dedicadas, equilíbrio das nove habilidades e teste em celular físico. O áudio completo, o DataStore remoto, a classificação global, as vendas e o teste em experiência privada dependem de staging autorizado. [Auditoria, recursos e instruções](docs/VENDAVAL-V3.md).

## Atualização de 01/12/2026 · Cenários e dragões com assets licenciados

- Dois dragões animados de Quaternius e cinco modelos de cenário de Kenney em CC0 foram reaproveitados. A câmera usa Spring do NevermoreEngine, sob licença MIT. O conversor gera a geometria para o editor e o Studio, e o pacote Rojo preserva os créditos, as licenças e os modelos de origem. [Créditos](third-party/vendaval/README.md).
- A pista passou de 182 para 400 objetos, com fortaleza, cristais, cascatas, ilha oca e templo. O portal atual e o próximo recebem destaque durante o voo. A revisão 2 foi salva no painel local. O worker compilou o RBXL e o download autenticado retornou HTTP 200 e o mesmo SHA-256 do RBXL do demo.
- Em Windows com Node 24.22.3, passaram `npm run check`, `npm test` (7 testes), `npm run test:browser` (Edge) e `npm run demo`. Rojo 7.7.1, Lune 0.11.2 e Luau 0.748 verificaram 400 objetos em RBXL e RBXLX e completaram as três rotas. Roblox Studio 0.748.0.7481526 confirmou malhas no estábulo, no cenário e em voo e concluiu uma ranqueada local com dois clientes. A renderização publicada com Mesh/Image APIs, o DataStore real e os passes permanecem pendentes de staging autorizado.

## Atualização de 01/12/2026 · Dragões do Vendaval

- Novo template com corrida aérea, treino, ranqueada no mesmo servidor, três montarias personalizáveis, economia de fichas e configuração de passes individuais e em kit. Os passes estão desativados na build entregue.
- Rojo 7.7.1, Lune 0.11.2 e Luau 0.748 verificaram 182 objetos em RBXL e RBXLX. As simulações completaram as três rotas de oito portais e verificaram regras de recarga, posse, recompensas e rating. Edge validou a criação do template e compilação pela fila.
- Depois da autenticação do Roblox Studio, o harness construiu as três montarias no motor e concluiu uma prova local com dois clientes, conferindo a classificação. A build RBXL também foi criada e baixada pelo dashboard ativo. DataStore real, compras em Robux e testes em aparelhos móveis físicos permanecem pendentes. Consulte [o guia do jogo](docs/VENDAVAL.md).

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
- SQLite em volume único substitui PostgreSQL durante a primeira implantação. O agente OpenAI integrado fica desativado por padrão.

## Reproduzir

`npm run tools:install` · `npm run check` · `npm test` · `npm run build` · `npm run test:browser` · `npm run demo`.
