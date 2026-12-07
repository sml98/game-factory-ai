# Vendaval V3 · Conclave

Prévia privada local da reconstrução. A V2 continua recuperável pelo tag `vendaval-v2` no commit `5aab3de08bc15a800b62daa7e8ccda145b25ef04`, pelo projeto V2 do painel e pelo RBXL em `.factory/recovery/vendaval-v2/vendaval-v2.rbxl`. A cópia tem SHA-256 `3225242c2c1088491b4b8c80527083c4dcac93c06938434209d1047bf9e12952`. A V3 usa o template `vendaval-v3` e os arquivos da V2 podem ser compilados separadamente.

## Teste local

Abra `.factory/demo/vendaval-v3/game.rbxl` no Roblox Studio e pressione **F5**. Use os personagens, portais e dragões de exposição com **E** ou toque no prompt. **Montarias** abre a coleção, **Aparência** permite equipar skins, selas e o lenço do piloto, e **Poderes** lista efeitos, energia e recargas. **Treinar** monta o piloto no terraço e aguarda o comando de decolagem. Para a ranqueada, inicie **Servidor e Clientes** com dois clientes e entre na fila em ambos.

| Ação | Teclado, mouse e controle | Celular |
|---|---|---|
| Virar, subir e mergulhar | A/D, W/S ou analógico esquerdo | Manche de voo |
| Acelerar e desacelerar | R/F ou RT/LT | Segurar Acelerar ou Desacelerar |
| Mover a câmera | Arrastar com o botão direito | Deslizar no lado direito |
| Planar | Shift ou LB | Botão Planar |
| Frear | Ctrl | Botão Frear |
| Boost e habilidades | Espaço e 1/2/3 ou A e X/Y/B do controle | Tocar no HUD |

