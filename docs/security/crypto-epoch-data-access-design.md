# Projeto de controle de acesso por época para registros e quizzes

**Status: desenho técnico; não aplicar em produção.**  
Data da inspeção: 17/12/2026. Banco de produção permanece sem alterações nesta etapa.

## 1. Estado atual confirmado

### Registros compartilhados

- A tabela public.couple_records usa couple_id, record_type, record_key, data, revision, created_by, updated_by e deleted_at.
- A policy couple_records_select_for_members autoriza leitura a qualquer membro relacional ativo do casal.
- As policies de INSERT e UPDATE também usam somente private.is_active_couple_member(couple_id).
- O validador aditivo 20261217010000_validate_encrypted_shared_records.sql aceita envelopes AES-GCM, mas ainda preserva a branch legada em texto aberto e não valida a época contra uma tabela de épocas.
- O RPC de migração legado atual não possui coluna crypto_epoch e não atualiza o epoch do registro.

### Quizzes

- public.couple_quizzes mantém title e questions em texto/JSON legível. A leitura é limitada a criador e destinatário enquanto ambos são membros ativos.
- public.couple_quiz_answers mantém answers em JSON legível. O respondente lê a própria resposta; o criador só lê depois do compartilhamento explícito, e a policy atual também verifica answers_shared_at.
- O trigger de validação das respostas consulta as perguntas em texto aberto para validar chaves e quantidade de respostas.
- O compartilhamento pode ser revogado, mas o modelo atual ainda não protege o conteúdo com envelopes criptográficos.

## 2. Regra central de acesso

A autorização futura não pode depender apenas de revoked_at IS NULL.

Cada registro compartilhado deve apontar para uma época criptográfica. O acesso exige simultaneamente:

1. usuário autenticado;
2. vínculo atual não revogado;
3. joined_at atual igual ao snapshot member_joined_at daquela época;
4. época não pendente;
5. política específica do tipo de conteúdo.

A comparação de joined_at impede que uma conta que saiu e voltou herde a autorização de uma associação anterior.

### Função de leitura proposta

Criar uma função interna private.cc_can_read_crypto_epoch(couple_id, epoch) que confirme o snapshot e permita ler épocas active, rotation_required ou retired, mas nunca pending.

- rotation_required e retired continuam legíveis apenas para membros originais ainda ativos, para permitir a recriptografia do histórico.
- A época pending não libera leitura.
- A reentrada não reabre a época antiga porque o joined_at já não corresponde.
- A época nova só libera conteúdo depois de ativada e de existir envelope para cada participante.

A função deve ficar no schema privado, com search_path vazio, auth.uid() e EXECUTE apenas para os papéis necessários às policies. Não deve confiar em IDs de usuário enviados pelo cliente.

## 3. Registros compartilhados

Adicionar crypto_epoch integer a public.couple_records, inicialmente nullable para permitir migração controlada.

### Leitura

Substituir a policy couple_records_select_for_members por uma policy baseada em private.cc_can_read_crypto_epoch(couple_id, crypto_epoch).

A policy antiga precisa ser removida; policies permissivas de RLS são combinadas por OR e poderiam manter o acesso antigo aberto.

Linhas com crypto_epoch IS NULL ficam sem leitura pela policy nova. Por isso, a substituição só pode acontecer depois do plano de backfill estar pronto e validado.

### Escrita

No cutover, INSERT/UPDATE direto pelo cliente deve ser bloqueado até que o cliente envie envelopes e o servidor valide a época ativa. Não basta adicionar uma policy de membro ativo.

A validação de escrita deverá exigir:
- crypto_epoch igual à época ativa no estado do casal;
- estado keys_ready;
- usuário pertencente ao snapshot dessa época;
- envelope com data.epoch = crypto_epoch;
- categoria e metadados permitidos;
- nenhuma gravação em texto aberto.

O RPC de migração deverá receber a época de destino, validar a época de origem e destino, validar revisão e membership, e atualizar record_key, data e crypto_epoch atomicamente. O cliente só envia ciphertext; o servidor nunca recebe plaintext.

### Backfill e recriptografia

- Na primeira época, após as chaves serem confirmadas, os registros legados sem época recebem uma época inicial definida pelo processo de migração.
- Depois de uma saída/reentrada, registros antigos continuam associados à época anterior.
- O membro remanescente, ainda pertencente ao snapshot antigo, pode ler e recriptografar o histórico.
- O membro que retorna não pode ler esses registros até a recriptografia para uma época nova em que esteja incluído e as chaves tenham sido confirmadas.
- O cutover de RLS não deve ocorrer se houver linha sem época, ciphertext inválido ou registro que não tenha sido contabilizado.

