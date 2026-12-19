# Pareamento E2E e épocas criptográficas — Plano de implementação

> **Para agentes de implementação:** sub-habilidade obrigatória: usar `superpowers:executing-plans` ou `superpowers:subagent-driven-development` para executar este plano tarefa por tarefa. Os passos usam caixas de seleção.

**Objetivo:** implementar pareamento E2E rigoroso entre os aparelhos, com chaves ECDH exclusivas por época, confirmação mútua de fingerprints, envelopes da DEK por destinatário e recuperação segura de preparações interrompidas.

**Arquitetura:** manter a identidade ECDH permanente atual para identificar a conta, mas criar um segundo par ECDH P-256 exclusivo para cada época. A chave privada de época será persistida somente no cofre IndexedDB cifrado; o Supabase armazenará chaves públicas, confirmações e envelopes cifrados. Uma época só chega a `keys_ready` após validação de membership, fingerprints, envelopes e abertura local da DEK; sync permanece sempre desabilitada.

**Stack:** JavaScript Vanilla, Web Crypto API, IndexedDB existente, Supabase JS v2, PostgreSQL 17 descartável e Node.js `node:test`.

**Especificação:** `docs/superpowers/specs/2026-12-19-crypto-couple-epoch-handshake-design.md`.

## Restrições globais

- Não aplicar SQL/migrations ao Supabase real.
- Não publicar/deployar o site.
- Não habilitar sincronização; `sync_enabled` continua false e `CC_SECURE_MODE` permanece bloqueando sync.
- Não alterar nem remover dados legados.
- Nenhuma chave privada, DEK em claro, senha mestra ou plaintext pode chegar ao servidor.
- Usar somente dependências já existentes; não adicionar bibliotecas sem necessidade comprovada.
- Toda validação SQL ocorre em PostgreSQL 17 descartável.
- Preservar a identidade ECDH permanente e o fluxo atual de backup/recuperação; não reutilizá-la como chave de época.
- Mudanças incrementais, testes RED/GREEN e commits pequenos por tarefa.

## Foco de revisão

- **Substituição/replay de chave pública:** a mesma época não pode aceitar outra chave ou fingerprint após o primeiro cadastro; testar insert duplicado e tentativa de update.
- **Confirmação desatualizada:** confirmação deve apontar para a fingerprint exata da chave pública da época; alteração de chave ou membro invalida o handshake.
- **Falha parcial/repetição:** falha no segundo aparelho não pode deixar a preparação presa; abortar é idempotente e não apaga épocas ativas nem envelopes antigos.
- **Reentrada/concorrência:** um snapshot com geração de membership antiga nunca ativa; testar mudança concorrente e reentrada.
- **Modo solo:** envelope de auto-recuperação deve ser protegido pelo cofre pessoal, sem ECDH fictício entre a mesma identidade nem exposição da DEK.

---

### Tarefa 1: endurecer o ciclo de vida de épocas no PostgreSQL descartável

**Arquivos:**
- Modificar: `docs/security/crypto-epoch-schema-draft.sql`
- Modificar: `docs/security/crypto-epoch-membership-integration-draft.sql` apenas se os testes revelarem lacuna no contrato de saída/reentrada
- Modificar: `tests/security/crypto-epoch-schema-rls.sql`
- Modificar: `tests/security/crypto-epoch-membership-integration.sql`
- Modificar: `.github/workflows/crypto-epoch-schema-tests.yml`
- Testar: `tests/security/crypto-epoch-schema-test-setup.sql`

**Interfaces:**
- Preservar as RPCs atuais `begin_couple_crypto_epoch(uuid,text)` e `activate_couple_crypto_epoch(uuid,integer)`.
- Adicionar RPC `abort_couple_crypto_epoch(p_couple_id uuid, p_epoch integer) returns void`, executável apenas por participante ativo da época pendente.
- A RPC de abort deve usar o mesmo advisory lock e lock de linha do casal/estado; só aborta a época pendente indicada; define o estado coerente (`uninitialized`, `rotation_required` ou `join_pending`) sem habilitar sync.
- Adicionar status terminal `aborted` ao check constraint de `couple_crypto_epochs.status`; aborted nunca pode ser ativado.
- As tabelas de chaves, confirmações e envelopes permanecem insert-only para authenticated; nenhuma policy UPDATE/DELETE.
- A preparação abortada mantém trilha auditável e não apaga dados de época ativa/anterior.

