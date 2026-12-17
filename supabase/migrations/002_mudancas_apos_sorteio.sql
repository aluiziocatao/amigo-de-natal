-- Mudanças depois do sorteio: tirar alguém sem sortear de novo, e desvincular criança do responsável.
create or replace function public._garantir_envio(p_evento uuid, p_contato uuid, p_novo_link boolean, p_avisar boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if not exists (select 1 from public.participantes where coalesce(responsavel_id, id) = p_contato and participa and evento_id = p_evento) then
    delete from public.envios where contato_id = p_contato; return;
  end if;
  insert into public.envios (evento_id, contato_id, token) values (p_evento, p_contato, encode(extensions.gen_random_bytes(16), 'hex'))
  on conflict (contato_id) do update set
    token = case when p_novo_link then encode(extensions.gen_random_bytes(16), 'hex') else envios.token end,
    enviado_em = case when p_avisar then null else envios.enviado_em end,
    visto_em = case when p_avisar then null else envios.visto_em end;
end $$;

-- Tira alguém depois do sorteio: quem tinha tirado a pessoa passa a ficar com o amigo dela.
-- Só esse contato recebe link novo.
create or replace function public.admin_retirar_do_sorteio(p_evento uuid, p_key text, p_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_giver uuid; v_amigo uuid; v_contato uuid; v_fam_g uuid; v_fam_a uuid; v_evitar boolean;
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  perform 1 from public.eventos where id = p_evento for update;
  if (select sorteado_em from public.eventos where id = p_evento) is null then
    raise exception 'O sorteio ainda não foi feito. É só remover a pessoa da lista.'; end if;
  if exists (select 1 from public.participantes where responsavel_id = p_id) then
    raise exception 'Esta pessoa é responsável por outras. Desvincule as crianças dela antes.'; end if;
  select participante_id into v_giver from public.pares where amigo_id = p_id and evento_id = p_evento;
  select amigo_id into v_amigo from public.pares where participante_id = p_id and evento_id = p_evento;
  if v_giver is null or v_amigo is null then raise exception 'Esta pessoa não está no sorteio.'; end if;
  if v_giver = v_amigo then raise exception 'Sobrariam só 2 pessoas. Desfaça o sorteio.'; end if;
  select evitar_familia into v_evitar from public.eventos where id = p_evento;
  select coalesce(responsavel_id, id) into v_fam_g from public.participantes where id = v_giver;
  select coalesce(responsavel_id, id) into v_fam_a from public.participantes where id = v_amigo;
  if v_evitar and v_fam_g = v_fam_a then
    raise exception 'Tirar esta pessoa faria alguém tirar alguém da própria família. Nesse caso desfaça o sorteio e sorteie de novo.'; end if;
  delete from public.pares where participante_id = p_id;
  update public.pares set amigo_id = v_amigo where participante_id = v_giver;
  delete from public.participantes where id = p_id and evento_id = p_evento;
  v_contato := (select coalesce(responsavel_id, id) from public.participantes where id = v_giver);
  perform public._garantir_envio(p_evento, v_contato, true, true);
  return v_contato;
end $$;

-- Desvincula uma criança: passa a receber no próprio WhatsApp (ou de outro responsável). Ninguém muda de amigo.
create or replace function public.admin_desvincular(p_evento uuid, p_key text, p_id uuid, p_whatsapp text, p_novo_responsavel uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_antigo uuid; v_zap text := public._so_digitos(p_whatsapp); r record;
begin
  if not public._admin_ok(p_evento, p_key) then raise exception 'Link de organizador inválido.'; end if;
  select responsavel_id into v_antigo from public.participantes where id = p_id and evento_id = p_evento;
  if v_antigo is null then raise exception 'Esta pessoa não tem responsável.'; end if;
  if p_novo_responsavel is not null then
    select * into r from public.participantes where id = p_novo_responsavel and evento_id = p_evento;
    if not found or r.responsavel_id is not null or r.whatsapp is null or r.id = v_antigo then
      raise exception 'Escolha outro responsável válido (com WhatsApp e sem responsável).'; end if;
    update public.participantes set responsavel_id = p_novo_responsavel, whatsapp = null where id = p_id;
  else
    if v_zap is null or length(v_zap) < 12 or length(v_zap) > 15 then
      raise exception 'WhatsApp inválido. Use DDD + número, ex.: (68) 99999-1234.'; end if;
    update public.participantes set responsavel_id = null, whatsapp = v_zap where id = p_id;
  end if;
  if (select sorteado_em from public.eventos where id = p_evento) is not null then
    perform public._garantir_envio(p_evento, coalesce(p_novo_responsavel, p_id), p_novo_responsavel is null, true);
    perform public._garantir_envio(p_evento, v_antigo, false, false);
  end if;
end $$;

revoke execute on function public._garantir_envio(uuid, uuid, boolean, boolean) from public, anon, authenticated;
revoke execute on function public.admin_retirar_do_sorteio(uuid, text, uuid) from public;
revoke execute on function public.admin_desvincular(uuid, text, uuid, text, uuid) from public;
grant execute on function public.admin_retirar_do_sorteio(uuid, text, uuid) to anon, authenticated;
grant execute on function public.admin_desvincular(uuid, text, uuid, text, uuid) to anon, authenticated;
