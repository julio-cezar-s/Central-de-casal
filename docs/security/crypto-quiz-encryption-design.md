# Design: criptografia ponta a ponta dos quizzes

Status: desenho técnico; **não aplicar em produção**. Nenhum dado, migration, tela ou fluxo atual é alterado por este documento.

## 1. Estado atual confirmado

As migrations atuais criam:

- `couple_quizzes.title` como texto e `couple_quizzes.questions` como JSONB.
- `couple_quiz_answers.answers` como JSONB.
- O trigger `private.validate_couple_quiz_answer()` lê `questions` em claro para comparar IDs e validar respostas.
- O destinatário salva a resposta e, ao compartilhar, o cliente faz duas atualizações separadas: `couple_quiz_answers.shared_at` e `couple_quizzes.answers_shared_at`.
- A policy de leitura permite ao criador ler respostas somente quando ambos os marcadores de compartilhamento estão ativos.

Consequências: o conteúdo de quizzes está em texto no banco; a validação atual não pode permanecer após a criptografia; e o compartilhamento/revogação atual não é atômico.

## 2. Modelo criptográfico

### Quiz (título e perguntas)

- O título e o objeto completo de perguntas são serializados juntos ou em envelopes separados, cifrados com AES-GCM-256 pela DEK da época ativa do casal.
- A AAD vincula cada envelope a `couple_id`, `quiz_id`, `crypto_epoch`, categoria (`quiz-title` ou `quiz-questions`) e versão do formato.
- O servidor recebe somente envelope, época e metadados indispensáveis ao fluxo.
- O cliente valida antes de cifrar: título 1–80 caracteres; 1–15 perguntas; IDs únicos; texto 1–300 caracteres; opções e tipo de pergunta dentro da allowlist.

### Resposta (privada por padrão)

- Cada resposta enviada recebe uma DEK aleatória exclusiva para aquele conteúdo.
- O texto das respostas é cifrado com AES-GCM-256. A AAD vincula `couple_id`, `quiz_id`, `responder_id`, `crypto_epoch` e versão.
- A DEK da resposta recebe um envelope separado para o próprio respondente, protegido pela DEK pessoal do cofre. Esse envelope é o único disponível inicialmente.
- O servidor não recebe a DEK da resposta nem o texto em claro.
- Ao compartilhar, o aparelho do respondente cria um segundo envelope da mesma DEK, destinado à identidade do criador do quiz. O envelope do criador só pode ser inserido por uma operação autenticada do próprio respondente.
- Ao revogar, uma operação atômica remove o envelope do criador e desativa os marcadores de compartilhamento. O envelope do respondente permanece.
- Uma resposta editada depois da revogação deve usar uma nova DEK de resposta. Isso impede que uma cópia antiga da chave do criador abra o novo conteúdo.

Limite criptográfico importante: se o criador já abriu ou copiou uma resposta enquanto ela estava compartilhada, o servidor não pode fazê-lo esquecer. Revogar impede novos acessos pelo serviço e remove o envelope remoto, mas não apaga conhecimento nem cópias já obtidas.

## 3. Estrutura de armazenamento proposta

Manter os campos legados durante a migração, permitir NULL nos campos plaintext e impor modos de armazenamento exclusivos: linha legada com plaintext e sem envelopes, ou linha E2E com plaintext NULL e envelopes completos. Não duplicar plaintext e ciphertext na mesma linha. Adicionar:

- `couple_quizzes.crypto_epoch`
- `couple_quizzes.title_envelope`
- `couple_quizzes.questions_envelope`
- `couple_quiz_answers.crypto_epoch`
- `couple_quiz_answers.answers_envelope`
- Tabela `couple_quiz_answer_key_envelopes`, com chave por `(quiz_id, recipient_user_id)`, destinatário, tipo de envelope (`respondent` ou `creator`), versão e envelope cifrado.

A tabela separada de envelopes permite que RLS revele ao respondente somente seu envelope e ao criador somente o envelope destinado a ele, enquanto o compartilhamento estiver ativo. Não armazenar as duas chaves embrulhadas em uma coluna JSON que o criador possa ler junto com a resposta.

