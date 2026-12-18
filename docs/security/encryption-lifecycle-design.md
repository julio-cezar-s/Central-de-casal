# Plano de criptografia ponta a ponta e ciclo de vida das chaves

**Status:** desenho técnico — não implementado em produção.  
**Escopo:** proteger dados locais e dados compartilhados da Central de Casal sem serviços pagos obrigatórios.

## 1. Conclusões da inspeção do código atual

1. O estado principal é carregado sincronamente em `js/script.js` por `loadState()`, antes de qualquer bloqueio por senha. `storage.js` grava o objeto completo em `ciclo-v1` e mantém uma cópia de recuperação em `ciclo-v1-backup`.
2. A sincronização grava conteúdo legível em várias chaves locais: estado principal, outbox, snapshot, cópia remota, conflitos e diário de resolução. Criptografar somente `ciclo-v1` deixaria cópias em texto.
3. `ccSyncBuildRecords()` monta campos em texto; `ccSyncPush()` envia `data` diretamente; `ccSyncPull()` guarda as linhas remotas; `ccSyncApplyRemote()` descriptografa/mescla ainda não existe. A validação SQL em `20261215232810_validate_couple_record_payloads.sql` exige os campos em claro e rejeita envelopes criptográficos.
4. As chaves determinísticas usadas para registros por data (`cc1:...`) revelam tipo, papel e data no identificador remoto.
5. Além de `couple_records`, os quizzes armazenam `title`, `questions` e `answers` em texto/JSON no Supabase. As políticas RLS limitam quem pode ler, mas não impedem o próprio serviço Supabase de processar o conteúdo em claro.
6. O ciclo de associação permite revogar e depois reativar a mesma identidade. A chave pública proposta anteriormente, com uma única linha por participante/casal e versão fixa 1, não representa reentrada nem rotação.
7. A inicialização atual não tem uma barreira assíncrona de desbloqueio. Uma implementação segura precisa impedir que a interface leia/renderize dados antes de abrir a chave local.

## 2. Objetivos e limites de segurança

- AES-GCM-256 para dados; PBKDF2-SHA-256 com 600.000 iterações para derivar a chave de proteção da senha, mantendo o motor criptográfico já testado como base sujeita a revisão.
- Uma chave de dados aleatória (DEK) por identidade/dispositivo lógico, protegida por envelope de senha e por envelope de recuperação independente.
- Uma chave compartilhada por casal e por época criptográfica (epoch), derivada por ECDH P-256 + HKDF-SHA-256.
- Senha mestra, código de recuperação, DEK, chave privada ECDH e conteúdo descriptografado nunca enviados ao Supabase.
- O Supabase armazena somente envelopes criptografados, chaves públicas, ciphertexts e metadados mínimos necessários para autorização/sincronização.
- A criptografia local deve abranger o estado, backups, outbox, snapshots, cache remoto, conflitos, resoluções e qualquer outra cópia persistente que possa conter conteúdo.
- A criptografia compartilhada deve abranger os registros e os quizzes, incluindo título, perguntas e respostas.

**Limite inevitável:** depois que alguém já recebeu e descriptografou um dado, não existe mecanismo técnico capaz de apagar cópias, capturas ou textos que essa pessoa tenha guardado. A revogação impede novas leituras do servidor e protege dados futuros; a rotação e a recriptografia substituem o ciphertext antigo no servidor, mas não apagam cópias externas já obtidas.

A criptografia em repouso também não protege contra malware, extensão maliciosa ou XSS executado na mesma origem enquanto o app está desbloqueado. A revisão de XSS, CSP e dependências continua necessária.

## 3. Modelo de chaves

### 3.1 Cofre pessoal

- No primeiro cadastro, gerar uma DEK aleatória de 256 bits e um código de recuperação aleatório de alta entropia.
- Criar dois envelopes independentes da mesma DEK: um protegido pela senha mestra e outro protegido pelo código de recuperação.
- O Supabase guarda apenas os dois envelopes e a chave privada ECDH cifrada pela DEK pessoal.
- O código de recuperação é exibido uma única vez, com confirmação de que foi guardado. Não deve ser enviado por e-mail nem armazenado em texto.
- A senha mestra pode ser alterada sem recriptografar todo o conteúdo: basta abrir a DEK e criar um novo envelope de senha.
- A rotação do código de recuperação cria um novo envelope de recuperação para a mesma DEK.

