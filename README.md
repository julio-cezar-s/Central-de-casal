# Central de Casal

Aplicação web para acompanhamento compartilhado do ciclo, saúde e bem-estar, intimidade e atividades do casal.

## Tecnologias

- HTML5, CSS3 e JavaScript Vanilla.
- Supabase JavaScript v2 para autenticação, banco de dados e operações no servidor.
- Web Crypto API para criptografia no dispositivo.
- IndexedDB para armazenamento seguro local; `localStorage` continua presente para compatibilidade e metadados não secretos.
- Cloudflare Turnstile para proteção contra automação na criação de novas identidades.

## Estrutura do projeto

- `index.html`: ponto de entrada e carregamento ordenado dos módulos.
- `css/base/`, `css/components/` e `css/pages/`: estilos organizados por responsabilidade.
- `js/core/`: constantes e configuração central.
- `js/utils/`: funções utilitárias e acesso ao DOM.
- `js/services/`: persistência, estado, criptografia, cofre, sincronização segura, Supabase, notificações, lembretes, feedback, diagnóstico, tema e ciclo de vida.
- `js/features/`: funcionalidades separadas por área, como onboarding, ciclo, calendário, casal, bem-estar, intimidade, privacidade e configurações.
- `js/script.js`: controlador principal da aplicação e integração dos módulos.
- `supabase/migrations/`: migrations versionadas do banco de dados.
- `supabase/functions/`: Edge Functions executadas no servidor.
- `tests/`: testes automatizados de criptografia, armazenamento, sincronização e regras de segurança.
- `.github/workflows/`: automações de validação e testes contínuos.
- `docs/security/`: decisões, desenhos técnicos e etapas da arquitetura de segurança.

## Estado funcional

A aplicação possui recursos de acompanhamento do ciclo, calendário, datas especiais, agenda, recados, ideias, bem-estar, humor, intimidade, modo discreto, lembretes e configurações.

A conexão Supabase e os fluxos de convite do casal estão integrados. A interface permite gerar e compartilhar QR Code, código e link, solicitar entrada e administrar pedidos. A Edge Function `couple-invites` valida a identidade autenticada e executa operações privilegiadas no servidor.

O fluxo de convite ainda precisa de validação manual entre dois aparelhos. A sincronização dos registros compartilhados permanece desativada enquanto a implementação de criptografia ponta a ponta não estiver concluída e validada.

## Segurança e proteção de dados

### Medidas implantadas

- RLS habilitado nas tabelas públicas do banco, com políticas de acesso baseadas na associação ativa ao casal.
- Operações privilegiadas de convite executadas pela Edge Function, sem expor a chave administrativa no navegador.
- Tokens e códigos de convite armazenados como hashes.
- Limite de tentativas de entrada e limite atômico de criação de convites por identidade.
- Cloudflare Turnstile integrado à criação de novas identidades anônimas do Supabase Auth.
- Cofre criptográfico local com AES-GCM-256 e derivação de chave por PBKDF2-SHA-256.
- Chaves privadas de identidade protegidas no dispositivo; o banco armazena envelopes criptografados e chaves públicas para o fluxo de troca.
- Backup remoto do cofre projetado para armazenar apenas envelopes e identidade privada cifrada, condicionado à autenticação Google e à associação ativa.

### Armazenamento local e migração

O aplicativo possui um fluxo de inicialização protegido pelo desbloqueio do cofre. No modo seguro, o estado é persistido cifrado no IndexedDB. A migração dos dados antigos foi preparada para preservar as cópias legadas até que o usuário valide manualmente os dados recuperados.

**Não apague manualmente os dados do navegador nem desinstale o aplicativo durante a validação do cofre ou da migração.** Cópias antigas em texto aberto ainda podem existir no armazenamento local enquanto a validação e a limpeza controlada não forem concluídas.

### Criptografia ponta a ponta: em desenvolvimento

A implementação está sendo construída em etapas e ainda não está ativada para a sincronização real. Já existem módulos e testes isolados para:

- Criptografia AES-GCM-256 e envelopes de chave protegidos por senha e código de recuperação.
- Identidade criptográfica ECDH P-256 e derivação de chaves com HKDF-SHA-256.
- Cofre pessoal e serviços de backup/restauração criptografados.
- Preparação de registros compartilhados cifrados e estado de sincronização protegido.
- Modelos de rotação de épocas criptográficas, saída e reentrada de membros e controle de acesso por época.

As migrations de validação de registros cifrados, migração dos registros legados, épocas criptográficas, integração com saída/reentrada e políticas de leitura por época permanecem **rascunhos/testes isolados**. Não foram aplicadas ao banco de produção.

Os títulos e perguntas dos quizzes, assim como as respostas, ainda exigem a conclusão da arquitetura de criptografia e dos fluxos atômicos de compartilhamento/revogação. Não considere esses conteúdos protegidos por criptografia ponta a ponta no servidor neste estágio.

## Testes e validação

O repositório possui workflows automatizados para testar os módulos criptográficos, armazenamento seguro, troca de chaves, migração de registros e modelos SQL em PostgreSQL descartável.

A aprovação de um workflow confirma somente os cenários cobertos naquele ambiente de teste. Ela não substitui:
- teste manual no navegador e em aparelhos reais;
- teste de pareamento entre os dois participantes;
- validação de backup e recuperação em uma instalação separada;
- auditoria final das migrations e do fluxo completo de sincronização.

A sincronização permanece bloqueada no modo seguro até que a integração ponta a ponta esteja completa e validada.

## Banco de dados

O Supabase de produção contém a fundação do casal, convites, solicitações, limites de tentativas, registros compartilhados e trilha de auditoria. As tabelas sensíveis possuem RLS e permissões específicas.

A migration de armazenamento de chaves públicas e envelopes criptografados de identidade foi aplicada ao projeto de produção. A migration de limite de criação de convites também foi aplicada. As demais mudanças de épocas criptográficas, migração cifrada de registros e criptografia dos quizzes continuam em desenvolvimento e não devem ser aplicadas manualmente.

## Como executar

Abra `index.html` em um navegador ou publique a aplicação em hospedagem estática. A conexão com Supabase e o Turnstile exigem internet e HTTPS. Para testar a aplicação, utilize o ambiente de produção com cautela e não use dados fictícios junto aos dados pessoais reais.

## Cuidados com os dados

- Os dados locais pertencem ao dispositivo e podem ser perdidos se os dados do navegador forem apagados ou se o aplicativo for desinstalado.
- Mantenha o código de recuperação do cofre em local seguro e separado do aparelho.
- Nunca compartilhe senha mestra, código de recuperação ou chaves secretas.
- Não remova cópias legadas do armazenamento antes de confirmar que o cofre e os dados foram recuperados corretamente.
- Não considere a sincronização criptografada pronta enquanto o bloqueio de segurança permanecer ativo.