Os campos plaintext antigos só podem ser removidos em uma etapa posterior, depois de migração e verificação de todos os quizzes. O cutover final deverá rejeitar novos inserts/updates que preencham os campos plaintext.

## 4. Operações servidoras necessárias

Substituir os INSERTs/UPDATEs diretos de conteúdo e as duas atualizações de compartilhamento por RPCs transacionais:

1. `create_couple_quiz_encrypted(p_quiz_id, p_couple_id, p_recipient_id, p_crypto_epoch, p_title_envelope, p_questions_envelope)` — recebe um UUID do quiz gerado criptograficamente pelo cliente para vincular a AAD antes da cifra; deriva o criador de `auth.uid()`, valida ambos os membros e o snapshot `joined_at`, exige época ativa/`keys_ready` e grava `title`/`questions` como NULL.
2. `save_couple_quiz_answer(p_quiz_id, p_answers_envelope, p_respondent_key_envelope)`
   - Exige `auth.uid() = recipient_id` do quiz e época ativa/`keys_ready`.
   - Salva apenas ciphertext e envelope da chave endereçado ao respondente.
   - Em edição, remove o envelope anterior do criador e limpa os marcadores de compartilhamento na mesma transação.
   - O banco valida o formato e a época, sem ler o conteúdo.

3. `share_couple_quiz_answer(p_quiz_id, p_creator_key_envelope)`
   - Exige `auth.uid() = recipient_id` do quiz.
   - Exige associação ativa, resposta existente, época autorizada e envelope com formato/tamanho válidos.
   - Insere ou substitui somente o envelope endereçado ao criador.
   - Atualiza `shared_at` na resposta e `answers_shared_at` no quiz na mesma transação.
   - Falha integralmente se qualquer etapa falhar.

4. `revoke_couple_quiz_answer_share(p_quiz_id)`
   - Exige `auth.uid() = recipient_id`.
   - Remove o envelope destinado ao criador.
   - Limpa os dois marcadores de compartilhamento na mesma transação.
   - Não remove o envelope do respondente nem o ciphertext.

O cliente não deve ter permissão para inserir, atualizar ou excluir diretamente envelopes de chave. RPCs devem usar `SECURITY DEFINER`, `search_path = ''`, validar `auth.uid()` e ter EXECUTE concedido somente a `authenticated`. Não confiar em IDs de usuário fornecidos pelo navegador.

## 5. RLS e metadados

- Quiz: somente criador e destinatário ativos, com acesso condicionado à época criptográfica.
- Resposta: respondente sempre pode ler; criador só pode ler quando o compartilhamento estiver ativo e o envelope destinado a ele existir.
- Envelope de chave: respondente lê seu próprio envelope; criador lê somente o envelope endereçado a ele enquanto compartilhado.
- Escrita de envelope de criador ocorre exclusivamente pela RPC de compartilhamento.
- A leitura continua sujeita ao snapshot de associação da época; reentrada não recupera acesso a épocas antigas.
- A época usada para novos quizzes/respostas deve ser a época corrente ativa. Época pendente ou em rotação não pode receber gravações.

RLS e envelopes criptográficos são camadas complementares. Não basta ocultar a resposta por policy se a chave de descriptografia já foi entregue ao criador.

## 6. Validação

O trigger atual que lê as perguntas e compara os campos da resposta deve ser substituído no cutover por validação estrutural:

- Envelope JSON objeto com conjunto exato de campos.
- Versão e algoritmo permitidos.
- Época positiva e vinculada ao casal.
- IV de 96 bits codificado em base64url e ciphertext dentro do limite.
- Identidade, época, quiz e destinatários coerentes com a linha.
- Sem conteúdo plaintext em novas gravações.

A validação semântica (IDs de perguntas, quantidade de respostas, tipos, limites de texto e opções) ocorre no cliente depois de descriptografar e antes de cifrar. O banco não pode provar que o conteúdo cifrado corresponde às perguntas sem conhecer o plaintext; isso é uma limitação intencional de E2E.