### 3.2 Recuperação de acesso

1. O Google OAuth identifica a conta; ele **não** descriptografa os dados.
2. O usuário autentica no Google no aparelho novo ou após esquecer a senha.
3. O app obtém do Supabase o envelope de recuperação.
4. O usuário informa o código de recuperação; a abertura ocorre somente no dispositivo.
5. Depois de abrir a DEK, o usuário define uma nova senha e o app substitui somente o envelope de senha no servidor.

Se o usuário perder a senha mestra **e** o código de recuperação, os dados criptografados serão irrecuperáveis. Isso é uma consequência necessária de não existir uma chave-mestra de recuperação controlada pelo servidor. A interface precisa explicar isso antes de ativar o cofre.

### 3.3 Chave compartilhada e confirmação

**Regra de confirmação implementada no modelo de testes:** o cadastro do envelope da DEK e a confirmação da impressão digital são operações distintas. O participante só pode cadastrar o próprio envelope e confirmar a impressão digital vinculada à própria identidade; não existe parâmetro booleano enviado pelo cliente para declarar outra pessoa como confirmada. A ativação da época exige um envelope e uma confirmação válida para cada participante ativo. O modelo SQL descartável verifica também que a ativação falha quando falta confirmação e que uma identidade não consegue cadastrar uma chave em nome da outra. Isso ainda não é enforcement em produção: depende de RPCs com `auth.uid()`, RLS e constraints no futuro schema.


- Cada participante gera um par ECDH P-256 por época criptográfica.
- A chave privada fica cifrada pela DEK pessoal; somente a chave pública vai ao servidor.
- Cada aparelho calcula a impressão digital da chave pública do parceiro.
- Antes de ativar uma época, ambos devem comparar e confirmar a impressão digital por um canal independente (por exemplo, visualmente nos dois aparelhos).
- O servidor pode registrar que cada participante confirmou, mas não consegue provar que a comparação humana ocorreu. A interface não deve apresentar uma chave recebida do próprio servidor como confirmação independente.

## 4. Épocas criptográficas, saída e reentrada

A tabela de chaves não pode continuar com uma única linha por participante/casal nem com `key_version = 1` fixa.

Modelo a desenhar e testar em banco descartável:

- `couple_crypto_epochs`: uma linha por casal e época, com estado `pending`, `active`, `rotation_required` ou `retired`.
- `couple_member_public_keys`: chave pública imutável por `(couple_id, epoch, user_id)`; permite várias épocas para a mesma identidade.
- Estado criptográfico do casal: época corrente e bloqueio de gravações enquanto uma rotação estiver pendente.
- RPCs transacionais para iniciar época, registrar confirmação, ativar época e finalizar rotação.
- Triggers/RLS devem rejeitar gravações em época antiga ou enquanto a rotação estiver pendente. Não confiar em um campo de época enviado livremente pelo navegador.

### Saída

1. A saída revoga a associação no servidor e marca a época atual como necessitando rotação na mesma transação.
2. Novas gravações e sincronizações são bloqueadas até a rotação terminar.
3. O participante restante cria novo material de chave e uma nova época.
4. Os registros históricos que devem continuar disponíveis ao participante restante são baixados, abertos localmente e recriptografados com a nova chave.
5. O servidor substitui os ciphertexts antigos e ativa a nova época. O ex-participante não recebe a nova chave.

### Reentrada

- Reentrada da mesma identidade é tratada como novo ingresso criptográfico, nunca como reutilização automática da chave antiga.
- A aprovação do convite não deve liberar acesso aos dados cifrados antes de completar o novo intercâmbio de chaves.
- A ativação da nova época exige nova chave pública, confirmação de impressão digital e recriptografia dos dados que o casal decidiu manter acessíveis.
- A política de histórico precisa ser explícita: o casal pode manter o histórico antigo disponível ao participante que retorna, mas isso exige recriptografá-lo na nova época. O ex-participante ainda poderá conservar cópias antigas que já tenha obtido.

Se o aparelho do participante restante estiver offline quando ocorrer uma saída, o servidor deve manter a rotação pendente e bloquear novas gravações compartilhadas até que ela possa ser concluída. Não se deve continuar usando silenciosamente a chave antiga.

