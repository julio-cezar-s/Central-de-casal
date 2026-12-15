# Arquitetura de conexão e sincronização do casal

 > **Status:** implementação em andamento. Fundação do banco, identidade anônima, pedidos privados, Edge Function autenticada de convites e controles iniciais na tela Opções já estão implantados. QR Code, link e código estão disponíveis na interface. O fluxo precisa ser validado ao vivo com dois aparelhos; sincronização dos registros ainda não está ativa.

## 1. Objetivo e regras do produto

A Central de Casal terá uma única área compartilhada entre duas pessoas autorizadas.

- Tudo que for preenchido em campos compartilhados ficará visível para os dois.
- Ambos poderão criar, consultar, editar e excluir registros compartilhados.
- Cada registro manterá autoria e datas de criação/alteração.
- O modo de uso (acompanhar ou registrar) organiza a interface; não é permissão de segurança.
- Não haverá áreas compartilhadas ocultas de um participante.
- Preferências puramente locais, como tema, notificações e modo discreto, poderão continuar no aparelho.
- A sincronização só será habilitada depois que o vínculo for confirmado pelo servidor.
- O limite será de duas identidades ativas por casal.

## 2. Quatro formas de conexão, um único mecanismo

QR Code, link, código e solicitação dentro do app não terão regras próprias de autorização. Todos apontarão para o mesmo convite ou pedido pendente.

### QR Code ou link

1. A primeira pessoa cria sua identidade e inicia um espaço de casal.
2. O servidor gera um convite aleatório, temporário e de uso único.
3. O app apresenta o mesmo convite como link e QR Code.
4. A segunda pessoa abre o link ou lê o QR Code no próprio aparelho.
5. O servidor valida o convite e apresenta a solicitação de entrada sem revelar registros do casal.
6. A segunda pessoa confirma que deseja entrar; o servidor registra um pedido pendente associado à identidade autenticada.
7. A pessoa responsável analisa e aprova ou recusa o pedido.
8. Na aprovação, o servidor revalida validade, cancelamento, uso único, identidade solicitante e vaga disponível; em uma única transação consome o convite e cria a associação.
9. Somente depois da associação confirmada pelo servidor os dois aparelhos podem carregar e sincronizar os dados.

### Código

O código curto será outra representação do mesmo convite. Será aleatório, terá validade curta, uso único e armazenamento apenas como hash. A validação deverá aplicar limite de tentativas por identidade e proteção contra abuso; respostas para códigos inválidos não poderão revelar se um casal ou convite existe.

### Solicitação dentro do aplicativo

A solicitação não permitirá pesquisar ou descobrir casais públicos. Ela será iniciada a partir de um convite/código válido ou de uma solicitação que o participante criador possa aprovar. O criador poderá aprovar ou recusar; a associação só será criada depois das confirmações previstas pelo fluxo.

## 3. Identidade e recuperação

### Identidade inicial

A opção técnica inicial é Supabase Auth com usuário anônimo. Isso evita exigir e-mail ou cadastro tradicional para começar e fornece uma identidade individual para cada aparelho.

**Limitação importante:** uma identidade anônima não pode ser recuperada depois de sair da conta, limpar os dados do navegador/app ou trocar de aparelho. Portanto, não será apresentada como conta recuperável.

### Recuperação antes do uso definitivo

Antes de liberar o uso real sem avisos, implementar opções para vincular um método de recuperação à identidade já criada, sem criar outra conta nem perder o vínculo do casal. Avaliar:
- Google no Android;
- Apple no iPhone;
- e-mail ou telefone como alternativas opcionais.

A pessoa não será obrigada a informar e-mail. A interface deverá explicar a consequência de não configurar recuperação. A configuração exata dos provedores será validada no projeto antes da ativação.

Não usar PIN local, código de convite ou segredo compartilhado como substituto da identidade de cada pessoa.

## 4. Modelo de dados proposto

O modelo abaixo será a base da primeira migration; nomes e constraints serão revisados antes da execução.

### couples
- id UUID, created_by, status, created_at e updated_at.

