# Dragões do Vendaval

Corrida aérea com montarias entre ilhas flutuantes. A pista sai da Fortaleza do Ninho, passa por pilares de cristal e cascatas e atravessa as ruínas de uma ilha oca antes do templo da chegada. A cena JSON versionada contém o cenário com 400 objetos, oito portais e três rotas por etapa. A compilação valida o alinhamento e os limites dos portais.

## Jogar no Roblox Studio

1. Entre com sua conta Roblox e abra `.factory/demo/vendaval/game.rbxl` no Studio.
2. Pressione **F5** e escolha **Treinar agora** para a primeira corrida solo.
3. Use **A/D** para virar, **W** para subir, **S** para mergulhar e **Espaço** para ativar o poder. Há botões táteis no cliente e suporte ao direcional do controle.
4. Atravesse um dos três portais em cada etapa. Verde indica a rota central, violeta a corrente alta, âmbar a rota baixa com impulso. O tempo continua se você perder um portal e voltar à sua entrada.
5. Para testar a ranqueada no Studio, use **Servidor e Clientes** com dois clientes e entre na fila em ambos. As corridas ranqueadas suportam de 2 a 8 pessoas no mesmo servidor e usam pontuação por colocação relativa.

O estilo Serpentino, o Colosso e o Asa-Larga têm silhuetas distintas. Cada um guarda nome, personalidade, cores, escamas, chifres, asas, cauda, rastro, habilidade e poder. A coleção tem prévia 3D, e habilidades e poderes podem ser experimentados no treino antes da compra. O servidor determina física, progresso, recarga, pontuação, desbloqueios e recompensas.

## Modelos e câmera

Os dragões usam dois modelos animados de Quaternius, com formas e cores ajustadas para os três estilos. A pista usa torres, arcos e rochas dos kits de Kenney. A câmera de perseguição usa o módulo Spring do NevermoreEngine. `npm run assets:vendaval` reconstrói as malhas usadas pelo editor e pelo Studio a partir dos GLBs versionados. O ZIP Rojo inclui os arquivos originais e os avisos de licença. [Créditos e fontes fixadas](../third-party/vendaval/README.md).

Para exibir as malhas em uma experiência publicada, habilite Mesh/Image APIs na experiência de staging elegível. Se o cliente atingir o limite de memória para malhas editáveis, o jogo usa a geometria básica. [Requisitos de EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh).

## Progressão e Robux

Cada prova ranqueada concluída rende fichas. O vencedor recebe uma quantidade maior. Use as fichas para escolher um item ou kit. Um rasante bem executado na ranqueada libera o Rastro de Névoa, e o rating de 1.100 libera as Escamas de Tempestade. Pontos de rating são atribuídos pelo resultado da prova. Abandonar uma partida em andamento conta como DNF.

O jogo começa com habilidade e poder grátis. A loja permite desbloquear habilidades, poderes e cosméticos avulsos ou em kit. Itens conquistados e comprados usam o mesmo catálogo e podem ser equipados na ranqueada. O kit Obsidiana libera escamas, chifres, rastro e o Passo de Nuvem.

Para habilitar vendas, crie os passes na própria experiência publicada de um ambiente autorizado e configure o Universe ID e os IDs em [CommerceConfig.luau](../library/templates/vendaval/server/CommerceConfig.luau). Recompile para esse mesmo universo. O cliente consulta a disponibilidade e o preço apresentado ao jogador antes de abrir a compra oficial. O servidor só reconhece a posse após resposta do Roblox. Os IDs começam em zero e as vendas ficam desativadas. [Passes e preços no Roblox](https://create.roblox.com/docs/production/monetization/passes).

## Evidências e limites

- Na compilação, Lune valida o DataModel e simula as três rotas, recarga, regras de desbloqueio, equivalência dos poderes e rating. Os formatos RBXL e RBXLX, o ZIP Rojo e os logs são gerados por `npm run demo`.
- O teste de navegador cria o template, verifica a fortaleza no editor e chama o worker. No Studio, `tests/vendaval-studio.luau` construiu as três montarias, verificou as malhas do estábulo, do cenário e dos dragões em voo em dois clientes locais e conferiu a classificação da corrida. [CLI oficial do Studio](https://create.roblox.com/docs/studio/cli).
- Em Studio, a progressão dura a sessão e há nomes sugeridos. Para nomes livres, o servidor depende da filtragem do Roblox. O backend usa DataStore com lease de sessão em uma experiência publicada. A persistência real, os passes, os controles em aparelho físico e o multiplayer em servidores publicados dependem da validação em staging. [Filtro de textos do Roblox](https://create.roblox.com/docs/ui/text-filtering).
- A fila é por servidor. A primeira versão tem uma pista e ainda precisa de sessões com jogadores reais para ajustar os tempos das rotas, a câmera, a economia e a competitividade.