## 5. Dados compartilhados e metadados

### `couple_records`

- Alterar o payload para um envelope autenticado com versão, algoritmo, época, IV e ciphertext.
- Criptografar o objeto completo `data`, não somente campos de texto.
- A validação PostgreSQL deve validar a estrutura do envelope, tamanho máximo, algoritmo e época atual; não tentar validar os campos internos em claro.
- A validação de conteúdo e a allowlist de campos passam a ocorrer no cliente, antes da criptografia.
- Substituir `record_key` determinístico por identificador aleatório. Não colocar data, papel ou tipo sensível no identificador.
- Preferencialmente usar um tipo remoto genérico para que `record_type` também não revele a categoria; o tipo real fica dentro do ciphertext.
- A AAD deve vincular o ciphertext ao casal, ao identificador aleatório e à época, impedindo que um ciphertext seja movido para outro registro/casal.

### Quizzes

- Criptografar título e perguntas em `couple_quizzes`.
- Criptografar respostas em `couple_quiz_answers`.
- Manter em claro somente os metadados estritamente necessários para RLS e fluxo: IDs, casal, criador, destinatário, datas e estado de compartilhamento.
- Adaptar as validações SQL: o servidor valida envelopes, enquanto o cliente valida perguntas/respostas depois de descriptografar.
- Preservar a regra atual de que respostas são privadas até o destinatário compartilhar explicitamente. A criptografia não deve enfraquecer essa regra.

## 6. Armazenamento local e inicialização

- Refatorar a inicialização para ser assíncrona: carregar apenas o envelope, mostrar tela de desbloqueio e só então abrir o estado.
- Não chamar `loadState()`, renderizar telas com dados ou iniciar sincronização antes do desbloqueio.
- Manter a DEK apenas em memória durante a sessão desbloqueada; limpar referências e suspender sincronização ao bloquear/encerrar sessão, dentro dos limites reais do JavaScript.
- Persistir o estado e todos os artefatos de sincronização como ciphertext com AAD distinta por chave de armazenamento.
- A cópia de backup também deve ser criptografada. Nenhum backup em texto pode continuar sendo criado.
- Migração legada crash-safe: preservar a origem até que a cópia cifrada seja gravada, relida, aberta e validada; somente depois remover cópias em texto. Se faltar espaço, a migração deve parar sem apagar a origem.
- Falha de senha, envelope inválido ou corrupção deve bloquear o app e preservar os bytes originais; nunca criar silenciosamente um estado vazio sobre dados existentes.

## 7. Migração e compatibilidade

A implantação precisa ser gradual e com bloqueio de sincronização durante a transição:

1. Criar e testar schema/constraints/RPCs em banco descartável.
2. Criar testes de criptografia, RLS, concorrência, rotação, saída, reentrada, dispositivo offline e migração interrompida.
3. Implementar o cofre local e a barreira assíncrona sem ativar sincronização cifrada.
4. Testar migração de dados locais em cópias, incluindo backup e todas as chaves auxiliares.
5. Implementar envelopes em `couple_records` e quizzes; testar dois aparelhos e conflitos.
6. Implementar épocas e rotação com cenários de saída/reentrada.
7. Fazer migração dos dados remotos existentes: cada aparelho autorizado abre os dados legados e os reenvia cifrados; só remover o caminho antigo quando ambos os aparelhos e todos os registros estiverem reconciliados.
8. Ativar em produção somente após backup verificável, testes de restauração e autorização explícita.

Clientes antigos não podem continuar gravando payloads em claro depois da ativação. A versão do app e o estado de migração precisam ser verificados antes de permitir sincronização.

## 8. Critérios mínimos de aceitação

- Senha incorreta e código de recuperação incorreto nunca liberam a DEK.
- Alteração de um byte em envelope/ciphertext/AAD falha na autenticação.
- Não há conteúdo sensível em texto nas chaves locais, backups, outbox, snapshot, remoto, conflitos ou diário.
- Não há conteúdo de registros ou quizzes em texto nas tabelas remotas.
- Usuário não membro, membro revogado e terceiro não conseguem ler ou gravar dados/chaves.
- Um cliente antigo ou offline não consegue gravar em época revogada.
- Reentrada da mesma identidade exige novo par/época; nenhuma chave antiga é reutilizada para dados novos.
- Rotação recriptografa o histórico definido sem perda, duplicação ou corrupção.
- Falha/interrupção em qualquer fase permite retomar sem apagar a única cópia recuperável.
- O fluxo funciona em Android e iPhone, inclusive após fechar/abrir o navegador e trocar de aparelho.
- Não depende de SMTP pago, SMS ou plano pago. Google OAuth e Turnstile podem ser usados sem cobrar por cada recuperação/desbloqueio, sujeitos às políticas dos provedores.

