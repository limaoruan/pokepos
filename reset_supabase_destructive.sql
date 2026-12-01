-- =====================================================================
-- PokéPOS 2.0 · RESET DESTRUTIVO do banco (Supabase / PostgreSQL 15+)
--
-- ATENÇÃO: este arquivo remove estruturas e dados operacionais do esquema
-- public, inclusive registros existentes de `pid_registros`, e recria o
-- schema do PokéPOS 2.0. Não remove `auth.users` nem as configurações do
-- projeto Supabase. Use somente quando quiser intencionalmente reiniciar
-- os dados operacionais. Não execute após começar a usar o PokéPOS 2.0.
--
-- Os códigos de folhas e os 100 PIDs por folha são virtuais; só posições
-- cadastradas ou marcadas com defeito são armazenadas.
-- =====================================================================


begin;

drop function if exists public.consultar_pid(text) cascade;
drop function if exists public.pos_folhas(int, bigint) cascade;
drop function if exists public.pos_bottons(bigint) cascade;
drop function if exists public.pos_a_receber() cascade;
drop function if exists public.pos_caixa(int, bigint) cascade;
drop function if exists public.entregar(bigint, smallint, numeric, boolean, text) cascade;
drop function if exists public.criar_folha(int) cascade;
drop function if exists public.receber(bigint, smallint) cascade;
drop function if exists public.custear(numeric, text) cascade;
drop function if exists public.investir(numeric, text) cascade;
drop function if exists public.pid_fmt(bigint, smallint) cascade;
drop function if exists public.bloquear_exclusao_entregue() cascade;
drop function if exists public.pos_obter_folha(bigint) cascade;
drop function if exists public.pos_atualizar_pid(bigint, smallint, text, numeric, boolean) cascade;
drop function if exists public.pos_keepalive() cascade;

drop view if exists public.a_receber cascade;
drop view if exists public.caixa_totais cascade;
drop table if exists public.caixa_eventos cascade;
drop table if exists public.bottons cascade;
drop table if exists public.folhas cascade;
drop table if exists public.pid_registros cascade;

create table public.pid_registros (
  folha bigint not null check (folha between 0 and 999999999),
  numero smallint not null check (numero between 0 and 99),
  estado text not null check (estado in ('cadastrado', 'defeito')),
  preco numeric(10,2),
  recebido boolean not null default false,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  primary key (folha, numero),
  check ((estado = 'cadastrado' and preco is not null and preco > 0)
      or (estado = 'defeito' and preco is null and recebido = false))
);
create index pid_registros_cadastrados_idx on public.pid_registros (estado) where estado = 'cadastrado';
create index pid_registros_recebidos_idx on public.pid_registros (recebido) where estado = 'cadastrado' and recebido = true;

create or replace function public.pid_fmt(f bigint, b smallint) returns text
language sql immutable set search_path = pg_catalog, public as $$
  select 'PID-' || substr(lpad(f::text, 9, '0'), 1, 3)
      || '-' || substr(lpad(f::text, 9, '0'), 4, 3)
      || '-' || substr(lpad(f::text, 9, '0'), 7, 3)
      || '/' || lpad(b::text, 2, '0')
$$;

create or replace function public.pos_obter_folha(p_folha bigint) returns jsonb
language plpgsql stable security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_resumo jsonb; v_pids jsonb;
begin
  if p_folha is null or p_folha < 0 or p_folha > 999999999 then
    raise exception 'Código de folha fora do intervalo permitido.';
  end if;
  select jsonb_build_object(
    'cadastrados', count(*) filter (where r.estado = 'cadastrado'),
    'custo', coalesce(sum(ceil(r.preco * 0.535 * 100) / 100) filter (where r.estado = 'cadastrado' and r.recebido), 0),
    'lucro', coalesce(sum(r.preco - ceil(r.preco * 0.535 * 100) / 100) filter (where r.estado = 'cadastrado' and r.recebido), 0)
  ) into v_resumo from public.pid_registros r;
  select coalesce(jsonb_agg(jsonb_build_object(
    'numero', g.numero, 'item', g.numero + 1,
    'pid', public.pid_fmt(p_folha, g.numero::smallint),
    'estado', coalesce(r.estado, 'vazio'), 'preco', r.preco,
    'recebido', coalesce(r.recebido, false)
  ) order by g.numero), '[]'::jsonb)
  into v_pids from generate_series(0, 99) as g(numero)
  left join public.pid_registros r on r.folha = p_folha and r.numero = g.numero;
  return jsonb_build_object('folha', p_folha, 'posicao', p_folha + 1, 'resumo', v_resumo, 'pids', v_pids);
end $$;

create or replace function public.pos_atualizar_pid(
  p_folha bigint, p_botton smallint, p_estado text,
  p_preco numeric default null, p_recebido boolean default false
) returns void
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  if p_folha is null or p_folha < 0 or p_folha > 999999999 then
    raise exception 'Código de folha fora do intervalo permitido.';
  end if;
  if p_botton is null or p_botton < 0 or p_botton > 99 then
    raise exception 'Posição de PID fora do intervalo permitido.';
  end if;
  if p_estado not in ('vazio', 'defeito', 'cadastrado') then
    raise exception 'Situação inválida.';
  end if;
  if p_estado = 'vazio' then
    delete from public.pid_registros where folha = p_folha and numero = p_botton;
    return;
  elsif p_estado = 'defeito' then
    insert into public.pid_registros (folha, numero, estado, preco, recebido, atualizado_em)
    values (p_folha, p_botton, 'defeito', null, false, now())
    on conflict (folha, numero) do update set estado='defeito', preco=null, recebido=false, atualizado_em=now();
    return;
  end if;
  if p_preco is null or p_preco <= 0 or p_preco > 99999999.99 then
    raise exception 'Informe um valor maior que zero e dentro do limite.';
  end if;
  insert into public.pid_registros (folha, numero, estado, preco, recebido, atualizado_em)
  values (p_folha, p_botton, 'cadastrado', round(p_preco, 2), coalesce(p_recebido, false), now())
  on conflict (folha, numero) do update
    set estado='cadastrado', preco=excluded.preco, recebido=excluded.recebido, atualizado_em=now();
end $$;

-- Consulta uma tabela real mas só retorna o literal "ok" ao chamador público.
create or replace function public.pos_keepalive() returns text
language plpgsql stable security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  perform 1 from public.pid_registros limit 1;
  return 'ok';
end $$;

alter table public.pid_registros enable row level security;
revoke all on table public.pid_registros from public, anon, authenticated;
revoke all on function public.pid_fmt(bigint, smallint) from public, anon, authenticated;
revoke all on function public.pos_obter_folha(bigint) from public, anon, authenticated;
revoke all on function public.pos_atualizar_pid(bigint, smallint, text, numeric, boolean) from public, anon, authenticated;
revoke all on function public.pos_keepalive() from public, anon, authenticated;
grant execute on function public.pos_obter_folha(bigint) to authenticated;
grant execute on function public.pos_atualizar_pid(bigint, smallint, text, numeric, boolean) to authenticated;
grant execute on function public.pos_keepalive() to anon;

commit;