- [ ] **Passo 1: escrever testes SQL que falham**
  - Cobrir abort por não membro, época não pendente, casal inexistente, época errada, repetição idempotente e preservação da época ativa.
  - Cobrir que usuário autenticado não consegue UPDATE/DELETE de chaves, confirmações ou envelopes, nem inserir segunda chave para o mesmo membro/época.
  - Cobrir que ativação de época abortada é recusada.
- [ ] **Passo 2: executar os testes antes da implementação**
  - Rodar workflow `Crypto epoch schema draft tests` no PostgreSQL 17 descartável e confirmar falha pelos marcadores esperados.
- [ ] **Passo 3: implementar constraints, RPC e grants mínimos**
  - Revogar EXECUTE de PUBLIC/anon e conceder apenas authenticated após checagem de `auth.uid()`.
  - Fixar `search_path = ''` em funções SECURITY DEFINER e qualificar objetos.
- [ ] **Passo 4: executar a suíte SQL completa**
  - Esperado: todos os testes de schema/RLS/membership/acesso/quiz existentes e os novos testes passam; `sync_enabled=false`.
- [ ] **Passo 5: commit**
  - Mensagem: `test/security: harden crypto epoch lifecycle`.

### Tarefa 2: implementar identidade ECDH exclusiva por época

**Arquivos:**
- Criar: `js/services/secure-epoch-identity.js`
- Modificar: `index.html`
- Testar: `tests/security/crypto-epoch-handshake.test.cjs`
- Modificar: `.github/workflows/crypto-primitives-tests.yml`

**Interfaces:**
- Novo serviço global `CCSecureEpochIdentity`.
- `create(coupleId, epoch, userId)` gera par ECDH P-256 novo e aleatório, guarda chave privada JWK somente via `CCSecureStorage.put`, e retorna `{ publicKey, fingerprint }`.
- `getPublic(coupleId, epoch, userId)` retorna somente chave pública/fingerprint e recalcula fingerprint antes de retornar.
- `deriveWrappingKey(coupleId, epoch, ownUserId, partnerUserId, partnerPublicKey)` desbloqueia chave privada local e deriva AES-GCM-256 por ECDH + HKDF-SHA-256; contexto HKDF deve vincular versão, casal, época, IDs ordenados e as duas chaves públicas.
- `destroyLocal(coupleId, epoch, userId)` remove somente o material privado local da época abortada, após confirmar que a época não foi ativada; nunca remove chaves da época ativa.
- Chaves privadas são importadas como não exportáveis para uso, e o material JWK em claro existe somente transitoriamente em memória durante a gravação cifrada; limpar referências/bytes temporários quando possível.
- Adicionar o script antes de `secure-epoch-vault.js` no carregamento de `index.html`.

- [ ] **Passo 1: escrever testes RED**
  - Dois participantes com pares independentes derivam wrapping keys compatíveis.
  - Casal/época/IDs/chaves trocados produzem chaves incompatíveis.
  - Fingerprint adulterada, UUID inválido, cofre bloqueado e tentativa de reutilizar chave já criada são rejeitados.
  - A chave privada nunca aparece no retorno público nem em consultas ao Supabase.
- [ ] **Passo 2: rodar o novo arquivo de teste e confirmar falha**
  - Comando: `node --test tests/security/crypto-epoch-handshake.test.cjs`.
- [ ] **Passo 3: implementar serviço e carregar script**
  - Reutilizar `CCEcdh.getPublicKeyFingerprint` e `CCSecureStorage`; não alterar o contrato da identidade duradoura.
- [ ] **Passo 4: executar testes de primitivas e handshake**
  - Comando: `node --test tests/security/crypto-primitives.test.cjs tests/security/crypto-epoch-handshake.test.cjs`.
- [ ] **Passo 5: commit**
  - Mensagem: `feat(security): add per-epoch ECDH identities`.

### Tarefa 3: completar envelopes da época e o caminho solo

**Arquivos:**
- Modificar: `js/services/secure-epoch-vault.js`
- Modificar: `js/services/secure-records.js`
- Modificar: `js/services/secure-storage.js`
- Testar: `tests/security/crypto-epoch-handshake.test.cjs`