## 9. Fora do escopo desta etapa

- Nenhuma migração foi aplicada ao Supabase de produção.
- Nenhum arquivo de execução, tela ou fluxo atual foi alterado por este documento.
- Nenhum dado foi migrado, apagado ou recriptografado.
- Os módulos `crypto.js`, `key-vault.js` e `ecdh.js` continuam isolados e não carregados pelo app principal.
## 10. Refinamentos obrigatórios após inspeção das migrations atuais

Esta seção complementa e prevalece sobre qualquer descrição anterior que trate ECDH como origem direta da chave de dados.

### 10.1 DEK aleatória por época

- Cada época possui uma DEK aleatória própria de 256 bits, gerada no cliente autorizado. ECDH + HKDF-SHA-256 deriva uma chave de encapsulamento (KEK), não a chave de dados.
- A DEK da época é encapsulada separadamente para cada membro autorizado. O membro solo protege a DEK com sua DEK pessoal; para um segundo membro, o participante ativo usa uma KEK derivada de ECDH após confirmação independente da impressão digital.
- O envelope da DEK deve usar AAD vinculada a casal, época, remetente, destinatário e versões das chaves públicas. A chave privada ECDH permanece cifrada pelo cofre pessoal.
- Cada participante precisa de um envelope local da DEK de época protegido pela sua DEK pessoal, para não depender de manter a chave privada ECDH antiga.
- Uma reentrada nunca reutiliza chave pública antiga. O participante que retorna gera novo par ECDH e recebe somente um envelope para a época autorizada.

### 10.2 Integração transacional com as funções atuais

- `leave_couple()` já adquire advisory lock por casal e bloqueia a linha de `couples`. A futura alteração deve revogar o membro e marcar a época atual como `rotation_required` dentro dessa mesma transação.
- A partir do commit da saída, triggers/RPCs devem bloquear gravações e leituras de conteúdo que dependam da época congelada. Não basta pausar a sincronização no navegador.
- `review_couple_invite_request()` também serializa operações por casal e reativa a mesma linha histórica de `couple_members`. A aprovação deve deixar o ingresso criptográfico pendente e não conceder leitura dos ciphertexts antes da troca de chaves.
- As políticas de leitura precisam exigir associação ativa e envelope válido para a época ativa. A associação relacional, sozinha, não pode conceder acesso ao conteúdo.
- A ativação da nova época só ocorre após validar todos os envelopes dos membros ativos e a migração dos registros/quiz definidos para aquela época. Se o aparelho restante estiver offline, a rotação fica pendente e novas gravações compartilhadas permanecem bloqueadas.

### 10.3 Quizzes e privacidade das respostas

- Título e perguntas de `couple_quizzes` podem usar a DEK da época compartilhada, pois criador e destinatário precisam lê-los.
- Respostas de `couple_quiz_answers` não podem usar simplesmente a DEK compartilhada: isso permitiria ao criador descriptografá-las antes do compartilhamento explícito.
- Cada resposta deve ter uma chave de conteúdo própria, inicialmente protegida somente pelo cofre pessoal do respondente. Ao compartilhar, o cliente cria um envelope adicional dessa chave para o criador do quiz, vinculado por AAD ao quiz, casal, respondente e destinatário.
- Ao revogar o compartilhamento, remover o envelope adicional do servidor e impedir novas leituras. Isso não apaga uma chave ou texto que o criador já tenha obtido enquanto o compartilhamento estava ativo; novas alterações devem usar nova chave de conteúdo.
- RLS continua necessária para metadados e fluxo; criptografia ponta a ponta e RLS são camadas complementares.

### 10.4 Metadados e formato remoto

