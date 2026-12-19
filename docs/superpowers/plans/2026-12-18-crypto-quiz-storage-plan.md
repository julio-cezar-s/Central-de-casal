# Criptografia dos quizzes — plano de implementação

> **Para execução:** usar `superpowers:executing-plans` e seguir cada tarefa com testes primeiro. Cada etapa deve ser validada antes da próxima.

**Objetivo:** preparar armazenamento e operações SQL para quizzes cifrados, preservando a privacidade das respostas e os dados legados.

**Arquitetura:** adicionar envelopes criptografados para título, perguntas e respostas, vinculados à época criptográfica. Manter temporariamente os campos legados para migração. Guardar envelopes das chaves das respostas em tabela separada, com leitura restrita ao destinatário do envelope. Salvar, compartilhar e revogar respostas por RPCs transacionais.

**Tecnologias:** PostgreSQL 17, Supabase RLS, PL/pgSQL, Node.js 22 para testes existentes.

**Especificação:** `docs/security/crypto-quiz-encryption-design.md`

## Restrições globais

- Nenhuma migration deste plano será aplicada ao Supabase de produção.
- Não remover nem sobrescrever conteúdo legado durante esta etapa.
- Não enviar título, perguntas, respostas, DEK ou chave privada em texto aberto ao banco.
- A autorização deve derivar de `auth.uid()`; não confiar em IDs de usuário enviados pelo cliente.
- Novas operações cifradas devem usar somente a época ativa e confirmada.
- A sincronização geral permanece bloqueada.
- O servidor armazena envelopes, não senhas nem chaves de conteúdo em claro.
- A revogação remove acesso futuro pelo serviço, mas não apaga conteúdo que o criador já tenha descriptografado.

## Arquivos e responsabilidades

- Criar `docs/security/crypto-quiz-encryption-draft.sql`: colunas de envelopes, tabela de envelopes de chave, constraints, índices, RLS e RPCs.
- Criar `tests/security/crypto-quiz-encryption-test-setup.sql`: schema mínimo descartável com dois participantes e terceiro usuário.
- Criar `tests/security/crypto-quiz-encryption.sql`: testes de privacidade, autorização, épocas, atomicidade e compatibilidade legada.
- Atualizar `.github/workflows/crypto-epoch-schema-tests.yml`: aplicar o novo rascunho somente no PostgreSQL 17 descartável e executar a suíte.
- Atualizar `docs/security/crypto-quiz-encryption-design.md`: registrar contratos SQL e resultados verificados.
- Não alterar `js/features/couple/quiz.js` nesta etapa; a integração do cliente será uma etapa separada após o schema passar.

## Pontos de revisão obrigatórios

1. Resposta privada: somente o respondente lê o ciphertext e o envelope da própria chave.
2. Compartilhamento: o criador só lê após existir envelope endereçado a ele e os dois marcadores estarem ativos.
3. Revogação: remove o envelope do criador e limpa os marcadores na mesma transação; preserva o envelope do respondente.
4. Edição: uma resposta editada usa novo identificador de chave e revoga o envelope antigo na mesma operação.
5. Épocas: terceiro, membro revogado, reentrada com novo `joined_at` e época pendente não obtêm acesso.
6. Legado: registros antigos continuam preservados; novas gravações cifradas não podem exigir plaintext para validação no trigger.

---

## Tarefa 1 — Contratos de envelope e tabela de chaves

**Arquivos:**
- Criar: `tests/security/crypto-quiz-encryption-test-setup.sql`
- Criar: `tests/security/crypto-quiz-encryption.sql`
- Criar: `docs/security/crypto-quiz-encryption-draft.sql`

**Interfaces:**
- Envelope de conteúdo: objeto JSON com `version=1`, `algorithm=AES-GCM-256`, `epoch`, `iv` e `ciphertext`.
- Envelope de chave: `version`, `algorithm`, `epoch`, `key_id`, `sender_id`, `recipient_id` e `payload`.
- Tipos de envelope de chave: `respondent` e `creator`.

- [x] Escrever testes que rejeitam envelope malformado, época incorreta, chave endereçada a usuário diferente e metadados extras.
- [x] Executar no PostgreSQL 17 descartável e confirmar falha pelos motivos esperados.
- [x] Permitir NULL nos campos plaintext, mantendo os valores legados existentes; impor modo exclusivo: linha legada com plaintext e sem envelope OU linha nova cifrada com plaintext NULL e envelope completo.
- [x] Criar tabela separada de envelopes de chave com FKs compostas, unicidade por quiz/tipo/destinatário e constraints de formato.
- [x] Criar policies de SELECT que exponham ao respondente somente seu envelope e ao criador somente o envelope dele enquanto compartilhado.
- [x] Garantir que anon/authenticated não tenham INSERT, UPDATE ou DELETE direto na tabela de envelopes.
- [x] Reexecutar os testes e confirmar compatibilidade com linhas legadas.

**Validação da Tarefa 1:** PostgreSQL 17 descartável, workflow concluído com sucesso em 19/12/2026: [run 50481779615](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50481779615). O teste RED detectou a coluna ausente antes do schema; depois, schema, isolamento dos envelopes, armazenamento ciphertext-only, compatibilidade legada e suíte anterior de épocas/RLS passaram. Nenhuma migration foi aplicada em produção.

## Tarefa 2 — Criar quiz cifrado e salvar/editar resposta com atomicidade

