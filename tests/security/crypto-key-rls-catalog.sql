-- Verificacao estrutural das politicas E2E.
-- Executar SOMENTE depois de aplicar a migracao correspondente em ambiente de teste.
-- Este script e somente leitura: nao cria, altera ou apaga dados.
-- Ele valida catalogos, grants, RLS, politicas e FK; testes comportamentais
-- com duas contas reais de teste continuam obrigatorios antes da producao.

do $$
declare
  v_rls boolean;
  v_count integer;
  v_policy record;
begin
  if to_regclass('public.user_crypto_private_keys') is null
     or to_regclass('public.couple_member_public_keys') is null then
    raise exception 'Tabelas de chaves ainda nao existem. Nenhuma alteracao foi feita.';
  end if;

  select relrowsecurity into v_rls
  from pg_class where oid = 'public.user_crypto_private_keys'::regclass;
  if not v_rls then raise exception 'RLS desabilitado em user_crypto_private_keys'; end if;

  select relrowsecurity into v_rls
  from pg_class where oid = 'public.couple_member_public_keys'::regclass;
  if not v_rls then raise exception 'RLS desabilitado em couple_member_public_keys'; end if;

  -- Cofre: authenticated pode ler/inserir, atualizar apenas a coluna vault.
  if not has_table_privilege('authenticated','public.user_crypto_private_keys','SELECT')
     or not has_table_privilege('authenticated','public.user_crypto_private_keys','INSERT')
     or not has_column_privilege('authenticated','public.user_crypto_private_keys','vault','UPDATE')
     or has_column_privilege('authenticated','public.user_crypto_private_keys','encrypted_private_key','UPDATE')
     or has_column_privilege('authenticated','public.user_crypto_private_keys','key_version','UPDATE')
     or has_table_privilege('authenticated','public.user_crypto_private_keys','DELETE') then
    raise exception 'Grants incorretos em user_crypto_private_keys';
  end if;

  -- Chaves publicas: leitura e insercao autenticadas, sem update/delete.
  if not has_table_privilege('authenticated','public.couple_member_public_keys','SELECT')
     or not has_table_privilege('authenticated','public.couple_member_public_keys','INSERT')
     or has_table_privilege('authenticated','public.couple_member_public_keys','UPDATE')
     or has_table_privilege('authenticated','public.couple_member_public_keys','DELETE') then
    raise exception 'Grants incorretos em couple_member_public_keys';
  end if;

  -- Nenhuma permissao direta para anon ou service_role nestas duas tabelas.
  if has_table_privilege('anon','public.user_crypto_private_keys','SELECT')
     or has_table_privilege('anon','public.user_crypto_private_keys','INSERT')
     or has_table_privilege('anon','public.couple_member_public_keys','SELECT')
     or has_table_privilege('anon','public.couple_member_public_keys','INSERT')
     or has_table_privilege('service_role','public.user_crypto_private_keys','SELECT')
     or has_table_privilege('service_role','public.user_crypto_private_keys','INSERT')
     or has_table_privilege('service_role','public.couple_member_public_keys','SELECT')
     or has_table_privilege('service_role','public.couple_member_public_keys','INSERT') then
    raise exception 'anon ou service_role recebeu grants inesperados nas tabelas de chaves';
  end if;

  -- Cada politica esperada deve existir com o comando e papel corretos.
  for v_policy in
    select * from (values
      ('user_crypto_private_keys','user_crypto_private_keys_select_own','SELECT'),
      ('user_crypto_private_keys','user_crypto_private_keys_insert_own','INSERT'),
      ('user_crypto_private_keys','user_crypto_private_keys_update_own_vault','UPDATE'),
      ('couple_member_public_keys','couple_member_public_keys_select_active_members','SELECT'),
      ('couple_member_public_keys','couple_member_public_keys_insert_own_active_membership','INSERT')
    ) as expected(tablename,policyname,cmd)
  loop
    select count(*) into v_count
    from pg_policies p
    where p.schemaname='public'
      and p.tablename=v_policy.tablename
      and p.policyname=v_policy.policyname
      and p.cmd=v_policy.cmd
      and 'authenticated' = any(p.roles);
    if v_count <> 1 then
      raise exception 'Politica ausente ou incorreta: %.%',v_policy.tablename,v_policy.policyname;
    end if;
  end loop;

  -- Nao deve haver politicas de DELETE nem politicas para anon.
  if exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename in ('user_crypto_private_keys','couple_member_public_keys')
      and (cmd='DELETE' or 'anon' = any(roles))
  ) then
    raise exception 'Foi encontrada politica DELETE ou politica para anon nas tabelas de chaves';
  end if;

  -- A chave publica deve apontar para um membro do casal pela chave composta.
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.couple_member_public_keys'::regclass
      and contype='f'
      and pg_get_constraintdef(oid) like '%FOREIGN KEY (couple_id, user_id)%'
      and (pg_get_constraintdef(oid) like '%REFERENCES public.couple_members(couple_id, user_id)%' or pg_get_constraintdef(oid) like '%REFERENCES couple_members(couple_id, user_id)%')
      and pg_get_constraintdef(oid) like '%ON DELETE RESTRICT%'
  ) then
    raise exception 'FK composta para couple_members ausente ou incorreta';
  end if;

  raise notice 'Catalogo de seguranca E2E aprovado. Testes comportamentais ainda precisam ser executados.';
end
$$;

select
  c.relname as table_name,
  c.relrowsecurity as rls_enabled,
  has_table_privilege('authenticated', c.oid, 'SELECT') as authenticated_select,
  has_table_privilege('authenticated', c.oid, 'INSERT') as authenticated_insert,
  has_table_privilege('anon', c.oid, 'SELECT') as anon_select,
  has_table_privilege('service_role', c.oid, 'SELECT') as service_role_select
from pg_class c
where c.oid in (
  'public.user_crypto_private_keys'::regclass,
  'public.couple_member_public_keys'::regclass
)
order by c.relname;
