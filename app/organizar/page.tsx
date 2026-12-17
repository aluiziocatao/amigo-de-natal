"use client";
import { Suspense, useCallback, useEffect, useMemo, useState } from "react";
import { useSearchParams } from "next/navigation";
import { formatarZap, rpc, urlBase } from "@/lib/supabase";

type Participante = { id: string; nome: string; whatsapp: string | null; responsavel_id: string | null; participa: boolean };
type Envio = { contato_id: string; nome: string; whatsapp: string; token: string; enviado_em: string | null; visto_em: string | null; pessoas: string[] | null };
type Dados = { evento: { id: string; nome: string; sorteado_em: string | null; evitar_familia: boolean }; participantes: Participante[]; envios: Envio[] };

const vazio = { id: null as string | null, nome: "", whatsapp: "", responsavel_id: "", participa: true };

function Painel() {
  const qs = useSearchParams();
  const e = qs.get("e") || "";
  const k = qs.get("k") || "";
  const [dados, setDados] = useState<Dados | null>(null);
  const [erro, setErro] = useState("");
  const [form, setForm] = useState(vazio);
  const [ehCrianca, setEhCrianca] = useState(false);
  const [evitarFamilia, setEvitarFamilia] = useState(true);
  const [ocupado, setOcupado] = useState(false);
  const [copiado, setCopiado] = useState("");

  const carregar = useCallback(async () => {
    try { setDados(await rpc<Dados>("admin_carregar", { p_evento: e, p_key: k })); setErro(""); }
    catch (err) { setErro((err as Error).message); }
  }, [e, k]);
  useEffect(() => { if (e && k) carregar(); }, [e, k, carregar]);

  const responsaveis = useMemo(
    () => (dados?.participantes || []).filter((p) => !p.responsavel_id && p.id !== form.id),
    [dados, form.id]
  );
  const grupos = useMemo(() => {
    const ps = dados?.participantes || [];
    return ps.filter((p) => !p.responsavel_id).map((r) => ({ r, deps: ps.filter((d) => d.responsavel_id === r.id) }));
  }, [dados]);
  const qtdSorteio = (dados?.participantes || []).filter((p) => p.participa).length;

  async function acao(fn: () => Promise<unknown>) {
    setOcupado(true); setErro("");
    try { await fn(); await carregar(); return true; }
    catch (err) { setErro((err as Error).message); return false; }
    finally { setOcupado(false); }
  }

  async function salvar() {
    const ok = await acao(() => rpc("admin_salvar_participante", {
      p_evento: e, p_key: k, p_id: form.id, p_nome: form.nome,
      p_whatsapp: ehCrianca ? null : form.whatsapp,
      p_responsavel_id: ehCrianca ? form.responsavel_id || null : null,
      p_participa: form.participa,
    }));
    if (ok) { setForm({ ...vazio, responsavel_id: ehCrianca ? form.responsavel_id : "" }); }
  }

  function desvincular(d: Participante) {
    const zap = prompt(`WhatsApp de ${d.nome} (com DDD). Ela passa a receber o resultado no próprio WhatsApp:`);
    if (!zap) return;
    acao(() => rpc("admin_desvincular", { p_evento: e, p_key: k, p_id: d.id, p_whatsapp: zap, p_novo_responsavel: null }));
  }

  function retirar(p: Participante) {
    if (!confirm(`Tirar ${p.nome} do sorteio? Quem tinha tirado ${p.nome} passa a ficar com o amigo dela, e só essa pessoa precisa receber o link de novo. Como você vai reenviar, dá para deduzir quem tinha tirado ${p.nome}.`)) return;
    acao(() => rpc("admin_retirar_do_sorteio", { p_evento: e, p_key: k, p_id: p.id }));
  }

  function editar(p: Participante) {
    setEhCrianca(!!p.responsavel_id);
    setForm({ id: p.id, nome: p.nome, whatsapp: formatarZap(p.whatsapp), responsavel_id: p.responsavel_id || "", participa: p.participa });
    window.scrollTo({ top: 0, behavior: "smooth" });
  }

  function linkZap(env: Envio) {
    const link = `${urlBase()}/ver/?t=${env.token}`;
    const quem = (env.pessoas || []).length > 1 ? "quem você e as pessoas que estão com você tiraram" : "quem você tirou";
    const msg = `Olá, ${env.nome}! 🎁 O sorteio do *${dados?.evento.nome}* foi feito.\n\nAbra este link para ver ${quem} (não mostre para ninguém!):\n${link}`;
    return `https://wa.me/${env.whatsapp}?text=${encodeURIComponent(msg)}`;
  }

  const linkOrganizador = typeof window !== "undefined" ? window.location.href : "";

  if (!e || !k) return <div className="erro">Link de organizador incompleto.</div>;
  if (!dados) return erro ? <div className="erro">{erro}</div> : <p>Carregando…</p>;
  const sorteado = !!dados.evento.sorteado_em;

  return (
    <>
      <h1>{dados.evento.nome}</h1>
      <p className="sub">Painel do organizador. Você vê a lista e os envios, mas nunca quem tirou quem (só o seu, pelo seu link).</p>
      <div className="card">
        <span className="muted">Guarde este link de organizador: </span>
        <button className="sec peq" onClick={() => { navigator.clipboard.writeText(linkOrganizador); setCopiado("org"); }}>
          {copiado === "org" ? "Copiado ✓" : "Copiar link"}
        </button>
      </div>
      {erro && <div className="erro">{erro}</div>}

      {!sorteado && (
        <div className="card">
          <h2 style={{ marginTop: 0 }}>{form.id ? "Editar pessoa" : "Adicionar pessoa"}</h2>
          <label className="check"><input type="checkbox" checked={ehCrianca} onChange={(x) => setEhCrianca(x.target.checked)} />
            É criança (ou alguém que recebe pelo WhatsApp de um responsável)</label>
          <div className="linha">
            <div><label>Nome</label><input value={form.nome} onChange={(x) => setForm({ ...form, nome: x.target.value })} placeholder="Ex.: Pedro" /></div>
            {ehCrianca ? (
              <div><label>Responsável</label>
                <select value={form.responsavel_id} onChange={(x) => setForm({ ...form, responsavel_id: x.target.value })}>
                  <option value="">Escolha…</option>
                  {responsaveis.map((r) => <option key={r.id} value={r.id}>{r.nome}</option>)}
                </select></div>
            ) : (
              <div><label>WhatsApp (com DDD)</label><input inputMode="tel" value={form.whatsapp} onChange={(x) => setForm({ ...form, whatsapp: x.target.value })} placeholder="(68) 99999-1234" /></div>
            )}
          </div>
          {!ehCrianca && (
            <label className="check"><input type="checkbox" checked={!form.participa} onChange={(x) => setForm({ ...form, participa: !x.target.checked })} />
              Só é responsável, não entra no sorteio</label>
          )}
          <div className="linha" style={{ marginTop: 8 }}>
            <button onClick={salvar} disabled={ocupado || !form.nome.trim() || (ehCrianca && !form.responsavel_id)}>{form.id ? "Salvar" : "Adicionar"}</button>
            {form.id && <button className="sec" onClick={() => { setForm(vazio); setEhCrianca(false); }}>Cancelar</button>}
          </div>
        </div>
      )}

      <h2>Pessoas ({qtdSorteio} no sorteio)</h2>
      <div className="card">
        {grupos.length === 0 ? <p className="muted">Ninguém cadastrado ainda.</p> : (
          <ul className="lista">
            {grupos.flatMap(({ r, deps }) => [
              <li key={r.id}>
                <span className="nome">{r.nome}</span>
                <span className="muted">{formatarZap(r.whatsapp)}</span>
                {!r.participa && <span className="tag amarela">só responsável</span>}
                {deps.length > 0 && <span className="tag">responsável por {deps.length}</span>}
                {!sorteado && <>
                  <button className="sec peq" onClick={() => editar(r)}>Editar</button>
                  <button className="perigo peq" disabled={ocupado} onClick={() => acao(() => rpc("admin_remover_participante", { p_evento: e, p_key: k, p_id: r.id }))}>Remover</button>
                </>}
                {sorteado && r.participa && deps.length === 0 &&
                  <button className="perigo peq" disabled={ocupado} onClick={() => retirar(r)}>Tirar do sorteio</button>}
              </li>,
              ...deps.map((d) => (
                <li key={d.id} className="dep">
                  <span className="nome">↳ {d.nome}</span>
                  <span className="muted">recebe pelo WhatsApp de {r.nome}</span>
                  {!sorteado && <>
                    <button className="sec peq" onClick={() => editar(d)}>Editar</button>
                    <button className="perigo peq" disabled={ocupado} onClick={() => acao(() => rpc("admin_remover_participante", { p_evento: e, p_key: k, p_id: d.id }))}>Remover</button>
                  </>}
                  {sorteado && <>
                    <button className="sec peq" disabled={ocupado} onClick={() => desvincular(d)}>Desvincular</button>
                    <button className="perigo peq" disabled={ocupado} onClick={() => retirar(d)}>Tirar do sorteio</button>
                  </>}
                </li>
              )),
            ])}
          </ul>
        )}
      </div>

      {!sorteado ? (
        <div className="card">
          <h2 style={{ marginTop: 0 }}>Sortear</h2>
          <p className="muted">Ninguém tira a si mesmo. O sorteio forma uma roda única, então também não acontece de duas pessoas se tirarem.</p>
          <label className="check"><input type="checkbox" checked={evitarFamilia} onChange={(x) => setEvitarFamilia(x.target.checked)} />
            Não deixar ninguém tirar alguém da própria família (responsável e as crianças dele)</label>
          <button disabled={ocupado || qtdSorteio < 3} onClick={() => acao(() => rpc("admin_sortear", { p_evento: e, p_key: k, p_evitar_familia: evitarFamilia }))}>
            🎲 Fazer o sorteio
          </button>
          {qtdSorteio < 3 && <p className="muted">São precisas pelo menos 3 pessoas.</p>}
        </div>
      ) : (
        <>
          <h2>Enviar pelo WhatsApp</h2>
          <div className="ok">Sorteio feito. Toque em “Enviar” em cada contato: o WhatsApp abre com a mensagem pronta, é só mandar. Depois de uma mudança, quem precisa receber de novo volta para “não enviado”.</div>
          <div className="card"><ul className="lista">
            {dados.envios.map((env) => (
              <li key={env.contato_id}>
                <span className="nome">{env.nome}<br />
                  <span className="muted">{(env.pessoas || []).join(", ")}</span></span>
                {env.visto_em ? <span className="tag verde">abriu ✓</span> : env.enviado_em ? <span className="tag amarela">enviado</span> : <span className="tag">não enviado</span>}
                <a className="botao zap peq" href={linkZap(env)} target="_blank" rel="noreferrer"
                   onClick={() => rpc("admin_marcar_enviado", { p_evento: e, p_key: k, p_contato: env.contato_id }).then(carregar)}>Enviar</a>
              </li>
            ))}
          </ul></div>
          <p><button className="sec peq" onClick={carregar}>Atualizar quem já abriu</button></p>
          <div className="card">
            <p className="muted" style={{ marginTop: 0 }}>Precisa mudar a lista? Desfazer apaga o sorteio e os links já enviados param de funcionar.</p>
            <button className="perigo" disabled={ocupado} onClick={() => {
              if (confirm("Desfazer o sorteio? Os links já enviados deixam de funcionar.")) acao(() => rpc("admin_desfazer_sorteio", { p_evento: e, p_key: k }));
            }}>Desfazer sorteio</button>
          </div>
        </>
      )}
    </>
  );
}

export default function Pagina() {
  return <Suspense fallback={<p>Carregando…</p>}><Painel /></Suspense>;
}