**Arquivos:**
- Modificar: `docs/security/crypto-quiz-encryption-draft.sql`
- Modificar: `tests/security/crypto-quiz-encryption.sql`
- Criar: `docs/security/crypto-quiz-encrypted-rpcs-draft.sql`
- Criar: `tests/security/crypto-quiz-encrypted-rpcs.sql`

**Interface:**
- `public.create_couple_quiz_encrypted(p_quiz_id uuid, p_couple_id uuid, p_recipient_id uuid, p_crypto_epoch integer, p_title_envelope jsonb, p_questions_envelope jsonb) returns uuid`
- `public.save_couple_quiz_answer(p_quiz_id uuid, p_answers_envelope jsonb, p_respondent_key_envelope jsonb) returns void`
- O respondente é sempre `auth.uid()`; o criador e a época são derivados das linhas do banco.

- [x] Testar criação de quiz cifrado sem plaintext, remetente não membro, destinatário não membro, época antiga/pendente e envelopes inválidos.
- [x] Implementar `create_couple_quiz_encrypted`: derivar criador de `auth.uid()`, validar destinatário/membership snapshot, exigir época ativa e estado `keys_ready`, inserir `title`/`questions` como NULL e envelopes na mesma linha.
- [x] Testar gravação inicial, edição, respondente incorreto/terceiro, época pendente ou divergente e envelope inválido.
- [x] Implementar RPC SECURITY DEFINER com `search_path=''`, bloqueio das linhas do quiz/resposta e validação de associação/época ativa.
- [x] Inserir ou atualizar ciphertext e envelope do respondente na mesma transação.
- [x] Em edição, remover envelope antigo do criador e limpar os marcadores de compartilhamento na mesma transação.
- [x] Conceder EXECUTE somente a authenticated; retirar escrita direta das tabelas sensíveis.
- [x] Reexecutar todos os testes SQL.

**Validação da Tarefa 2:** [workflow PostgreSQL 17 — run 50482586807](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50482586807), concluído com sucesso em 19/12/2026. Os testes RED confirmaram a ausência inicial das RPCs; após a implementação passaram criação ciphertext-only, autorização de criador/destinatário, validação de época, gravação privada, edição com remoção do envelope do criador e rollback de entrada inválida. Nenhuma migration foi aplicada em produção.

## Tarefa 3 — Compartilhar e revogar atomicamente

**Arquivos:**
- Criar: `docs/security/crypto-quiz-sharing-rpcs-draft.sql`
- Criar: `tests/security/crypto-quiz-sharing-rpcs.sql`
- Criar: `tests/security/crypto-quiz-sharing-concurrency.sh`

**Interfaces:**
- `public.share_couple_quiz_answer(p_quiz_id uuid, p_creator_key_envelope jsonb) returns void`
- `public.revoke_couple_quiz_answer_share(p_quiz_id uuid) returns void`

- [x] Testar que compartilhar sem resposta ou sem envelope válido falha sem alterar dados.
- [x] Testar que o respondente não consegue endereçar a chave a terceiro.
- [x] Testar que falha de constraint/RPC não deixa envelope e marcadores divergentes.
- [x] Implementar compartilhamento: validar respondente, criador e época; inserir envelope do criador; atualizar ambos os marcadores na mesma transação.
- [x] Implementar revogação: excluir somente o envelope do criador; limpar os dois marcadores; preservar ciphertext e envelope do respondente.
- [x] Testar concorrência entre edição, compartilhamento e revogação em três rodadas concorrentes.
- [x] Reexecutar a suíte completa.

**Validação da Tarefa 3:** [workflow PostgreSQL 17 — run 50483345115](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50483345115), concluído com sucesso em 19/12/2026. A suíte validou compartilhamento com consentimento, rejeição de envelope inválido/quiz sem resposta, RLS do criador, revogação idempotente inclusive durante rotação e preservação da chave do respondente. O teste concorrente executou edição, compartilhamento e revogação em três rodadas, mantendo as invariantes de ciphertext, chave do respondente e marcadores.

## Tarefa 4 — Integração no CI e documentação

**Arquivos:**
- Modificar: `.github/workflows/crypto-epoch-schema-tests.yml`
- Modificar: `docs/security/crypto-quiz-encryption-design.md`

- [x] Incluir o novo setup, drafts, testes SQL e teste concorrente no workflow PostgreSQL 17 descartável.
- [x] Executar workflow e conferir cada passo e logs.
- [x] Documentar limitações e resultados reais, sem declarar criptografia E2E ativa.
- [x] Confirmar que nenhuma migration de produção, dado real ou deploy foi alterado.

**Validação da Tarefa 4:** workflow completo [run 50483345115](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50483345115) passou em PostgreSQL 17 descartável, incluindo os testes de schema, épocas, membership, RLS, RPCs de criação/salvamento/compartilhamento/revogação e concorrência. A documentação foi atualizada. O trabalho permanece em rascunho na branch de desenvolvimento; nenhuma migration de produção, registro real ou deploy foi alterado.\n\n## Critério de conclusão desta etapa

A etapa termina somente quando as três RPCs, RLS, constraints, privacidade, revogação, concorrência e compatibilidade legada passarem no PostgreSQL 17 descartável. Isso valida o protótipo de banco, não a integração de navegador, nem a criptografia ponta a ponta em produção.
