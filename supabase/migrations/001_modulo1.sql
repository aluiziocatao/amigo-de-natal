-- Módulo 1: participantes, responsáveis, sorteio e envio.
-- Já aplicado no projeto Supabase amigo-de-natal. Tabelas fechadas (RLS sem políticas); acesso só pelas funções.
create extension if not exists pgcrypto with schema extensions;

create table public.eventos (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (length(trim(nome)) between 1 and 120),
  admin_key_hash text not null,
  evitar_familia boolean not null default true,
  sorteado_em timestamptz,
  criado_em timestamptz not null default now()
);
create table public.participantes (
  id uuid primary key default gen_random_uuid(),
  evento_id uuid not null references public.eventos(id) on delete cascade,
  nome text not null check (length(trim(nome)) between 1 and 80),
  whatsapp text,
  responsavel_id uuid references public.participantes(id) on delete restrict,
  participa boolean not null default true,
  criado_em timestamptz not null default now()
);
create index on public.participantes (evento_id);
create index on public.participantes (responsavel_id);
create table public.pares (
  evento_id uuid not null references public.eventos(id) on delete cascade,
  participante_id uuid primary key references public.participantes(id) on delete cascade,
  amigo_id uuid not null references public.participantes(id) on delete cascade
);
create index on public.pares (evento_id);
create index on public.pares (amigo_id);
create table public.envios (
  evento_id uuid not null references public.eventos(id) on delete cascade,
  contato_id uuid primary key references public.participantes(id) on delete cascade,
  token text not null unique,
  enviado_em timestamptz,
  visto_em timestamptz
);
create index on public.envios (evento_id);

alter table public.eventos enable row level security;
alter table public.participantes enable row level security;
alter table public.pares enable row level security;
alter table public.envios enable row level security;
revoke all on public.eventos, public.participantes, public.pares, public.envios from anon, authenticated;

create or replace function public._admin_ok(p_evento uuid, p_key text)
returns boolean language sql stable security definer set search_path = public, extensions as $$
  select exists (select 1 from public.eventos
                 where id = p_evento and admin_key_hash = encode(extensions.digest(coalesce(p_key,''), 'sha256'), 'hex'));
$$;

create or replace function public._so_digitos(p text)
returns text language sql immutable set search_path = public as $$
  select nullif(case
    when length(regexp_replace(coalesce(p,''), '\D', '', 'g')) in (10, 11)
      then '55' || regexp_replace(p, '\D', '', 'g')
    else regexp_replace(coalesce(p,''), '\D', '', 'g') end, '');
$$;

create or replace function public.criar_evento(p_nome text)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare v_key text := encode(extensions.gen_random_bytes(16), 'hex'); v_id uuid;
begin
  insert into public.eventos (nome, admin_key_hash)
  values (trim(p_nome), encode(extensions.digest(v_key, 'sha256'), 'hex'))
  returning id into v_id;
  return json_build_object('id', v_id, 'chave', v_key);
end $$;

create or replace function public.admin_carregar(p_evento uuid, p_key text)
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  return json_build_object(
    'evento', (select json_build_object('id', id, 'nome', nome, 'sorteado_em', sorteado_em, 'evitar_familia', evitar_familia)
               from public.eventos where id = p_evento),
    'participantes', coalesce((select json_agg(json_build_object('id', id, 'nome', nome, 'whatsapp', whatsapp,
                      'responsavel_id', responsavel_id, 'participa', participa) order by criado_em)
                      from public.participantes where evento_id = p_evento), '[]'::json),
    'envios', coalesce((select json_agg(json_build_object('contato_id', e.contato_id, 'nome', p.nome, 'whatsapp', p.whatsapp,
                      'token', e.token, 'enviado_em', e.enviado_em, 'visto_em', e.visto_em,
                      'pessoas', (select json_agg(x.nome order by (x.id = p.id) desc, x.criado_em)
                                  from public.participantes x
                                  where coalesce(x.responsavel_id, x.id) = p.id and x.participa)) order by p.nome)
                      from public.envios e join public.participantes p on p.id = e.contato_id
                      where e.evento_id = p_evento), '[]'::json)
  );