**Interfaces:**
- Preservar `CCSecureEpochVault.create/save/load/wrapForMember/acceptEnvelope` quando compatíveis.
- Adicionar método para criar envelope para parceiro com a wrapping key derivada pela identidade da época.
- Adicionar método para abrir envelope recebido e salvar DEK local sem substituir chave já existente.
- Para casal com duas pessoas, cada participante cria envelope destinado à outra pessoa usando a mesma DEK local já criada/aberta; o servidor recebe um envelope por destinatário e a policy continua recipient-only.
- Para época solo, adicionar em `CCSecureStorage` operações específicas `encryptEpochRecovery(coupleId, epoch, userId, rawEpochKey)` e `decryptEpochRecovery(coupleId, epoch, userId, envelope)`, que usam a DEK pessoal sem expô-la e AAD próprio `coupleId + epoch + userId`; não reutilizar o contexto de backup cloud, não chamar `wrapEpochKey` com remetente e destinatário iguais e não publicar chave pessoal em claro.
- Validar rigorosamente formato, remetente, destinatário, casal, época e versão antes de abrir qualquer envelope.

- [ ] **Passo 1: escrever testes RED**
  - A e B abrem a mesma DEK via envelopes recíprocos e armazenam-na localmente.
  - Envelope destinado a outro usuário, casal, época ou chave errada é recusado.
  - DEK já existente nunca é sobrescrita.
  - Envelope solo abre somente no cofre do mesmo usuário e contexto.
  - Mutação de IV/ciphertext/AAD falha na autenticação.
- [ ] **Passo 2: executar testes e confirmar falha**
  - Comando: `node --test tests/security/crypto-epoch-handshake.test.cjs`.
- [ ] **Passo 3: implementar o mínimo necessário**
  - Manter `wrapEpochKey` para envelopes de par; separar explicitamente o formato solo.
- [ ] **Passo 4: executar todos os testes criptográficos**
  - Comando: `node --test tests/security/*.test.cjs`.
- [ ] **Passo 5: commit**
  - Mensagem: `feat(security): add recipient and solo epoch envelopes`.

### Tarefa 4: adicionar serviço de orquestração do handshake

**Arquivos:**
- Criar: `js/services/secure-epoch-handshake.js`
- Modificar: `index.html`
- Testar: `tests/security/crypto-epoch-handshake.test.cjs`

**Interfaces:**
- Novo serviço global `CCSecureEpochHandshake`.
- `begin(client, coupleId, reason, userId)` chama RPC de início, cria identidade local da época e publica apenas chave pública/fingerprint.
- `getPending(client, coupleId, epoch, userId)` lê snapshot, estado e chave pública do parceiro; só retorna dados de época para membro ativo.
- `confirmPartner(client, coupleId, epoch, ownUserId, partnerUserId, expectedFingerprint)` recalcula fingerprint localmente a partir da JWK recebida, exige correspondência exata com o valor digitado/conferido fora de banda e insere confirmação imutável.
- `prepareEnvelope(client, coupleId, epoch, ownUserId, partnerUserId)` só prossegue após confirmação do parceiro; cria/abre DEK e insere envelope destinado ao outro participante. No fluxo de duas pessoas, cada participante envia um envelope para o outro.
- `finalize(client, coupleId, epoch, userId)` verifica localmente que o aparelho consegue abrir a DEK, chama RPC de ativação e confirma que estado retornado é `keys_ready`, com sync desabilitada.
- `abort(client, coupleId, epoch, userId)` chama RPC de abort e limpa apenas a chave privada local da época abortada.
- Todas as operações validam sessão/usuário autenticado, casal, época, membership e estado do servidor; mensagens de erro não expõem segredo, envelope em claro ou material privado.
- Não habilitar sync nem chamar serviços de sync.

- [ ] **Passo 1: escrever testes de integração com cliente Supabase simulado**
  - Ordem obrigatória: begin → duas chaves públicas → duas confirmações independentes → envelope de cada destinatário → abertura local da DEK → finalize.
  - Falta de confirmação, fingerprint incorreta, membership alterado, envelope ausente, RPC falha, timeout e repetição não podem ativar época.
  - Abort após falha parcial limpa chave privada local pendente e mantém dados de épocas antigas.
- [ ] **Passo 2: executar testes RED**
  - Comando: `node --test tests/security/crypto-epoch-handshake.test.cjs`.
- [ ] **Passo 3: implementar orquestrador e incluir script**
  - Carregar após `secure-epoch-identity.js` e `secure-epoch-vault.js`, antes da tela de conexão do casal.
- [ ] **Passo 4: executar testes JavaScript**
  - Comando: `node --test tests/security/*.test.cjs`.
- [ ] **Passo 5: commit**
  - Mensagem: `feat(security): orchestrate strict couple epoch handshake`.

### Tarefa 5: integrar interface de pareamento sem liberar sincronização