- `ccSyncBuildRecords()` atualmente envia o tipo real e alguns identificadores determinísticos que revelam data/papel. A versão cifrada deve usar identificadores aleatórios e tipo remoto genérico; tipo real, data, papel e conteúdo ficam dentro do ciphertext.
- O trigger atual `private.validate_couple_record_payload()` valida campos em claro e precisa ser substituído por validação estrita do envelope: versão, algoritmo, época, IV, ciphertext e limites de tamanho. A allowlist de conteúdo passa a ser validada no cliente antes da criptografia.
- AAD deve vincular o ciphertext ao casal, ID aleatório do registro e época, impedindo mover ciphertext entre casais, registros ou épocas.

### 10.5 Consequência para a implementação

Não aplicar ainda a proposta inicial de `couple_member_public_keys` com chave única por participante/casal nem a migração de dados em produção. O próximo artefato deve ser um schema de teste descartável que modele: DEK aleatória por época, envelopes por destinatário, ingresso pendente, bloqueio de leitura/gravação, respostas privadas de quiz e rotação transacional acoplada às funções atuais.


## 11. Rascunho do schema de épocas e envelopes por destinatário (17/12/2026)

Foi criado `docs/security/crypto-epoch-schema-draft.sql`, acompanhado por um setup e testes RLS executados em PostgreSQL 17 descartável. É um rascunho, não uma migration pronta para aplicar.

### Descobertas confirmadas no banco de produção

- `couple_members` usa chave primária `(couple_id,user_id)` e a aprovação de convite reativa a linha histórica, atualizando `joined_at`. Portanto, somente verificar `revoked_at IS NULL` permitiria que uma identidade que voltou enxergasse envelopes antigos.
- `couple_member_public_keys` tem chave primária `(couple_id,user_id)` e `key_version = 1` obrigatório. Ela não comporta chaves novas por época nem reentrada sem alterar a tabela existente.
- `leave_couple()` e `review_couple_invite_request()` já serializam alterações por casal usando advisory lock transacional e `couples FOR UPDATE`. A futura integração precisa chamar o helper de rotação dentro da mesma transação.

### Estrutura proposta

- `couple_crypto_epochs`: épocas monotônicas por casal e no máximo uma época `pending` e uma `active`.
- `couple_crypto_epoch_members`: snapshot imutável de membros, incluindo `joined_at` e slot no momento da criação.
- `couple_crypto_epoch_public_keys`: uma chave pública ECDH P-256 por participante e época; a fingerprint não pode ser reutilizada pela mesma identidade no casal.
- `couple_crypto_epoch_key_envelopes`: um envelope da DEK por destinatário. O remetente grava; somente o destinatário pode ler.
- `couple_crypto_epoch_fingerprint_confirmations`: confirmação mútua: cada participante confirma a fingerprint do parceiro. A época solo não exige confirmação de terceiro.
- `couple_crypto_state`: estado da rotação, época atual e pendente. `sync_enabled` tem constraint que o mantém `false`.

O helper `private.cc_is_crypto_epoch_member()` compara o `joined_at` atual com o snapshot. Assim, depois de uma revogação e reentrada da mesma conta, a associação nova não reabre acesso às chaves da associação antiga.

### Transações e limites desta etapa

1. A saída e a aprovação de reentrada devem manter o lock atual do casal e chamar `private.cc_mark_crypto_rotation()` antes do commit.
2. A criação da nova época adquire o mesmo advisory lock, bloqueia a linha `couples`, bloqueia o estado criptográfico e captura o snapshot de membros ativos.
3. A ativação exige snapshot ainda idêntico à associação ativa, chave pública e envelope para cada participante e confirmação mútua das fingerprints quando há dois participantes.
4. A ativação muda o estado para `keys_ready`, mas **não habilita sincronização**. O servidor ainda não valida epoch em `couple_records` nem nos quizzes; isso exige outra etapa e migração de conteúdo.
5. As funções atuais de saída/convite, as tabelas de registros/quizzes e os dados existentes não foram alterados por este rascunho.

Os testes cobrem: chave pública de outro usuário rejeitada, leitura de envelope somente pelo destinatário, usuário externo sem leitura, usuário revogado sem acesso, reentrada sem acesso ao snapshot antigo, proibição de reutilizar fingerprint e criação de envelope solo. O teste não prova a criptografia AES/ECDH em si, nem concorrência real entre dois clientes; valida DDL, grants, RLS e regras transacionais do protótipo.