end $$;

create or replace function public.admin_salvar_participante(
  p_evento uuid, p_key text, p_id uuid, p_nome text, p_whatsapp text, p_responsavel_id uuid, p_participa boolean)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_zap text := public._so_digitos(p_whatsapp); r record;
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  if (select sorteado_em from public.eventos where id = p_evento) is not null then
    raise exception 'O sorteio já foi feito. Desfaça o sorteio para mudar a lista.'; end if;
  if coalesce(trim(p_nome), '') = '' then raise exception 'Informe o nome.'; end if;
  if p_responsavel_id is not null then
    select * into r from public.participantes where id = p_responsavel_id and evento_id = p_evento;
    if not found then raise exception 'Responsável não encontrado.'; end if;
    if r.responsavel_id is not null then raise exception 'O responsável escolhido já depende de outra pessoa.'; end if;
    if r.whatsapp is null then raise exception 'O responsável precisa ter WhatsApp.'; end if;
    if p_id is not null and p_responsavel_id = p_id then raise exception 'A pessoa não pode ser responsável por si mesma.'; end if;
    if p_id is not null and exists (select 1 from public.participantes where responsavel_id = p_id) then
      raise exception 'Esta pessoa é responsável por outras, então não pode ter responsável.'; end if;
    v_zap := null;
  else
    if v_zap is null or length(v_zap) < 12 or length(v_zap) > 15 then
      raise exception 'WhatsApp inválido para %. Use DDD + número, ex.: (68) 99999-1234.', trim(p_nome); end if;
  end if;
  if not coalesce(p_participa, true) and p_responsavel_id is not null then
    raise exception 'Quem não participa do sorteio só faz sentido como responsável.'; end if;
  if p_id is null then
    insert into public.participantes (evento_id, nome, whatsapp, responsavel_id, participa)
    values (p_evento, trim(p_nome), v_zap, p_responsavel_id, coalesce(p_participa, true)) returning id into v_id;
  else
    update public.participantes set nome = trim(p_nome), whatsapp = v_zap, responsavel_id = p_responsavel_id,
      participa = coalesce(p_participa, true)
    where id = p_id and evento_id = p_evento returning id into v_id;
    if v_id is null then raise exception 'Participante não encontrado.'; end if;
  end if;
  return v_id;
end $$;

