# Pareamento E2E e épocas criptográficas — desenho

**Status:** proposta para aprovação. Este documento não autoriza migrations, deploy, integração de sincronização ou alterações no Supabase de produção.

## Objetivo

Estabelecer confiança criptográfica verificável entre os aparelhos dos dois participantes da Central de Casal. O Supabase pode transportar chaves públicas, fingerprints, envelopes cifrados e estado mínimo, mas nunca recebe chaves privadas, a chave de dados da época em claro ou conteúdo pessoal descriptografado.

## Decisão aprovada pelo usuário

Adotar o pareamento rigoroso: quando uma nova época exigir estabelecer confiança entre aparelhos, cada participante confere a fingerprint do outro por um canal independente e confirma explicitamente. A ativação da época exige as duas confirmações. A experiência pode exigir passos extras; a prioridade é a segurança dos dados.

## Abordagens consideradas

1. **Identidades ECDH permanentes reutilizadas:** menos etapas e menos material de chave, mas reduz o isolamento entre épocas e torna a rotação/reentrada mais delicada.
2. **Chaves ECDH novas por época, com confirmação mútua:** cria uma fronteira criptográfica por época e permite que saída/reentrada invalide a confiança anterior. Exige mais fluxo de interface e gerenciamento de envelopes. **Escolhida**, pois oferece melhor isolamento e corresponde ao rascunho de schema existente.
3. **Uma única chave compartilhada sem épocas:** descartada porque não permite revogação criptográfica adequada para dados futuros após saída/reentrada.

## Fluxo proposto

1. Um participante inicia uma época no servidor. A função cria um snapshot dos membros ativos, incluindo a geração de associação (joined_at), e marca a época como pendente.
2. Cada aparelho gera um par ECDH P-256 exclusivo para aquela época. A chave privada fica no IndexedDB cifrado pelo cofre pessoal; somente a chave pública JWK e sua fingerprint são publicadas.
3. Cada participante recupera a chave pública da outra pessoa e confere a fingerprint por canal independente. A interface mostra claramente qual participante e qual época estão sendo confirmados.
4. Cada participante registra uma confirmação dirigida à chave pública exata da outra pessoa. A confirmação é vinculada ao casal, à época, ao usuário e à fingerprint; não existe campo booleano confiado ao cliente.
5. Depois das duas confirmações, um aparelho cria uma DEK aleatória AES-GCM-256 para a época e a protege em envelope destinado ao outro participante, usando ECDH da época + HKDF-SHA-256. O remetente guarda a mesma DEK no cofre local. O destinatário abre o envelope e salva a DEK no cofre local.
6. Ambos verificam que conseguem usar a DEK para autenticar um desafio de teste vinculado ao casal e à época. A época só pode ser ativada quando o servidor confirma snapshot inalterado, duas fingerprints confirmadas e envelopes necessários presentes.
7. A ativação significa apenas keys_ready; não libera sincronização. A sincronização geral permanece bloqueada até que armazenamento, autorização, migração e validação ciphertext-only sejam concluídos separadamente.

## Regras de segurança

- Chaves privadas ECDH de época nunca saem do aparelho e são armazenadas somente cifradas pelo cofre pessoal.
- Chaves públicas, fingerprints e envelopes são vinculados a casal, época, remetente e destinatário.
- A chave de época é aleatória e distinta das chaves de identidade e das chaves de épocas anteriores.
- Uma época pendente não pode ser ativada com membro, fingerprint, chave pública ou envelope ausente/incompatível.
- Se a associação mudar durante a preparação, a ativação falha; a época pendente deve poder ser abortada com segurança e uma nova iniciada.
- Saída/reentrada invalida o snapshot anterior. A nova associação nunca recebe automaticamente chaves de época anteriores.
- A revogação impede acesso futuro pelo serviço, mas não apaga conteúdo que alguém já tenha descriptografado ou copiado.
- O servidor não deve receber plaintext, DEK em claro, senha mestra ou chave privada.
- O status keys_ready não é autorização suficiente para sincronizar registros; cada operação futura deverá validar época e membership no servidor.
- O modo de um único participante deve permanecer seguro: o envelope de auto-recuperação precisa ser protegido pelo cofre pessoal, sem fingir que ECDH entre duas identidades distintas ocorreu.

## Descobertas da auditoria que o plano precisa corrigir

- A interface atual em js/features/couple/couple-connection.js cadastra e exibe fingerprints, mas não registra confirmação mútua nem executa o handshake de época.
- js/services/secure-identity.js usa uma identidade ECDH duradoura; ela não deve ser confundida com a nova chave ECDH exclusiva da época.
- js/services/secure-epoch-vault.js já salva e abre DEKs de época no cofre pessoal, mas não cria/guarda o par ECDH da época nem coordena o protocolo completo.
- js/services/secure-records.js cria DEKs e envelopes, porém wrapEpochKey exige remetente e destinatário diferentes; o caminho de um único participante precisa de envelope de auto-recuperação separado.
- docs/security/crypto-epoch-schema-draft.sql já define snapshot, chaves públicas, envelopes, confirmações e ativação, mas não fornece uma RPC explícita para abortar uma época pendente. A implementação deve acrescentar e testar essa recuperação antes de depender do fluxo.
- O rascunho permite inserções diretas controladas por RLS para chaves, envelopes e confirmações. Antes de qualquer uso real, será necessário provar imutabilidade/ausência de substituição e impedir que registros já confirmados sejam alterados ou duplicados de forma ambígua.
- O desenho de arquitetura anterior dizia para evitar um sistema geral de épocas; esta decisão substitui essa orientação para permitir isolamento real em saída/reentrada.

## Escopo da primeira implementação

- Implementar apenas o protocolo de pareamento e preparação/ativação de época, com testes JavaScript e PostgreSQL 17 descartável.
- Atualizar documentação e CI.
- Não integrar quizzes nem registros compartilhados nesta etapa.
- Não aplicar migrations ao Supabase real, não fazer deploy e não liberar sincronização.
- Preservar dados legados e o bloqueio CC_SECURE_MODE.

## Critérios de aceitação

- Dois aparelhos com chaves de época distintas derivam a mesma chave de wrapping apenas após validação da fingerprint e confirmação mútua.
- Fingerprint divergente, chave pública substituída, chave privada incompatível, envelope destinado a outro usuário, época antiga e membro revogado são rejeitados.
- A época não ativa se faltar qualquer confirmação ou envelope exigido.
- Falha parcial pode ser abortada sem deixar a época pendente bloqueando o casal indefinidamente.
- Mudança de membership durante o handshake invalida a ativação.
- O envelope e a DEK nunca aparecem em claro no servidor ou nos logs de teste.
- Testes cobrem também o caso de um único participante, sem usar ECDH entre a mesma identidade.
- Todos os testes rodam em ambiente descartável; nenhuma ação é feita em produção.

## Fora do escopo

- Sincronização de registros ou quizzes.
- Migração/remoção de dados legados.
- Ativação de sync, deploy ou migration em produção.
- Garantir proteção contra aparelho comprometido, captura de tela, cópias já abertas ou metadados inevitáveis.