O treino usa direção manual. Na ranqueada, o auxílio de direção orienta a montaria em direção ao portal quando o piloto solta o controle. O percurso principal passa por cinco paisagens marcantes. As rotas verdes são estreitas e dão impulso. O santuário tem baias com demonstrações elementais, uma oficina, o Salão dos Elementos e bancos na Varanda das Lanternas. A varanda usa o chat de proximidade nativo para jogadores elegíveis quando a voz da experiência está habilitada. [Chat de voz do Roblox](https://create.roblox.com/docs/chat/voice-chat).

## Auditoria da V2

| Evidência no código da V2 | Consequência e ação na V3 |
|---|---|
| `shared/Flight.luau` sempre reduz Z e move X/Y como eixos isolados. Um erro de portal escreve X, Y e Z no mesmo passo. Nuvem e vendaval também escrevem diretamente a posição. | A regra induzia trilho rígido e mudanças de posição perceptíveis. A V3 integra yaw, pitch, roll, velocidade e energia a 60 Hz. Uma perda de portal inicia uma curva de recuperação. |
| `server/Vendaval.server.luau` ancora a raiz do avatar e chama `PivotTo` a cada Heartbeat. `Dragon.pose` reescreve o CFrame de cada peça ancorada. A V2 não atribui network ownership de uma montagem física ao piloto. | Não foi encontrado conflito concorrente com `LinearVelocity` ou `AlignOrientation` na V2. A câmera e a camada visual consumiam a mesma raiz replicada por saltos. A V3 centraliza a simulação no servidor e renderiza separadamente, com previsão local e interpolação datada dos demais pilotos. |
| `Visualization.client.luau` usa `root.CFrame` direto. `Hangar.client.luau` reinicia as molas se a diferença passa de 67 studs. | Um atraso de replicação ou um reset de posição pode alcançar a câmera. A V3 usa câmera independente com horizonte nivelado, amortecimento de posição e alvo e correção gradual da previsão. |
| `VendorVisuals.luau` troca o quadro de vértices em até 13 Hz e usa uma única sequência de voo. O modelo tem cor por face e material SmoothPlastic. | A V3 usa os ossos, pesos, UV e mapas reais das fontes. As transições misturam poses. Os mapas de roughness receberam um piso para reduzir o brilho. As três espécies têm silhuetas diferentes. |
| O controlador só validava as aberturas do portal. As artes decorativas não eram obstáculos de voo. | A V3 testa segmentos orientados nos portais e varre a esfera do piloto contra colisores ancorados da pista. |

## Recursos reaproveitados

O SkyRally foi auditado no HEAD `4e1a95797d6f7a207ec57c901d6961643252fec9`. Foram examinados arquivos de cliente e servidor, os planos das zonas, o projeto Rojo, os inventários de dependências, direitos e áudio, além de GLBs e imagens. O kit contém referências a assets hospedados na conta de origem e não fornece uma experiência pronta para outro criador. [Fonte fixada](https://github.com/retrospec13/skyrally-public/tree/4e1a95797d6f7a207ec57c901d6961643252fec9).

| Área | Decisão |
|---|---|
| Voo e rede | `FlightController`, `FlightServer`, `PlaneConfig` e `PlaneGuardRules` auditados. O SkyRally usa hull com posse física do cliente, constraints e um passo de simulação. Neste circuito, a validação e as posições ficam no servidor. `RacerStreamRules` foi reaproveitado para enviar e amostrar poses de adversários. |
| Corrida | `RaceManager`, `RaceInstance` e `RaceGroups` examinados. `RaceFlowRules.raceEndStep` controla a passagem para resultado e prazo dos retardatários. A grade, o circuito e as regras do Conclave foram escritos para esta versão. |
| Câmera e efeitos | `BoostRules` e `AirFxRules` do SkyRally fornecem curvas de FOV e envelopes de efeito. Spring do NevermoreEngine foi preservado da V2 para o amortecimento. |
| Mapas | `build/hub0/TrackData.luau`, `build/forest1/TrackData.luau`, `build/snow1/TrackData.luau` e planos correspondentes foram examinados. As malhas `stone_arch_v3` e `cavern_arch` foram incorporadas com cores amostradas da textura. O arranjo é original, com peças adicionais dos kits Kenney. |
| Interface, itens e progressão | `RaceUI`, `HudLayoutRules`, `ItemRules`, `ItemService` e `ProgressionRules` examinados. Os ícones ilustrados do SkyRally foram reaproveitados. A interface de fantasia, as nove habilidades, as recompensas, a coleção e os valores do Conclave foram implementados para esta versão. |
| Áudio | O pacote contém oito gravações CC BY 4.0 de SkyRally e três WAV originais. O jogo local tem integração de eventos e usa sons internos do Roblox para parte do feedback. As gravações de rugido, batida de asa e música precisam de IDs permitidos da experiência antes do teste publicado. |

## Seleção e integração 3D

| Montaria | Malha fonte e adaptação |
|---|---|
| **Ignivar · Fogo** | European Dragon, publicado por Regina Cachoa e creditado como Nonexistent 101 no arquivo da fonte. GLTF com 42.338 triângulos, 169 ossos, cinco clips e vários materiais. A versão de jogo preserva 169 ossos, mapas e olhos/dentes separados, com 16.000 triângulos e clips Fly, Walk e Idle Stand. [Publicação do modelo](https://sketchfab.com/3d-models/european-dragon-82f393a2e6c048ad80c171ce3b3a7b87). |
| **Nevárion · Gelo** | Cinderwing de Waku Worldwide, 15.939 triângulos, 16 ossos e textura original 4K. Adaptado com paleta de geada e roughness mais alto. Voo, planagem e rugido vieram do GLB recuperado. [Origem e rig](https://github.com/retrospec13/skyrally-public/blob/4e1a95797d6f7a207ec57c901d6961643252fec9/models/BOSS-SOURCES.json). |
| **Vorak · Relâmpago** | Void Dragon V3 de Waku Worldwide, 9.000 triângulos, 31 ossos e PBR original 1K. Mantém o rig novo e importa seus clips de voo, planagem, curvas, impulso e introdução. [Documentação do modelo](https://github.com/retrospec13/skyrally-public/blob/4e1a95797d6f7a207ec57c901d6961643252fec9/docs/MODEL-SOURCE-IMPORT.md). |

Os modelos foram renderizados para triagem fora do Roblox. Frosthorn tem asas de aparência emplumada, e seu GLB histórico diverge das curvas oficiais do jogo. Thunderwright é um veículo terrestre. Ashwing Drake Lite foi baixado gratuitamente e inspecionado em 3D. Seu contrato permite compilação dentro de um jogo final e veda redistribuição em templates ou pacotes de assets. A versão distribuída pela Game Factory usa recursos CC BY e CC0. Smooth-Fly foi inspecionado no commit `d1f0386caf3945865a6c3998eab37d8c5a97d639`. O snapshot traz um script que desliga colisões de avatares em todos os quadros e carece de licença. A amostra Battle Royale do Roblox serviu de referência documental sob licença limitada. [Ashwing Drake Lite](https://literock-studios.itch.io/ashwing-drake-lite) · [Smooth-Fly](https://github.com/dryvile/Smooth-Fly-Script/tree/d1f0386caf3945865a6c3998eab37d8c5a97d639) · [Roblox Battle Royale](https://create.roblox.com/docs/resources/battle-royale).

O conversor preserva normais, UV, material, bind pose e pesos e baixa a resolução dos principais mapas para 512 px para esta prévia. Em execução, os dados locais geram `MeshPart`, `Bone` e `SurfaceAppearance`. A geometria é convertida em conteúdo estático da sessão para liberar o orçamento de edição. Os mapas PBR continuam nas imagens em memória requeridas pela versão do Studio testada. As prévias e o jogo usam clones da geometria processada. Se o modelo falhar, a interface mostra a mensagem de indisponibilidade. [Roblox PBR](https://create.roblox.com/docs/art/modeling/surface-appearance) · [Conteúdo estático de sessão](https://devforum.roblox.com/t/full-release-introducing-createdatamodelcontent-convert-editable-mesh-and-image-data-into-static-content/4541898).

`npm run assets:vendaval-v3 -- --download` restaura as fontes fixadas em cache, valida tamanho e SHA-256 e reconstrói os recursos. `npm run demo` usa o resultado versionado. Os créditos e a lista exata de arquivos estão no ZIP. [Manifesto e atribuições](../third-party/vendaval-v3/README.md).

O Conclave tem uma cópia privada com telefone e **Allow Mesh / Image APIs** habilitados. A rodada anterior foi aberta e avaliada no Android pelo operador. A revisão de toque, monta e exposição requer um novo teste em aparelho físico. [Abrir o teste privado para celular](https://www.roblox.com/games/85140471911624).

A alternativa de importação nativa parte dos GLBs da fonte. Use **File → Import**, confira a escala, os ossos e os mapas e escolha o criador da experiência privada. Para uso persistente por outros jogadores, o criador precisa aceitar a criação das malhas e mapas sob a própria conta ou grupo e dar à experiência acesso a eles. Os IDs de assets hospedados pelo SkyRally têm permissões próprias. [Importador do Studio](https://create.roblox.com/docs/studio/importer).

## Limitações de aprovação

- Os estados de animação misturam poses das fontes. Parte das transições de decolagem, curva, mergulho e pouso usa adaptação a partir dos clips disponíveis. A prova nativa e a avaliação manual determinam se o visual e o controle são confortáveis. A QA no Roblox Studio é registrada separadamente da simulação Lune.
- A ranqueada é por servidor, as nove habilidades estão disponíveis no catálogo da espécie e as fichas compram acabamentos de sela. O painel de ranking exibe os resultados e o rating do próprio jogador. Classificação global, passes, economia competitiva com desbloqueios por habilidade e validação de DataStore em staging permanecem pendentes.
- Os controles de toque incluem direção, câmera, planagem, freio, impulso e habilidades. Validação em aparelhos físicos, latência de servidor externo, revisão de áudio, equilíbrio em partidas reais e revisão artística humana ainda são necessárias.

## Resultados dos testes

| Teste | Resultado observado |
|---|---|
| Rojo 7.7.1 e Luau 0.748 | Geraram e verificaram sintaxe e dados de dois formatos. O RBXL tem 5.183.640 bytes e SHA-256 `c9aee3626d08adfadcc68aa41e261d8db38c3412473f69a4031b5557e6b0e243`. |
| Lune 0.11.2 | Abriu RBXL e RBXLX, comparou 433 objetos da cena, simulou 20 cruzamentos, uma volta intermediária e a chegada em 53,95 s de prova. Conferiu direção do portal, limite de deslocamento, recuperação sem reposicionamento, impacto e energia. |
| Painel local | Projeto V3 separado, revisão 1, com compilação pelo worker e download HTTP 200. O download tem o mesmo SHA-256 do RBXL do demo. |
| Roblox Studio 0.748.0.7481526 | Dois clientes confirmaram três montarias com Bone e SurfaceAppearance no santuário. As duas montarias de corrida moveram 15 e 31 ossos durante a janela observada. Os clientes receberam habilidades, completaram os 20 cruzamentos, receberam 30 e 26 fichas, viram a classificação e voltaram ao santuário. |

A evidência de dois clientes usa o Roblox Studio local e o harness `tests/vendaval-v3-studio.luau`. A captura em `.factory/demo/vendaval-v3/evidencias/corrida-studio.jpg` foi tirada durante a segunda volta. O teste executou duas das nove habilidades nesse ambiente. A suavidade percebida, o equilíbrio das nove habilidades e o visual comercial seguem para avaliação manual.

Na revisão 3 do painel, o arquivo compilado tem 586 objetos e SHA-256 `73ea6051df83712e57620d76f083a046b3548074e2d34637420833ff9ff28349`. O ensaio atualizado verificou as três exposições animadas, a aplicação de skin e lenço, a largada manual, a desaceleração, a saída do treino e uma corrida completa com dois clientes. A captura `.factory/demo/vendaval-v3/evidencias/corrida-revisao-mobile-studio.jpg` registra a primeira volta. O toque e o chat de voz ainda precisam de avaliação em celular físico nesta revisão.

Na revisão final (`2026-12-02`, Fase 6), a **Cidadela das Correntes** passou a ter **504 objetos** com terraço sólido nivelado (`Y = 82.0`), vias/pátios colidíveis, 10 NPCs assentados via raycast, ZERO props flutuando, **3 pontes medievais caminháveis** (`Ponte do Berçário`, `Ponte das Asas` e `Ponte da Decolagem` até a pista de lançamento), **Ilha do Berçário** (`Berçário de Ovos` com adoção/incubação de ovos e pets dragão bebê/jovem) e **Ilha das Asas** (`Vitrine de Asas` com voo pessoal no santuário via duplo `Espaço` ou botão `Voar (Asas)`). A física de montaria foi travada diretamente no osso da coluna (`Models.Dragon.saddle()`) em `Models.luau`/`Rider.client.luau` sem conflito de `CFrame` no servidor, a origem do sopro em `mouth()` foi alinhada aos dentes/mandíbulas reais e a interface recebeu `ConclaveDock` retrátil no topo direito mais pílula customizada de `ProximityPrompt` no rodapé central. O RBXL final em `.factory/demo/vendaval-v3/game.rbxl` tem **5.282.000 bytes** e SHA-256 `4525259aa6a1cc824362609323b8450bb3e51f4dd1c37d97d1ec978819faf8ca` (`game.rbxlx` com **6.159.241 bytes** e SHA-256 `39e728af29fb19e2d9e0c6c6500d8e2d4dd1c76406ca2f5058ae748a84a93dcb`), aprovado em `npm run check`, `npm test` (7/7) e `npm run demo` (Lune 0.11.2, 52,72 s), e validado visualmente em Play Solo ao vivo via Roblox Studio MCP em `.factory/demo/vendaval-v3/Vendaval-V3-Live.rbxl` (`.factory/recovery/antigravity-checkpoint-20261201/mcp-captures-v4/v4-01`..`v4-08.jpg`).