### couple_members
- couple_id e user_id identificam a associação.
- joined_at, revoked_at e last_seen_at.
- No máximo duas associações ativas por casal.
- Uma identidade não poderá entrar em vários casais ativos sem regra explícita de transferência.
- A função de criador/administrador controla convites e gestão do vínculo; não restringe a leitura ou edição dos registros do casal.

### couple_invites
- id, couple_id e created_by.
- Hash do token de alta entropia e hash do código curto.
- expires_at, consumed_at, canceled_at, accepted_by e created_at.
- Nunca armazenar token/código em texto puro.
- Convite cancelado, expirado ou consumido não poderá ser reutilizado.

### couple_invite_requests
- Pedido de entrada associado a um convite e à identidade autenticada que o solicitou.
- Status: `pending`, `approved`, `rejected` ou `canceled`, com data e identidade de quem analisou.
- No máximo um pedido pendente por convite; a mesma identidade não pode duplicar o pedido para o mesmo convite.
- A tabela não concede acesso direto a `anon` ou `authenticated`; leitura e decisão serão feitas somente por funções server-side autorizadas.

### couple_records
- id, couple_id, record_type e record_key.
- data em JSONB, validado por tipo no servidor.
- created_by, updated_by, created_at e updated_at.
- revision para controle de concorrência.
- deleted_at como exclusão lógica para propagar exclusões e permitir auditoria controlada.
- Chave única por casal, tipo e identificador estável do registro.

Essa tabela armazenará registros individuais de ciclo/histórico, sintomas, bem-estar, alertas, intimidade, calendário, datas especiais, ideias e recados. Não será um único JSON global que um aparelho sobrescreve a cada salvamento.

### couple_settings
Uma linha por casal para configurações compartilhadas e dados de referência. Terá JSONB validado, updated_by, updated_at e revision. Preferências locais do aparelho não entram nessa tabela.

### couple_audit
Histórico mínimo de ações: casal, participante, ação, tipo/ID do registro e data. Não duplicar desnecessariamente conteúdo íntimo no log. Retenção e acesso serão definidos junto às políticas de privacidade.

## 5. Autorização e proteção

- Ativar RLS em todas as tabelas expostas.
- A autorização será baseada na identidade autenticada e em associação ativa em couple_members; nunca em metadados editáveis pelo usuário.
- Ambos os membros ativos terão acesso aos registros do casal.
- Convites e pedidos não concedem acesso aos dados antes da associação ativa.
- A tabela de pedidos de entrada tem RLS habilitado, nenhuma policy e nenhum privilégio direto para `anon` ou `authenticated`.
- Operações de criar convite, registrar pedido, aprovar/recusar e consumir convite serão atômicas no servidor.
- A validação de duas vagas ocorrerá no banco, sob transação/bloqueio, não apenas no JavaScript.
- Tabelas internas de convite e auditoria terão acesso direto ao cliente bloqueado; operações necessárias passarão por funções/RPC ou Edge Functions com validação explícita.
- Qualquer função privilegiada terá escopo mínimo, validação de identidade e execução concedida apenas aos papéis necessários.
- Nunca colocar service_role ou segredo administrativo no HTML/JavaScript público.
- Revogar membro encerra sua autorização para novas leituras, gravações e canais Realtime; o desenho também deverá considerar sessões e tokens existentes.

## 6. Sincronização em tempo real e offline

- Supabase Realtime notificará alterações somente em canais privados autorizados.
- O banco continua sendo a fonte oficial; a mensagem Realtime avisa que há dados novos, não substitui a persistência.
- Uma fila local persistente (IndexedDB) guardará operações offline com identificador idempotente.
- Ao reconectar, o app valida a sessão e a associação ativa antes de enviar a fila.
- Cada gravação usará revisão/controle de concorrência para evitar que um aparelho sobrescreva silenciosamente a alteração do outro.
- Exclusões usarão tombstones para propagação.
- Conflitos simultâneos no mesmo registro serão reconciliados explicitamente; não usar simplesmente “última gravação vence” para dados importantes.
- Se o vínculo for revogado, a fila não será enviada e o acesso aos dados remotos será bloqueado.

## 7. Migração dos dados locais existentes

O estado atual está em localStorage, chave ciclo-v1, como um objeto global. Não migrar automaticamente ao iniciar o app.

