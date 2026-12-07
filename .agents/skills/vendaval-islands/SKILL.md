---
name: vendaval-islands
description: Checklist curto para criar ou expandir ilhas, cais, trilhas e trânsito entre ilhas no Vendaval V3 Conclave sem invadir a pista de corrida nem alterar Lighting global.
---

# Vendaval Islands — Diretrizes do Projeto

1. **Orçamento e Schema (`packages/scene-schema/scene.ts`)**
   - Mantenha `FactoryScene` dentro do teto de **600 objetos** e respeite os nomes de pais/grupos únicos.
   - Use apenas materiais suportados pelo schema (`SmoothPlastic`, `Grass`, `Concrete`, `Wood`, `Neon`, `Slate`, `Sand`, `Glass`).
   - Reaproveite assets já embutidos (`conclave-island`, `tower`, `roof`, `rocks`, `conclave-arch`, `pine`) e gere detalhes repetitivos de lanternas, cristais e placas em `World.client.luau` (`V3ClientWorld`) com `CanCollide = false`.

2. **Separação da Rota de Corrida (`IslandTransit`)**
   - Antes de adicionar cais, passarela, torre ou linha suspensa, valide em `tests/island-transit.luau` que não há cruzamento XZ com `V3Start`, `V3Gate01..10`, `V3Short*` ou `V3Touchdown` e que a folga 3D do envelope completo (cabine + torres + plataformas) é `>= 110` studs.
   - Nunca altere `V3Gate*`, `V3Short*`, `V3Pad*`, `Flight.luau` ou `Course.luau` ao decorar o mapa.

3. **Iluminação Local nos Trechos Escuros**
   - Preserve o `Lighting` global do crepúsculo em `engine/compiler/rojo.ts`.
   - Para paredões, túneis e desfiladeiros escuros, posicione marcadores `V3RouteBeacon_*` (`CanCollide = false`, `Transparency = 1`) **fora do vão dos portais** com `PointLight` local e partículas discretas no cliente.

4. **Trânsito e Recuperação Segura**
   - Valide embarque autoritativamente no servidor (`IslandTransit.canBoard`), bloqueie durante corridas (`riders[player]`), ignore toques duplicados (`BOARD_COOLDOWN`) e garanta `safeExitCFrame` em chegada, `Humanoid.Died`, `CharacterRemoving` e `PlayerRemoving`.