**Aviso de segurança importante:** o RLS atual de `couple_records` e das tabelas de quizzes ainda autoriza leitura com base apenas na associação ativa. Este rascunho não substitui essas políticas. Portanto, não bloqueia sozinho a leitura de registros legados por alguém que volte ao casal. A futura implantação só poderá ocorrer junto da migração dos payloads e da substituição das políticas dessas tabelas por regras que validem a época e o snapshot de associação.


## 12. Integração transacional de saída e reentrada (17/12/2026)

Foi criado `docs/security/crypto-epoch-membership-integration-draft.sql`, que substitui em ambiente de teste os dois RPCs existentes de membership:

- `public.leave_couple(uuid)`: após revogar o participante, chama `private.cc_mark_crypto_rotation(couple_id,'member_left')` antes do commit. A promoção do membro restante permanece na mesma transação.
- `public.review_couple_invite_request(uuid,uuid,boolean)`: após aprovar e reativar/criar o membro, chama `private.cc_mark_crypto_rotation(couple_id,'member_joined')` antes de consumir/confirmar o convite. A nova data `joined_at` marca uma nova geração de membership.

A ordem original dos locks é preservada: advisory lock do casal, `couples FOR UPDATE`, depois alterações de membership. O helper usa o mesmo lock e bloqueia a linha de estado criptográfico. Se a marcação criptográfica falhar, a transação inteira deve reverter a alteração de membership.

Os RPCs continuam exclusivos do `service_role`. O Edge Function deve fornecer `p_actor_id` exclusivamente a partir da identidade autenticada validada no servidor (`ctx.userClaims.id`), nunca de um valor enviado pelo navegador. Nenhuma permissão de execução foi ampliada para `anon` ou `authenticated`.

A workflow aplica o schema e a integração apenas em PostgreSQL 17 descartável. O novo teste verifica: rollback da saída se o estado criptográfico estiver ausente; revogação e promoção com rotação no mesmo commit; reentrada com novo `joined_at`; transição para `join_pending`; e grants restritos ao `service_role`.

**Ainda não é uma migration de produção.** Antes de qualquer aplicação real, é necessário integrar a política de época às tabelas `couple_records` e quizzes, planejar a recriptografia dos dados e fazer uma revisão completa dos RPCs/Edge Function com testes de concorrência. A sincronização permanece bloqueada.


## 13. RLS de leitura vinculada à época (rascunho)

Foi criado `docs/security/crypto-epoch-data-access-draft.sql` com a função privada `private.cc_can_read_crypto_epoch()` e a substituição das policies SELECT de `couple_records`, `couple_quizzes` e `couple_quiz_answers`.

A função exige vínculo ativo e igualdade entre o `joined_at` atual e o snapshot da época. Permite que o membro remanescente leia épocas `rotation_required`/`retired` para recriptografar o histórico, mas não libera épocas `pending`. O antigo SELECT permissivo é removido em cada tabela; isso é essencial porque policies permissivas se combinam por OR.

O rascunho adiciona `crypto_epoch` nullable e FKs compostas. Linhas sem época ficam invisíveis pela policy nova; portanto, é obrigatório fazer preview e backfill integral antes de qualquer cutover real. A migration não preenche dados existentes.

O arquivo é deliberadamente limitado a SELECT: não cifra conteúdo, não troca os triggers de validação e não altera policies de escrita. Perguntas/títulos de quizzes e respostas ainda estão em texto legível no schema atual; a criptografia dos conteúdos, o envelope privado das respostas e os RPCs de escrita continuam sendo etapas separadas. Não aplicar este arquivo isoladamente em produção.

Testes adicionados em `tests/security/crypto-epoch-data-access.sql` cobrem membro do snapshot, membro revogado, reentrada, leitura do histórico pelo participante restante, resposta privada/compartilhada/revogada e bloqueio de época pendente. O workflow aplica todos os rascunhos apenas em PostgreSQL 17 descartável.

A execução completa do workflow em PostgreSQL 17 descartável concluiu com sucesso em 18/12/2026: [run 50214438369](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50214438369). O run incluiu schema de épocas, integração transacional de membership e policies de leitura por época, com seus respectivos testes. Isso valida o protótipo isolado, não constitui teste de produção nem prova a criptografia E2E dos conteúdos.