## 7. Migração segura

1. Criar schema e RPCs em PostgreSQL descartável, com dados fictícios.
2. Testar RLS para respondente, criador, membro revogado e terceiro.
3. Testar atomicidade de compartilhar/revogar, falhas parciais, envelope incorreto, época antiga e concorrência.
4. Implementar no cliente validação, cifra, abertura e gestão dos envelopes.
5. Migrar cada quiz/resposta somente no dispositivo autorizado, preservando os dados legados até verificar a cópia cifrada.
6. Migrar as perguntas e respostas sem jamais enviar plaintext à RPC de migração.
7. Só então planejar um cutover que remova plaintext e altere policies/triggers.

## 8. Bloqueios atuais

- `js/features/couple/quiz.js` ainda seleciona e grava `title`, `questions` e `answers` em claro; criação manual e packs precisam chamar `create_couple_quiz_encrypted` após cifrar no cliente.
- O fluxo atual de compartilhar/revogar usa duas chamadas separadas e precisa ser substituído por RPC atômica.
- O schema de épocas e as policies de acesso ainda são rascunhos testados somente em PostgreSQL descartável.
- Nenhuma migration de quiz cifrado foi aplicada à produção.
- A sincronização geral continua bloqueada em modo seguro; este trabalho não deve remover essa barreira.

## 9. Validação do primeiro rascunho SQL

Em 19/12/2026, o workflow [Crypto epoch schema draft tests — run 50481779615](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50481779615) concluiu com sucesso em PostgreSQL 17 descartável. Passaram: teste RED da ausência inicial dos campos; aplicação do schema de quiz; armazenamento ciphertext-only sem duplicar plaintext; isolamento RLS dos envelopes; bloqueio de escrita direta; validação de envelope/época; compatibilidade das linhas legadas; e os testes anteriores de épocas, membership e acesso por época. Isso valida apenas o protótipo isolado. Não houve migration de produção, alteração de dados reais, deploy ou ativação de sync.

## 10. Validação das RPCs de criação e resposta

Em 19/12/2026, o workflow [Crypto epoch schema draft tests — run 50482586807](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50482586807) concluiu com sucesso em PostgreSQL 17 descartável. Foram validados os contratos de criação com UUID do cliente para AAD, autorização por `auth.uid()`, membros e snapshot da época, gravação ciphertext-only, resposta privada, edição com remoção do envelope anterior do criador e rollback de envelopes inválidos. A validação não significa integração de navegador nem ativação em produção.

## 11. Validação de compartilhamento, revogação e concorrência

Em 19/12/2026, o workflow [Crypto epoch schema draft tests — run 50483345115](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50483345115) concluiu com sucesso em PostgreSQL 17 descartável. Os testes cobriram quiz sem resposta, envelope de destinatário incorreto, consentimento do respondente, leitura RLS pelo criador somente após compartilhar, revogação idempotente durante rotação, exclusão física do envelope do criador e preservação do envelope do respondente. O teste concorrente executou edição, compartilhamento e revogação em três rodadas paralelas, verificando que ciphertext, chave do respondente e marcadores permaneceram consistentes.

Esses resultados validam somente o protótipo SQL isolado. Nenhuma migration foi aplicada ao Supabase de produção, nenhum registro real foi migrado e a sincronização E2E permanece bloqueada.

## 12. Critérios de aceitação

- Banco e realtime não recebem título, perguntas ou respostas em texto claro após o cutover.
- Criador não consegue abrir respostas antes de compartilhar.
- Ao compartilhar, só o envelope destinado ao criador é disponibilizado.
- Ao revogar, o envelope do criador é removido atomicamente; o envelope do respondente permanece.
- Falha em qualquer etapa de compartilhamento/revogação não deixa marcadores e envelopes divergentes.
- Reentrada, época pendente, usuário revogado e terceiro não conseguem ler dados.
- Cliente antigo não consegue gravar plaintext depois do cutover.
- Migração interrompida preserva a única cópia recuperável.
