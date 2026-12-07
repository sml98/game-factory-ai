---
name: roblox-smoke-test
description: Procedimento de smoke test local para Vendaval V3 no Roblox Studio e preparação de build sem sobrescrever places publicados nem marcar Android físico sem teste real.
---

# Roblox Smoke Test — Vendaval V3

1. **Regra de Segurança (Cópia Local)**
   - Antes de editar, crie um checkpoint recuperável em `.factory/recovery/` com hashes SHA-256.
   - Nunca execute scripts temporários, `save_place` ou testes destrutivos no place em nuvem (`85140471911624`). Use uma cópia local descartável (`.factory/demo/vendaval-v3/Vendaval-V3-Local-Test.rbxl`).

2. **Portão Automatizado (Studio fechado ou sem carga dupla em 7,71 GB RAM)**
   - `npm run check` (`tsc --noEmit`)
   - `npm test` (suíte Node)
   - `npm run demo` (Rojo + Luau + `inspect-place.luau` + `tests/vendaval-v3.luau`)
   - `.tools/lune.exe run tests/island-transit.luau .factory/demo/vendaval-v3/source/scene.json`

3. **Validação no Studio Local**
   - **Play Solo:** verificar console sem erros Luau, testar embarque/passeio/retorno em `IslandTransit` **sem pet e sem montaria**, testar toque duplicado, recuperação após `Humanoid.Health = 0`, bloqueio durante corrida, caminhada até o mirante e corrida completa pelas 20 passagens.
   - **Antes/Depois visual:** capturar visão do piloto nos trechos escuros usando coordenadas idênticas de câmera e inspecionar os arquivos antes de reportar.
   - **2 clientes e toque:** rodar `StudioTestService:ExecuteMultiplayerTestAsync(2, ...)` apenas na cópia local descartável e testar fluxo touch no Device Emulator quando disponível.

4. **Honestidade de Aceite**
   - Nunca trate Play Solo no PC ou emulador como aprovação em celular Android físico. Registre expressamente o teste físico em Android como pendente até ser executado pelo operador.
