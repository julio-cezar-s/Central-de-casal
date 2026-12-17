# Compatibilidade do banco com registros criptografados

Status: **rascunho técnico; não aplicado ao Supabase de produção**.

## Objetivo

Permitir que `couple_records.data` receba envelopes AES-GCM sem remover as validações atuais nem quebrar registros legados em texto claro.

A categoria continua em `record_type` (`alert`, `wellbeing`, `note`, `idea`, `mood`, `cycle_history`, `libido`). Isso expõe somente a categoria, não os campos privados. É uma escolha deliberada para manter compatibilidade com a chave única, o transporte atual e o gatilho de consentimento de libido.

Para registros de libido, `data.role` permanece como metadado mínimo. O gatilho existente exige que esse papel corresponda ao participante autenticado e que `libido_share_enabled = true`. Data e valor ficam dentro do ciphertext.

## Formato do envelope

Para tipos diferentes de libido:

```json
{
  "version": 1,
  "algorithm": "AES-GCM-256",
  "epoch": 1,
  "iv": "<base64url de 12 bytes>",
  "ciphertext": "<base64url do ciphertext com tag GCM>"
}
```

Para libido, acrescenta-se apenas `role`:

```json
{
  "version": 1,
  "algorithm": "AES-GCM-256",
  "epoch": 1,
  "iv": "<base64url de 12 bytes>",
  "ciphertext": "<base64url do ciphertext com tag GCM>",
  "role": "ela"
}
```

Não enviar data, hora, valor, nota, motivo, necessidade ou qualquer outro campo em claro.

## Mudança proposta no validador

A função abaixo é um **trecho de migração proposto**, não deve ser executado isoladamente. Ela acrescenta um caminho de validação para envelopes e mantém o validador legado integralmente para os registros atuais em texto claro.

O caminho criptografado deve ser inserido logo depois das declarações da função atual `private.validate_couple_record_payload()`, antes do bloco `if new.record_type not in (...)`:

```sql
  -- Compatibilidade aditiva: aceitar envelope autenticado sem remover
  -- a validação detalhada dos registros legados em texto claro.
  if new.data ? 'ciphertext' then
    if not (new.data ?& array['version','algorithm','epoch','iv','ciphertext'])
       or new.data->'version' <> '1'::jsonb
       or new.data->>'algorithm' <> 'AES-GCM-256'
       or pg_catalog.jsonb_typeof(new.data->'epoch') <> 'number'
       or (new.data->>'epoch') !~ '^[1-9][0-9]{0,9}$'
       or (new.data->>'epoch')::numeric > 2147483647
       or pg_catalog.jsonb_typeof(new.data->'iv') <> 'string'
       or (new.data->>'iv') !~ '^[A-Za-z0-9_-]{16}$'
       or pg_catalog.jsonb_typeof(new.data->'ciphertext') <> 'string'
       or (new.data->>'ciphertext') !~ '^[A-Za-z0-9_-]{22,349548}$'
    then
      raise exception 'Invalid encrypted shared record envelope'
        using errcode = '22023';
    end if;

    if new.record_type = 'libido' then
      if (new.data - array['version','algorithm','epoch','iv','ciphertext','role']) <> '{}'::jsonb
         or pg_catalog.jsonb_typeof(new.data->'role') is distinct from 'string'
         or new.data->>'role' not in ('ela','ele') then
        raise exception 'Invalid encrypted libido envelope metadata'
          using errcode = '22023';
      end if;
    else
      if (new.data - array['version','algorithm','epoch','iv','ciphertext']) <> '{}'::jsonb then
        raise exception 'Unsupported field in encrypted shared record envelope'
          using errcode = '22023';
      end if;
    end if;

    return new;
  end if;
```

### Por que o gatilho de consentimento permanece válido

`private.validate_libido_sharing_consent()` já consulta `new.data->>'role'`, compara com `couple_members.person_role` e exige `libido_share_enabled = true`. O envelope de libido preserva somente esse campo público. Não é necessário desativar nem enfraquecer o gatilho.

## Compatibilidade e implantação segura

1. Registros legados sem `ciphertext` continuam passando pelo validador antigo, sem reescrita ou migração automática.
2. A categoria permanece igual, então a chave única `(couple_id, record_type, record_key)` e as consultas de revisão continuam compatíveis.
3. A função SQL valida formato, tamanho e metadados do envelope. Não consegue validar o conteúdo interno cifrado; essa validação deve ocorrer no cliente antes da cifra e depois da abertura.
4. O cliente deve recusar envelope cuja categoria autenticada não corresponda ao `record_type` externo.
5. O cliente deve autenticar casal, ID do registro, categoria e época no AAD do AES-GCM.
6. O consentimento de libido deve ser verificado no servidor em toda inserção/atualização, como hoje.
7. Não ativar o envio/recebimento até que upload, pull, descriptografia, exclusões, conflitos, rotação de época e recuperação estejam integrados.
8. Não converter registros existentes em lote. A migração para criptografia deve ocorrer somente no cliente autorizado, com cópia verificável e estratégia de rollback.

## Testes obrigatórios antes de aplicar

- Aceitar cada um dos sete tipos em formato legado.
- Aceitar envelope válido para os seis tipos comuns.
- Aceitar envelope libido apenas com role ela/ele.
- Rejeitar IV fora de 12 bytes, ciphertext menor que a tag GCM, tamanhos excessivos, época zero/negativa/decimal, algoritmo ou versão desconhecidos e chaves extras.
- Rejeitar libido sem consentimento, com papel diferente do participante, ou com participante não autenticado.
- Confirmar que UPDATE mantém imutáveis `record_type` e `record_key`, e que o controle de revisão/auditoria continua ativo.
- Confirmar que RLS não foi alterada.
- Testar dados legados e envelopes em um banco descartável antes de qualquer alteração de produção.

## Estado atual

- Nenhuma alteração de schema de sincronização foi aplicada em produção.
- A sincronização permanece bloqueada quando `CC_SECURE_MODE === true`.
- O serviço criptográfico agora mantém a categoria do registro e, para libido, o papel mínimo necessário ao gatilho; o transporte real ainda não foi integrado.
