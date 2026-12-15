# Central de Casal

Aplicação web para acompanhamento compartilhado do ciclo, saúde e bem-estar, intimidade e atividades do casal.

## Estrutura do projeto

- `index.html`: ponto de entrada da aplicação.
- `css/base/`, `css/components/` e `css/pages/`: estilos organizados por responsabilidade.
- `js/core/`: constantes e configuração central.
- `js/utils/`: funções utilitárias e acesso ao DOM.
- `js/services/`: persistência local, estado, notificações, lembretes, feedback, diagnóstico, tema, ciclo de vida e conexão Supabase.
- `js/features/onboarding/onboarding.js`: fluxo de boas-vindas, configuração inicial, validação e gravação dos dados do onboarding.
- `js/features/cycle/cycle-records.js`: eventos de registro de ocorrências do ciclo, edição e exclusão de registros e registro diário de pílula.
- `js/features/cycle/cycle-engine.js`: cálculos do ciclo, histórico, fases, previsões, variação, padrões dos registros e atualização da duração automática.
- `js/features/cycle/cycle-views.js`: apresentação da tela Hoje, ajustes, histórico dos ciclos, previsões, avisos, registros pessoais, diálogo de início e contagem de dias juntos.
- `js/features/calendar/calendar.js`: renderização e eventos do calendário, navegação mensal, seleção de dias, agenda de atividades e datas especiais.
- `js/features/couple/couple-notes.js`: modelos e exibição de recados, eventos de envio, visualização e exclusão; lista de ideias e eventos de adicionar, filtrar, concluir, excluir e agendar ideias.
- `js/features/wellbeing/suggestions.js`: sugestões de apoio e bem-estar a partir dos registros.
- `js/features/wellbeing/mood-patterns.js`: apresentação de sintomas e alertas, check-in de humor, histórico, padrões por fase do ciclo e análise da libido por fase.
- `js/features/wellbeing/partner-wellbeing.js`: telas de bem-estar do parceiro e histórico dos registros.
- `js/features/wellbeing/wellbeing-records.js`: eventos de seleção e gravação de sintomas, envio de alertas e confirmação de leitura dos registros.
- `js/features/intimacy/intimacy.js`: apresentação da área de intimidade, proteção visual por PIN e visões de libido de hoje e dos últimos sete dias.
- `js/features/privacy/discreet-mode.js`: apresentação do modo discreto e da tela neutra; estado e eventos permanecem no controlador.
- `js/features/settings/settings-view.js`: apresentação da área Opções, preferências, lembretes, contagem de dias, informações do aparelho e versão.
- `js/services/reminders.js`: avaliação dos lembretes de ciclo, humor, pílula, datas especiais, atividades e novidades do parceiro; a entrega permanece integrada ao controlador.
- `js/script.js`: controlador principal da aplicação, estado, persistência, eventos e funcionalidades ainda em processo de modularização.

## Tecnologias

- HTML5, CSS3 e JavaScript Vanilla.
- Supabase JavaScript v2 para autenticação e acesso ao banco.
- Armazenamento local atual pelo navegador (`localStorage`).

## Estado atual

A aplicação mantém os registros existentes no armazenamento local (`ciclo-v1`). O cliente Supabase e a autenticação anônima persistente estão integrados à tela Opções. O servidor já possui operações autenticadas para gerar convites, solicitar entrada, listar pedidos, aprovar, recusar e cancelar. A tela Opções já permite gerar e compartilhar QR Code, código e link, além de administrar pedidos. A sincronização dos registros e a migração dos dados locais ainda não estão ativas.

O projeto Supabase está ativo. A fundação do banco e a operação segura de criação do espaço do casal já foram implantadas e testadas.

## Conexão e sincronização

A arquitetura planejada para QR Code, link, código e solicitação de acesso está documentada em [docs/architecture/conexao-e-sincronizacao.md](docs/architecture/conexao-e-sincronizacao.md).

As quatro formas usarão o mesmo mecanismo seguro de convite, com validade, uso único, confirmação dos participantes e limite de duas identidades por casal. Os dados só serão sincronizados depois da autorização do servidor.

### Banco de dados

A fundação do Supabase, as tabelas de pedidos/limite de tentativas e as RPCs atômicas de criação, solicitação, aprovação e cancelamento foram implantadas e versionadas em `supabase/migrations/`:

- `couples`: espaço compartilhado do casal.
- `couple_members`: até duas identidades ativas, com controle de vaga e revogação.
- `couple_invites`: hashes de convites; acesso direto pelo cliente bloqueado.
- `couple_invite_requests`: pedidos de entrada; acesso direto bloqueado.
- `couple_invite_attempt_limits`: limite de tentativas por identidade; acesso direto bloqueado.
- `couple_records`: registros compartilhados com revisão, autoria e exclusão lógica.
- `couple_settings`: configurações compartilhadas.
- `couple_audit`: trilha de autoria sem duplicar o conteúdo sensível.

Todas as oito tabelas estão com RLS ativado. A Edge Function `couple-invites` valida a identidade do Supabase Auth e mantém a chave administrativa somente no servidor. Os tokens e códigos são armazenados como hashes; pedidos são criados sob bloqueio do convite; aprovação consome o convite e cria a segunda associação na mesma transação. A interface já permite gerar convite, exibir QR Code, solicitar entrada por código/link e aprovar ou recusar pedidos. O fluxo ainda precisa de teste real entre dois aparelhos. Recuperação de identidade e sincronização dos registros permanecem nas próximas etapas.

## Como executar

Abra `index.html` em um navegador ou publique o repositório em um serviço de hospedagem estática. A conexão Supabase exige internet e deve ser testada em HTTPS (por exemplo, GitHub Pages).

## Cuidados com os dados

Os dados atuais são armazenados no navegador/dispositivo. Limpar os dados do navegador ou desinstalar o aplicativo pode removê-los. Preserve uma cópia de segurança antes de mudanças ou migrações.
