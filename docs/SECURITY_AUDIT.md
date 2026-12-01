# Auditoria de segurança

## Controles implementados e verificados

- Parâmetros SQLite vinculados. Projetos, revisões, ZIPs e artefatos são autorizados por proprietário. O teste do navegador verificou resposta 404 de uma segunda conta usando o ID de um projeto de outra conta.
- Senhas salgadas com scrypt. Tokens aleatórios guardados no SQLite como hashes. Cookies HttpOnly, SameSite=Strict, expiração de 12 horas e Secure em HTTPS. Rotacionar a senha invalida as sessões.
- Escritas com verificação de Origin. Limites de login por IP e conta. A API limita requisições por usuário e entradas JSON a 512 KiB. O login agrupa por IP de conexão quando há proxy.
- Tipos da cena validados, com limites de tamanho, nomes, números, hierarquia e referências. Chaves de nó Rojo são nomes de instância, sem controle de caminhos, propriedades reservadas ou diretórios. Arquivos estáticos e downloads usam rotas e nomes definidos.
- Executáveis são chamados com argumentos em vetor, shell desabilitado, timeout e ambiente reduzido. A janela de build contém apenas arquivos de dados e scripts do template. O perfil Compose proposto desativa rede no worker, restringe escrita ao volume e impõe limites de recursos. Verificação em Docker pendente.
- A CLI Roblox recusa visibilidade pública e place incompatível, não segue redirecionamentos HTTP e valida cada caminho de operação. O teste de contrato verificou a recusa antes de qualquer mutação. A checagem de privacidade é feita imediatamente antes do envio. A administração do universo deve ficar restrita para evitar mudanças simultâneas de visibilidade.
- O jogo usa `ProximityPrompt.Triggered` com checagem de distância, humanoide e progresso no servidor. O cliente lê atributos para a interface. Compras de moeda interna atualizam o perfil por `UpdateAsync` e conferem inventário antes de cobrar novamente.
- `npm audit --omit=dev` reportou 0 vulnerabilidades no momento da consulta. Isso cobre avisos registrados para dependências npm de produção. A avaliação dos binários upstream e dos repositórios de referência foi direcionada ao uso previsto.

## Limites operacionais

Conta provisionada por operador, sem recuperação self-service, MFA ou SSO. Rate limiting é local ao processo. O processo worker confia nos binários fixados e nos templates mantidos pelo operador. Seu volume é compartilhado com a API para simplificar a primeira instância. A segregação em produção multi-tenant requer armazenamento privado de objetos, identidade por serviço, sandbox efêmera para cada build e limites globais. Importação de scripts, arquivos Roblox/3D externos e acesso a terminais ficam pendentes até esse isolamento.

Nenhum fluxo de Robux está ativo. Antes de habilitar compras, testar processamento idempotente durável com produto e `PurchaseId` autorizados, falha de persistência, entrega tardia e concorrência de servidores. O comportamento do serviço Roblox em situações reais ainda exige staging.

Para proteger a instância, mantenha o volume em armazenamento privado. Pare API e worker, copie o volume inteiro com permissões preservadas e valide a restauração em outro diretório antes de usar em produção. Use TLS no proxy para acesso remoto e mantenha as chaves Roblox e OpenAI no ambiente das CLIs correspondentes. Consulte [arquitetura](ARCHITECTURE.md) e [plano](IMPLEMENTATION_PLAN.md).
