# Sincronização criptografada: compatibilidade e estado da implementação

Status: **rascunho técnico; migração SQL não aplicada ao Supabase de produção; sincronização continua bloqueada**.

## Modelo de dados

O banco mantém a categoria em `record_type` (`alert`, `wellbeing`, `note`, `idea`, `mood`, `cycle_history`, `libido`). Isso expõe a categoria, mas não os campos privados. Manter a categoria evita quebrar a chave única `(couple_id, record_type, record_key)`, as consultas de revisão e as regras de autorização existentes.

Para libido, somente `data.role` (`ela` ou `ele`) permanece em claro. O gatilho `private.validate_libido_sharing_consent()` continua comparando esse papel com a identidade autenticada e exigindo `libido_share_enabled = true`. Data e valor ficam dentro do ciphertext.

O restante do envelope contém:
- `version: 1`
- `algorithm: "AES-GCM-256"`
- `epoch`: época criptográfica positiva
- `iv`: base64url de 12 bytes
- `ciphertext`: base64url do conteúdo cifrado com tag GCM

Não enviar data, hora, valor, nota, motivo, necessidade ou outros campos privados em claro.

## Validador SQL preparado

A migração proposta está em:

`supabase/migrations/20261217010000_validate_encrypted_shared_records.sql`

Ela substitui somente o corpo de `private.validate_couple_record_payload()`, preservando o caminho de validação legado para registros em texto claro. O caminho novo verifica categoria permitida, versão, algoritmo, época, formato/tamanho do IV e ciphertext e rejeita campos extras. O gatilho de consentimento de libido não é removido nem enfraquecido.

A migração está marcada como rascunho e **não foi aplicada em produção**.

## Testes SQL

- Preparação descartável: `tests/security/encrypted-validator-test-setup.sql`
- Casos: `tests/security/encrypted-shared-record-validator.sql`
- Workflow: `.github/workflows/encrypted-sync-sql-tests.yml`

O PostgreSQL descartável executa a função SQL proposta e confirma (workflow concluído com sucesso: [Encrypted shared record SQL tests](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50104064459)):
- Compatibilidade dos sete tipos legados.
- Aceitação de envelopes válidos das sete categorias.
- Rejeição de metadados inválidos, campos extras, versões/algoritmos desconhecidos, épocas fracionárias ou fora do limite, IV/ciphertext malformados e categorias desconhecidas.
- Rejeição de libido com papel incompatível ou sem consentimento ativo.

O teste SQL verifica o contrato do banco; não substitui os testes criptográficos reais do cliente.

## Adaptador criptográfico do cliente

Implementado em `js/services/secure-sync.js`, carregado em `index.html` e coberto por `tests/secure-sync.test.cjs`.

- Cifra registros com `CCSecureRecords` e a chave da época obtida de `CCSecureEpochVault`.
- Gera um UUID opaco por registro e mantém o mapeamento local em `CCSecureStorage` (IndexedDB cifrado), preservando o mesmo ID remoto quando um registro é editado.
- Vincula casal, ID remoto, categoria e época ao AAD do AES-GCM.
- Abre linhas remotas e valida novamente os campos obrigatórios e permitidos antes de devolver os dados ao restante da aplicação.
- Para libido, confere se o papel externo corresponde ao papel dentro do conteúdo autenticado.

O adaptador não envia requisições Supabase e não altera o estado principal do aplicativo.

O armazenamento de controle da sincronização foi preparado em `js/services/secure-sync-state.js`, também carregado no app. Ele mantém fila, snapshots, revisões, conflitos, resoluções e autorização de importação no `CCSecureStorage` criptografado, separado por usuário e casal. Inclui importação verificável das cópias legadas que já foram migradas para o cofre, sem apagar nem sobrescrever cópias divergentes.

## Testes automatizados atuais

- Workflow SQL: execução concluída com sucesso em PostgreSQL descartável.
- Workflow criptográfico: 42 testes passaram, 0 falharam, incluindo o adaptador e o armazenamento do estado de sincronização ([execução](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50105114399)).
- Esses testes isolados não comprovam funcionamento em dois aparelhos, RLS real, OAuth, IndexedDB de navegador ou sincronização ponta a ponta em produção.

## O que ainda falta antes de liberar sincronização

1. Integrar `CCSecureSyncState` ao fluxo real e substituir as leituras/gravações síncronas de `localStorage` na sincronização; o armazenamento seguro está preparado, mas o fluxo antigo ainda não o utiliza.
2. Integrar o adaptador ao push/pull, preservando revisões, exclusões, concorrência, conflitos e autorização de importação.
3. Completar a criação, confirmação independente, distribuição e rotação da chave de época entre os dois aparelhos.
4. Integrar a criptografia das respostas de quiz ao fluxo real de quiz.
5. Executar testes reais com os dois dispositivos, incluindo perda de rede, saída/reentrada no casal, restauração e consentimento revogado.
6. Só então apresentar a migração SQL para aprovação explícita e aplicar em produção em etapa separada.

## Proteção de dados existentes

- Nenhum registro existente foi reescrito.
- Nenhuma migração de sincronização foi aplicada em produção.
- A sincronização permanece bloqueada em modo seguro.
- Cópias antigas em localStorage permanecem preservadas; não devem ser removidas até a validação manual e autorização explícita.
