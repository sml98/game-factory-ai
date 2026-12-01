# Plano técnico

| Fase | Estado | Escopo e próxima validação |
| --- | --- | --- |
| 0 · Auditoria | Revisão inicial executada | 19 fontes fixadas. Apenas Rojo escolhido para integração imediata. Candidatos restantes dependem de licença e de testes específicos. |
| 1 · Motor | Executado em Windows | Gerar cena, compilar RBXL/RBXLX, desserializar e verificar propriedades. Repetir via CI Linux antes de hospedar. |
| 2 · Dados e biblioteca | Base funcional | SQLite, revisões, dois templates originais, importação JSON e exportação ZIP. Adicionar catálogo de componentes e conversores após sandbox e rastreio de direitos. |
| 3 · Dashboard | Fluxo funcional | Login, visões de projetos, builds, testes, biblioteca e integração. Adicionar telemetria de tarefas, consumo e custos medidos. |
| 4 · Editor | Fluxo funcional | Primitivas, câmera, múltipla seleção, grupos, gizmos e propriedades. Adicionar edição de assets referenciados e iluminação por cena. |
| 5 · Agentes | Base funcional | Agente externo com ciclo de exportação e importação. Propostas geométricas OpenAI via dashboard e CLI, com histórico e revisão. Adicionar orquestração persistente, streaming, seleção de skills, provedores e autocorreção limitada após revisão da sandbox. |
| 6 · Publicação | Transporte implementado | Configurar credencial de staging, confirmar privacidade, publicar RBXL, verificar versão e executar Luau remoto. Testar reenvio de um build anterior como rollback. |
| 7 · Jogo | Artefatos iniciais verificados | Validar experiência real no Roblox, multiplayer, DataStore, mobile e feedback humano. Ajustar progressão, arte e monetização opcional após essa etapa. |
| 8 · Escala | Planejada | PostgreSQL, armazenamento de objetos, orquestração de workers, analytics e bibliotecas por gênero. |

## Critérios para chamar de MVP em nuvem

Além dos testes locais, execute o workflow Linux e verifique o Compose com armazenamento persistente em um host autorizado. Com staging privado e credenciais, registre o ID da publicação, o número da versão, a saída da execução Luau e um link para testadores. Conduza uma sessão humana no jogo para verificar interação, progressão, física, HUD e salvamento. Mantenha publicação pública separada até aprovação.