1. A pessoa conecta e o servidor confirma o vínculo.
2. O app apresenta uma prévia dos dados locais que serão importados.
3. O servidor verifica se o casal já tem dados.
4. A importação usa IDs estáveis e operação idempotente.
5. Se já houver dados remotos, mesclar registros sem sobrescrever silenciosamente.
6. Manter backup local até confirmação da importação e validação dos totais.
7. Não apagar o armazenamento antigo durante a primeira sincronização.

## 8. Etapas de implementação

1. **Fundação e documentação:** arquitetura, identidade, regras de convite, modelo de dados e matriz de permissões.
2. **Migration inicial:** tabelas, constraints, índices, RLS e funções mínimas; validar no banco antes de conectar a interface.
3. **Identidade:** cliente Supabase, sessão persistente, criação de identidade e estratégia de recuperação.
4. **Convites:** gerar, cancelar, expirar, validar e aceitar QR/link/código; implementar solicitação e aprovação.
5. **Vínculo do casal:** limite de dois membros, desconexão, revogação e testes de acesso.
6. **Repositório de dados:** adaptar leitura/gravação sem remover o modo local antes de concluir a migração.
7. **Realtime:** sincronização online e atualização nos dois aparelhos.
8. **Offline:** fila IndexedDB, idempotência, conflitos e recuperação de conexão.
9. **Migração assistida:** importar dados locais preservando histórico e autoria disponível.
10. **Auditoria:** testes com duas identidades, terceiro usuário bloqueado, convites expirados/reutilizados, concorrência, desconexão e perda de rede.

## 9. Critérios de aceite

- Um terceiro usuário não consegue consultar nem alterar dados do casal.
- Um convite expirado, cancelado ou consumido não permite entrada.
- Duas pessoas não conseguem ocupar a mesma vaga nem ultrapassar o limite de dois membros.
- Nenhum dado é sincronizado antes da associação ativa.
- Os dois participantes veem alterações confirmadas sem recarregar a página.
- Alterações offline são enviadas depois da reconexão sem duplicar registros.
- Edições concorrentes não apagam silenciosamente dados do outro aparelho.
- A autoria de cada criação/alteração fica registrada.
- Revogação bloqueia novas operações do membro removido.
- Dados locais antigos permanecem recuperáveis até a migração ser validada.

## 10. Estado atual confirmado

- Repositório: julio-cezar-s/Central-de-casal, branch main.
- Front-end: HTML, CSS e JavaScript Vanilla, com scripts tradicionais.
- Persistência atual: localStorage na chave ciclo-v1.
- Supabase: projeto ativo e saudável, PostgreSQL 17.
- As oito tabelas atuais do schema `public` estão implantadas com RLS e há dez migrations versionadas no repositório.
- Anonymous Sign-Ins está habilitado no Supabase.
- A tela Opções já carrega o cliente Supabase v2, permite criar/retomar a identidade anônima persistente e iniciar a criação do espaço pela RPC.
- A RPC `public.create_couple()` está implantada e testada.
- As tabelas privadas `couple_invite_requests` e `couple_invite_attempt_limits` estão implantadas. A Edge Function `couple-invites` está ativa e a tela Opções já permite gerar convites temporários, solicitar entrada por código/link, listar pedidos, aprovar/recusar e cancelar. O fluxo real entre dois aparelhos ainda não foi validado. QR Code, recuperação de identidade, sincronização de registros, Realtime, fila offline e migração de `ciclo-v1` ainda não estão implementados.

## Referências técnicas oficiais

- https://supabase.com/docs/guides/auth/auth-anonymous
- https://supabase.com/docs/guides/auth/auth-identity-linking
- https://supabase.com/docs/guides/database/postgres/row-level-security
- https://supabase.com/docs/guides/realtime/authorization
- https://supabase.com/docs/guides/realtime/postgres-changes

## 11. Implementação já implantada

