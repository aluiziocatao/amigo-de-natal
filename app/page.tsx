"use client";
import { useEffect, useState } from "react";
import { rpc } from "@/lib/supabase";

type Salvo = { id: string; chave: string; nome: string };

export default function Inicio() {
  const [nome, setNome] = useState("Amigo de Natal da Família");
  const [erro, setErro] = useState("");
  const [carregando, setCarregando] = useState(false);
  const [salvos, setSalvos] = useState<Salvo[]>([]);

  useEffect(() => {
    setSalvos(JSON.parse(localStorage.getItem("amigo-eventos") || "[]"));
  }, []);

  async function criar() {
    setErro(""); setCarregando(true);
    try {
      const r = await rpc<{ id: string; chave: string }>("criar_evento", { p_nome: nome });
      const lista = [{ ...r, nome }, ...salvos];
      localStorage.setItem("amigo-eventos", JSON.stringify(lista));
      window.location.href = `organizar/?e=${r.id}&k=${r.chave}`;
    } catch (e) { setErro((e as Error).message); setCarregando(false); }
  }

  return (
    <>
      <h1>Criar um sorteio</h1>
      <p className="sub">Você cadastra as pessoas, o sistema sorteia e cada uma recebe pelo WhatsApp só quem ela tirou.</p>
      <div className="card">
        <label>Nome do sorteio</label>
        <input value={nome} onChange={(e) => setNome(e.target.value)} />
        {erro && <div className="erro">{erro}</div>}
        <p><button onClick={criar} disabled={carregando || !nome.trim()}>{carregando ? "Criando…" : "Criar sorteio"}</button></p>
        <p className="muted">Você vai receber um link de organizador. Guarde esse link: é ele que dá acesso ao sorteio.</p>
      </div>
      {salvos.length > 0 && (
        <>
          <h2>Seus sorteios neste aparelho</h2>
          <div className="card"><ul className="lista">
            {salvos.map((s) => (
              <li key={s.id}><span className="nome">{s.nome}</span>
                <a className="botao sec peq" href={`organizar/?e=${s.id}&k=${s.chave}`}>Abrir</a></li>
            ))}
          </ul></div>
        </>
      )}
    </>
  );
}