## 4. Quizzes: separar metadados de conteúdo

Não transformar o quiz inteiro em um blob sem preservar a privacidade das respostas.

### Perguntas e título

O título e as perguntas são conteúdo compartilhado. A futura estrutura deve armazená-los em um envelope AES-GCM ligado a couple_id, quiz_id e crypto_epoch.

Os campos de autoria, destinatário, datas e estado de compartilhamento podem permanecer como metadados mínimos. O servidor não deve receber texto das perguntas depois do cutover.

A migração deve substituir a constraint que exige questions como array em texto aberto e adaptar o trigger de validação para validar somente o envelope e os metadados necessários.

### Respostas privadas

A resposta continua privada por padrão:
- conteúdo cifrado com uma chave de conteúdo por resposta;
- chave de conteúdo protegida pelo cofre pessoal do respondente;
- envelope adicional para o criador só é criado após consentimento explícito;
- revogação remove o envelope de acesso do criador, sem apagar a resposta do respondente.

A policy de SELECT deve exigir private.cc_can_read_crypto_epoch e, além disso, manter a regra de propriedade/compartilhamento explícito. O criador não pode ler a resposta apenas por ser membro do casal.

### Escrita e validação

Os triggers atuais que leem questions e answers em texto aberto precisam ser substituídos por RPCs de escrita que validem:
- identidade autenticada e membership;
- epoch ativo;
- envelope e AAD/contexto;
- vínculo entre quiz, destinatário e respondente;
- consentimento explícito para o envelope do criador.

O servidor não consegue validar semanticamente o texto cifrado das respostas; essa validação deve ocorrer no cliente antes da cifragem e por testes do formato do envelope no servidor.

## 5. Ordem segura de implantação futura

1. Aplicar e validar o schema de épocas e a integração atômica de membership em ambiente descartável.
2. Criar função de autorização por época e testes RLS isolados.
3. Acrescentar colunas de época e constraints aditivas sem substituir ainda as policies existentes.
4. Criar RPCs de migração de registros e de quizzes, com revisão otimista e bloqueios por casal.
5. Implementar cliente para cifrar/abrir perguntas, respostas e registros; manter sync pausado.
6. Fazer preview e contagem de todas as linhas legadas, incluindo soft-deleted.
7. Executar migração em lotes, com retomada idempotente e auditoria; não apagar cópias locais legadas.
8. Verificar que não há registros sem época, payloads inválidos ou conteúdo aberto restante.
9. Em uma única migration transacional de cutover, remover as policies antigas permissivas, habilitar as novas policies por época e bloquear escrita em texto aberto.
10. Testar em dois dispositivos reais, incluindo saída, reentrada, rotação, compartilhamento/revogação de resposta e recuperação.
11. Só depois considerar remover o guard de sincronização; isso exige aprovação explícita e testes completos.

## 6. Testes obrigatórios antes de qualquer produção

- Membro atual do snapshot lê registro da época correspondente.
- Usuário revogado não lê nenhuma época, mesmo que seja autor do registro.
- Conta reativada com novo joined_at não lê épocas antigas.
- Membro remanescente lê registros antigos para recriptografar.
- Época pending não libera registros.
- Época nova só libera linhas migradas após ativação.
- crypto_epoch nulo, divergente de data.epoch ou inexistente é rejeitado.
- INSERT/UPDATE direto com plaintext é rejeitado no cutover.
- Criador do quiz não lê respostas privadas sem consentimento.
- Respondente continua lendo a própria resposta após revogar o compartilhamento.
- Criador perde leitura quando o compartilhamento é revogado.
- Participante reingressante não lê perguntas/respostas da associação anterior.
- Duas operações concorrentes de saída/aprovação não deixam estado e membership divergentes.
- Falha em qualquer etapa da migração reverte apenas o lote corrente e preserva os lotes já confirmados.

## 7. Limites conhecidos

RLS impede novas leituras no servidor, mas não apaga plaintext que alguém já tenha baixado, copiado ou capturado anteriormente. Revogar um envelope impede novos acessos criptográficos, não apaga conhecimento prévio.

**Nenhuma migration de dados, policy, trigger ou RPC deste desenho foi aplicada ao Supabase de produção.** A sincronização permanece pausada pelo guard existente.
