# Custos

Nesta execução foram usados downloads públicos, ferramentas locais e testes em Windows. Nenhuma infraestrutura, assinatura, chamada de IA cobrada, publicação ou compra em Robux foi contratada ou executada.

| Recurso | Uso nesta entrega | Fonte de possível consumo futuro |
| --- | --- | --- |
| Rojo, Luau, Lune e dependências web | Build e execução local | CPU, armazenamento e transferência do host |
| GitHub Actions | Workflow manual criado no Git local | Minutos e armazenamento conforme plano e visibilidade do repositório |
| Roblox Open Cloud | Cliente revisado e contrato testado com transporte de teste | Operações sujeitas às permissões, limites e termos do Roblox. Recursos de Marketplace ou taxas exigem avaliação e aprovação próprias |
| Agente OpenAI | Adaptador opcional. Nenhuma chamada externa executada | Entrada e saída de cada chamada conforme o modelo configurado e o plano real da API |
| Host em nuvem | Docker Compose preparado, sem provedor contratado | Instância, disco persistente, backup, egress e TLS conforme provedor |

A CLI do agente tem uma chamada por execução, limite de tamanho de entrada, teto de 2.500 tokens de saída e devolve o uso informado pelo provedor. O dashboard desativa o agente por padrão, registra tokens por proposta e aplica uma cota de chamadas por mês UTC. Um limite monetário mensal e painel de preços ainda exigem integração de faturamento e política de orçamento. O workflow tem início manual e retenção de artefatos de cinco dias.

[Consumo do GitHub Actions](https://docs.github.com/en/billing/concepts/product-billing/github-actions) · [preços da API OpenAI](https://developers.openai.com/api/docs/pricing) · [permissões Roblox](https://create.roblox.com/docs/cloud/reference/scopes).