**Arquivos:**
- Modificar: `js/features/couple/couple-connection.js`
- Modificar: `js/features/settings/settings-view.js` somente se a navegação atual exigir ponto de entrada.
- Testar: `tests/security/crypto-epoch-handshake.test.cjs` e novo teste de UI se a estrutura atual permitir.

**Interfaces:**
- A tela deve mostrar claramente casal, época pendente, nome/identidade da pessoa parceira e fingerprint completa em blocos legíveis.
- Cada pessoa precisa comparar a fingerprint por canal independente e tocar em “Confirmar fingerprint conferida”.
- Mostrar estado separado para: aguardando chave pública, aguardando confirmação da outra pessoa, aguardando envelope, chave recebida/desbloqueada, época pronta e erro recuperável.
- Nenhuma confirmação pode ser pré-marcada ou inferida automaticamente.
- Permitir retomar uma época pendente e abortá-la com explicação de que a preparação será descartada.
- Após ativação, mostrar “Chaves prontas; sincronização ainda desativada”.
- Não mudar `CC_SECURE_MODE`, não remover bloqueio de sync e não alterar `sync_enabled`.

- [ ] **Passo 1: escrever testes para estados e ações da interface**
  - Confirmação manual é necessária para cada lado; fingerprint divergente não oferece ação de continuar.
  - Erro/reload retoma estado seguro; abort não apaga épocas ativas.
  - O estado final da interface nunca diz que dados estão sincronizando.
- [ ] **Passo 2: implementar a UI em alterações pequenas**
  - Integrar apenas o fluxo de handshake, sem refatorar telas não relacionadas.
- [ ] **Passo 3: executar testes e revisar manualmente a tela**
  - Conferir desktop e viewport móvel; confirmar textos e estados de erro.
- [ ] **Passo 4: commit**
  - Mensagem: `feat(ui): add strict E2E device pairing`.

### Tarefa 6: endurecer a CI e executar revisão final da branch

**Arquivos:**
- Modificar: `.github/workflows/crypto-epoch-schema-tests.yml`
- Modificar: `.github/workflows/crypto-primitives-tests.yml`
- Modificar: `docs/security/private-couple-architecture-design.md`
- Modificar: `docs/superpowers/specs/2026-12-19-crypto-couple-epoch-handshake-design.md` se ajustes forem necessários.

**Interfaces:**
- SQL tests continuam usando apenas PostgreSQL 17 descartável.
- Node tests executam testes de primitivas, serviço de identidade por época, envelopes e orquestração.
- Workflow dispara quando qualquer arquivo novo/alterado do handshake mudar.
- Documentação diferencia claramente `keys_ready` de sincronização ativa e lista o que ainda falta para E2E de registros/quizzes.

- [ ] **Passo 1: adicionar todos os caminhos aos gatilhos da CI**
- [ ] **Passo 2: rodar as duas workflows na branch de desenvolvimento**
  - Esperado: todos os jobs verdes; nenhuma conexão com o Supabase real.
- [ ] **Passo 3: revisar diff e procurar vazamento de chaves**
  - Procurar por writes de chave privada/DEK em claro em requests, logs e tabelas; revisar grants, RLS, SECURITY DEFINER e search_path.
- [ ] **Passo 4: confirmar bloqueios de produção**
  - Confirmar que `CC_SECURE_MODE` continua true no caminho de sync, `sync_enabled=false`, nenhum deploy e nenhuma migration de produção.
- [ ] **Passo 5: commit da documentação e CI**
  - Mensagem: `test(security): verify strict E2E pairing workflow`.

## Critérios de conclusão desta etapa

- Os dois aparelhos conseguem estabelecer uma DEK de época por envelopes cifrados, somente após confirmação manual mútua de fingerprints.
- O servidor não recebe chave privada, DEK em claro ou plaintext.
- Chave pública substituída, fingerprint adulterada, membro revogado, época antiga, envelope adulterado ou handshake incompleto são recusados.
- Abort de preparação interrompida funciona e não danifica épocas anteriores.
- Modo solo usa envelope protegido pelo cofre pessoal.
- Testes JavaScript e PostgreSQL 17 descartável passam na CI.
- Nenhuma sincronização, migration ou publicação de produção foi ativada.

**Limite explícito:** testes automatizados não provam o pareamento real entre o Android e o iPhone. Antes de considerar o fluxo pronto para uso, ainda será necessário validar manualmente os dois aparelhos, backup/restore e recuperação após interrupção, sem dados reais sensíveis.
