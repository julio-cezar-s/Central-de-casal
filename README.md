# Central de Casal

Aplicação web para acompanhamento compartilhado do ciclo, saúde e bem-estar, intimidade e atividades do casal.

## Estrutura do projeto

- `index.html`: ponto de entrada da aplicação.
- `css/base/`, `css/components/` e `css/pages/`: estilos organizados por responsabilidade.
- `js/core/`: constantes e configuração central.
- `js/utils/`: funções utilitárias e acesso ao DOM.
- `js/services/`: persistência local, estado, notificações, feedback, diagnóstico, tema, ciclo de vida e conexão Supabase.
- `js/script.js`: lógica principal da interface.

## Tecnologias

- HTML5, CSS3 e JavaScript Vanilla.
- Supabase JavaScript v2 para autenticação e acesso ao banco.
- Armazenamento local atual pelo navegador (`localStorage`).

## Estado atual

A aplicação mantém os registros existentes no armazenamento local (`ciclo-v1`). O cliente Supabase e a autenticação anônima persistente já foram integrados à tela Opções, com ação explícita para conectar cada aparelho e criar o espaço do casal. A sincronização dos registros, os convites e a migração dos dados locais ainda não estão ativos.

O projeto Supabase está ativo. A fundação do banco e a operação segura de criação do espaço do casal já foram implantadas e testadas.

## Conexão e sincronização

A arquitetura planejada para QR Code, link, código e solicitação de acesso está documentada em [docs/architecture/conexao-e-sincronizacao.md](docs/architecture/conexao-e-sincronizacao.md).

As quatro formas usarão o mesmo mecanismo seguro de convite, com validade, uso único, confirmação dos participantes e limite de duas identidades por casal. Os dados só serão sincronizados depois da autorização do servidor.

### Banco de dados

A fundação do Supabase e a RPC atômica de criação do casal foram implantadas e versionadas em `supabase/migrations/`:

- `couples`: espaço compartilhado do casal.
- `couple_members`: até duas identidades ativas, com controle de vaga e revogação.
- `couple_invites`: hashes de convites; acesso direto pelo cliente bloqueado.
- `couple_records`: registros compartilhados com revisão, autoria e exclusão lógica.
- `couple_settings`: configurações compartilhadas.
- `couple_audit`: trilha de autoria sem duplicar o conteúdo sensível.

Todas as tabelas estão com RLS ativado. A RPC `public.create_couple()` cria o espaço, registra o primeiro participante como responsável e inicializa as configurações em uma única transação. O aplicativo já carrega o cliente Supabase e permite criar uma identidade anônima persistente e chamar a RPC de criação do casal. A interface ainda não sincroniza registros. Convites, recuperação de identidade e sincronização permanecem nas próximas etapas.

## Como executar

Abra `index.html` em um navegador ou publique o repositório em um serviço de hospedagem estática. A conexão Supabase exige internet e deve ser testada em HTTPS (por exemplo, GitHub Pages).

## Cuidados com os dados

Os dados atuais são armazenados no navegador/dispositivo. Limpar os dados do navegador ou desinstalar o aplicativo pode removê-los. Preserve uma cópia de segurança antes de mudanças ou migrações.
