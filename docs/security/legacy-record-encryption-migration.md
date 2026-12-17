# Migração segura dos registros legados para criptografia ponta a ponta

Status: desenho técnico; nenhuma alteração em dados de produção foi executada.

## Estado confirmado do banco

A tabela `public.couple_records` atualmente:
- aceita somente os tipos `alert`, `wellbeing`, `note`, `idea`, `mood`, `cycle_history` e `libido`;
- exige `data` como objeto JSON;
- limita `record_key` a 1–160 caracteres;
- possui unicidade em `(couple_id, record_type, record_key)`;
- exige `revision > 0`.

O trigger `private.stamp_shared_row()` também protege campos de identidade durante UPDATE. A lógica atual de sincronização usa `record_type:record_key` como chave local para snapshot, outbox, revisão e conflitos.

## Decisão de compatibilidade

Não usar um tipo genérico `sealed`. Manter o tipo original do registro e colocar o envelope AES-GCM em `data`. Para libido, manter somente `data.role` como metadado mínimo em claro, pois o trigger de consentimento do banco depende dele. Todo o restante do conteúdo permanece cifrado.

A validação de envelopes foi preparada em `20261217010000_validate_encrypted_shared_records.sql`; os testes executados em PostgreSQL descartável passaram, inclusive compatibilidade com payloads antigos e consentimento de libido em INSERT e UPDATE. Essa migração ainda não foi aplicada em produção.

## Bloqueio que impede uma conversão ingênua

O identificador legado pode conter informação derivada de datas ou do conteúdo. O cliente criptografado usa UUID opaco. Porém, a identidade do registro é protegida por trigger e também participa da chave única. Portanto, não se deve simplesmente enviar UPDATE alterando `record_key` nem tentar inserir o UUID antes de resolver a linha antiga: isso pode falhar, duplicar registros ou quebrar a referência de revisão.

## Fluxo de migração proposto

1. **Congelar escrita/sync durante a conversão:** impedir push, pull, exclusões e resolução de conflitos para o casal enquanto a migração estiver em andamento.
2. **Exigir os dois dispositivos preparados:** ambos com cofre desbloqueado, chaves públicas registradas e fingerprints confirmados por canal independente; a chave da época precisa estar disponível nos aparelhos autorizados.
3. **Inventariar sem expor conteúdo:** obter contagem por categoria, quantidade de registros ativos/excluídos, duplicidades e revisões. Não registrar payloads em logs.
4. **Converter por lote e com controle de revisão:** ler cada linha legada autenticada, cifrar no cliente com AAD vinculada ao casal, época, categoria e UUID opaco; enviar uma operação de migração específica que valide membership, revisão esperada, consentimento de libido e ausência de colisão.
5. **Manter tombstones:** registros com `deleted_at` também precisam ter seus dados cifrados e sua identidade opaca preservada; não apagar histórico de exclusão.
6. **Verificação independente:** comparar contagens, IDs opacos, revisões e hashes de conteúdo após descriptografia local; não declarar concluído apenas porque o servidor aceitou as atualizações.
7. **Só então habilitar push/pull criptografados:** usar estado local cifrado no IndexedDB para outbox, snapshots, revisões, conflitos e resoluções. O modo legado continua bloqueado no modo seguro.
8. **Rollback seguro:** antes de cada lote, manter checkpoint cifrado local e registrar quais linhas foram convertidas. Nunca regravar conteúdo em claro como rollback automático.

## Operação SQL que ainda precisa ser projetada e testada

Uma RPC de conversão restrita deve:
- exigir `auth.uid()` e membership ativo no casal;
- receber apenas IDs de linha, revisão esperada, novo UUID, envelope e metadados mínimos;
- validar categoria, envelope, época e papel de libido;
- confirmar que a linha ainda está na revisão esperada;
- impedir colisão da chave única;
- atualizar a identidade e o envelope de forma atômica, preservando `id`, `created_by`, auditoria e `deleted_at`;
- impedir que o cliente escolha outro casal ou altere autoria;
- ser idempotente para repetição segura após falha de rede;
- não expor payload legado em mensagens de erro ou logs.

Antes de aplicar qualquer DDL em produção, essa RPC precisa de testes de autorização, concorrência, repetição, falha parcial, registros excluídos e consentimento de libido. A autorização anterior para criar tabelas de chaves não cobre esta migração.