create or replace function public.admin_remover_participante(p_evento uuid, p_key text, p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  if (select sorteado_em from public.eventos where id = p_evento) is not null then
    raise exception 'O sorteio já foi feito. Desfaça o sorteio para mudar a lista.'; end if;
  if exists (select 1 from public.participantes where responsavel_id = p_id) then
    raise exception 'Esta pessoa é responsável por outras. Remova ou mude os dependentes antes.'; end if;
  delete from public.participantes where id = p_id and evento_id = p_evento;
end $$;

-- Sorteio em ciclo único: ninguém tira a si mesmo e não existem pares A<->B.
-- Com p_evitar_familia, ninguém tira alguém do mesmo grupo (responsável + dependentes).
create or replace function public.admin_sortear(p_evento uuid, p_key text, p_evitar_familia boolean)
returns json language plpgsql security definer set search_path = public, extensions as $$
declare
  v_ids uuid[]; v_fam uuid[]; n int; perm int[]; i int; j int; t int; ok boolean := false; tentativa int;
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  perform 1 from public.eventos where id = p_evento for update;
  if (select sorteado_em from public.eventos where id = p_evento) is not null then
    raise exception 'O sorteio já foi feito.'; end if;
  select array_agg(id), array_agg(fam) into v_ids, v_fam
  from (select id, coalesce(responsavel_id, id) as fam from public.participantes
        where evento_id = p_evento and participa order by random()) s;
  n := coalesce(array_length(v_ids, 1), 0);
  if n < 3 then raise exception 'São precisas pelo menos 3 pessoas participando do sorteio.'; end if;
  for tentativa in 1..5000 loop
    perm := array(select generate_series(1, n));
    for i in reverse n..2 loop
      j := 1 + floor(random() * i)::int; t := perm[i]; perm[i] := perm[j]; perm[j] := t;
    end loop;
    ok := true;
    if coalesce(p_evitar_familia, true) then
      for i in 1..n loop
        if v_fam[perm[i]] = v_fam[perm[(i % n) + 1]] then ok := false; exit; end if;
      end loop;
    end if;
    exit when ok;
  end loop;
  if not ok then
    raise exception 'Não deu para sortear sem que alguém tire alguém da própria família. Desligue essa regra ou adicione mais pessoas.';
  end if;
  insert into public.pares (evento_id, participante_id, amigo_id)
  select p_evento, v_ids[perm[g.pos]], v_ids[perm[(g.pos % n) + 1]] from generate_series(1, n) as g(pos);
  insert into public.envios (evento_id, contato_id, token)
  select distinct on (s.c) p_evento, s.c, encode(extensions.gen_random_bytes(16), 'hex')
  from (select coalesce(responsavel_id, id) as c from public.participantes where evento_id = p_evento and participa) s;
  update public.eventos set sorteado_em = now(), evitar_familia = coalesce(p_evitar_familia, true) where id = p_evento;
  return public.admin_carregar(p_evento, p_key);
end $$;

create or replace function public.admin_desfazer_sorteio(p_evento uuid, p_key text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  delete from public.pares where evento_id = p_evento;
  delete from public.envios where evento_id = p_evento;
  update public.eventos set sorteado_em = null where id = p_evento;
end $$;

create or replace function public.admin_marcar_enviado(p_evento uuid, p_key text, p_contato uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  update public.envios set enviado_em = coalesce(enviado_em, now()) where evento_id = p_evento and contato_id = p_contato;
end $$;

create or replace function public.ver_resultado(p_token text)
returns json language plpgsql security definer set search_path = public as $$
declare e record; v_contato text; v_evento text;
begin
  select * into e from public.envios where token = p_token;
  if not found then raise exception 'Link inválido ou sorteio refeito. Peça um link novo ao organizador.'; end if;
  update public.envios set visto_em = now() where contato_id = e.contato_id and visto_em is null;
  select nome into v_contato from public.participantes where id = e.contato_id;
  select nome into v_evento from public.eventos where id = e.evento_id;
  return json_build_object(
    'evento', v_evento, 'contato', v_contato, 'visto_antes_em', e.visto_em,
    'resultados', (select json_agg(json_build_object('nome', p.nome, 'eu', p.id = e.contato_id, 'amigo', a.nome)
                    order by (p.id = e.contato_id) desc, p.criado_em)
                   from public.participantes p
                   join public.pares pr on pr.participante_id = p.id
                   join public.participantes a on a.id = pr.amigo_id
                   where coalesce(p.responsavel_id, p.id) = e.contato_id and p.participa));
end $$;

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function public.criar_evento(text) to anon, authenticated;
grant execute on function public.admin_carregar(uuid, text) to anon, authenticated;
grant execute on function public.admin_salvar_participante(uuid, text, uuid, text, text, uuid, boolean) to anon, authenticated;
grant execute on function public.admin_remover_participante(uuid, text, uuid) to anon, authenticated;
grant execute on function public.admin_sortear(uuid, text, boolean) to anon, authenticated;
grant execute on function public.admin_desfazer_sorteio(uuid, text) to anon, authenticated;
grant execute on function public.admin_marcar_enviado(uuid, text, uuid) to anon, authenticated;
grant execute on function public.ver_resultado(text) to anon, authenticated;