- As oito tabelas estão implantadas com RLS: `couples`, `couple_members`, `couple_invites`, `couple_invite_requests`, `couple_invite_attempt_limits`, `couple_records`, `couple_settings` e `couple_audit`.
- A função `public.create_couple()` cria o casal, associa a identidade autenticada como `owner` na vaga 1 e inicializa `couple_settings` em uma única transação.
- A função obtém a identidade exclusivamente de `auth.uid()`; não aceita ID de usuário enviado pelo cliente.
- Um bloqueio transacional por identidade e os índices únicos impedem criação concorrente de mais de um casal ativo pela mesma identidade.
- A RPC é executável por `authenticated`, não por `anon`; a função privilegiada interna fica no schema não exposto `private`.
- Teste transacional com identidade anônima simulada confirmou a criação da associação e a rejeição de uma segunda criação. O teste foi revertido integralmente; nenhum dado de teste foi mantido.
- O cliente Supabase v2 é carregado por CDN e usa uma chave publishable, nunca uma chave administrativa.
- A identidade é criada sob ação explícita na tela Opções por `signInAnonymously()`; sessões são persistidas com a chave de armazenamento `central-de-casal-auth-v1`, separada de `ciclo-v1`.
- Depois da autenticação, o cliente consulta apenas a associação ativa da própria identidade e permite chamar `public.create_couple()` quando ainda não existe vínculo.
- O painel informa que a identidade anônima pode ser perdida ao apagar os dados do navegador ou trocar de aparelho. A recuperação ainda precisa ser implementada.
- A integração não envia nem migra registros locais. A sincronização permanece desativada.
- Antes da abertura pública, aplicar proteção contra abuso/CAPTCHA recomendada pela documentação do Supabase para criação de usuários anônimos.
- Após habilitar Anonymous Sign-Ins, o Security Advisor passou a sinalizar as políticas RLS que se aplicam ao papel `authenticated`. Isso é esperado nesta arquitetura porque usuários anônimos do Supabase também recebem esse papel. A autorização efetiva continua condicionada a `private.is_active_couple_member(couple_id)`; uma identidade anônima sem vínculo foi testada e recebeu zero linhas em casais, membros, registros, configurações e auditoria, e sua tentativa de inserir registro foi bloqueada. A tabela de convites mantém política explícita de negação e não concede acesso direto ao cliente. O aviso do Advisor deve continuar sendo acompanhado, não simplesmente ignorado.


## 12. Convites e pedidos de entrada já implantados

- A Edge Function `couple-invites` está ativa no Supabase. Ela usa `createSupabaseContext` com autenticação de usuário; a verificação JWT do gateway fica desativada para compatibilidade com as chaves publishable atuais, mas a própria função valida a sessão antes de executar qualquer ação.
- A chave administrativa é obtida apenas do contexto server-side do Supabase e nunca é enviada ao navegador.
- Ações implementadas: `create_invite`, `request_join`, `list_requests`, `check_request`, `review_request` e `cancel_invite`.
- Convites usam token aleatório de 256 bits e código numérico de oito dígitos, com validade de 30 minutos. O banco recebe apenas SHA-256 dos valores; texto puro é retornado uma vez ao aparelho responsável.
- O código/token não concede acesso automaticamente. O segundo aparelho precisa estar autenticado e enviar pedido; a pessoa responsável precisa aprovar.
- A busca de convite é limitada a dez tentativas por identidade em janela de 15 minutos. Esse limite não substitui CAPTCHA/anti-abuso na criação de identidades anônimas; isso deve ser configurado antes da divulgação pública.
- A criação do pedido valida e bloqueia o convite dentro de uma RPC; cancelamento e aprovação usam a mesma ordem de bloqueio para evitar deadlocks.
- A aprovação revalida status, expiração, identidade responsável, vínculo prévio e vaga disponível. A associação slot 2, consumo do convite e atualização do pedido ocorrem em uma única transação.
- O cliente já exibe QR Code, código, link, botões de cópia, formulário para código/link, pedidos pendentes, consulta do status pelo aparelho solicitante e ações de aprovar/recusar/cancelar. Se o CDN do gerador de QR Code estiver indisponível, o código e o link continuam disponíveis.
- Testes transacionais com identidades temporárias confirmaram aprovação, consumo do convite, cancelamento, recusa, idempotência do pedido e bloqueio da 11ª tentativa. Todos foram revertidos; não foram mantidos usuários, convites ou registros de teste.
- A execução real da Edge Function com sessão autenticada e a conexão entre dois aparelhos ainda precisam ser testadas em ambiente real. A sincronização de registros permanece desligada.
