"use client";
import { Suspense, useEffect, useState } from "react";
import { useSearchParams } from "next/navigation";
import { rpc } from "@/lib/supabase";

type Resultado = { evento: string; contato: string; visto_antes_em: string | null; resultados: { nome: string; eu: boolean; amigo: string }[] | null };

function Ver() {
  const t = useSearchParams().get("t") || "";
  const [r, setR] = useState<Resultado | null>(null);
  const [erro, setErro] = useState("");
  const [mostrar, setMostrar] = useState(false);

  useEffect(() => {
    if (!mostrar || !t) return;
    rpc<Resultado>("ver_resultado", { p_token: t }).then(setR).catch((e) => setErro(e.message));
  }, [mostrar, t]);

  if (!t) return <div className="erro">Link incompleto.</div>;
  if (!mostrar) return (
    <div className="card revela">
      <p style={{ fontSize: 40, margin: 0 }}>🎁</p>
      <h1>Seu amigo de Natal</h1>
      <p className="muted">Confira se ninguém está olhando a sua tela.</p>
      <button onClick={() => setMostrar(true)}>Mostrar o resultado</button>
    </div>
  );
  if (erro) return <div className="erro">{erro}</div>;
  if (!r) return <p>Carregando…</p>;
  const res = r.resultados || [];
  return (
    <>
      <h1>{r.evento}</h1>
      <p className="sub">Olá, {r.contato}!</p>
      {res.map((x) => (
        <div className="card revela" key={x.nome}>
          <div className="muted">{x.eu ? "Você tirou" : `${x.nome} tirou`}</div>
          <div className="amigo">{x.amigo}</div>
        </div>
      ))}
      {res.length === 0 && <div className="card">Você é responsável, mas ninguém do seu grupo entrou no sorteio.</div>}
      {r.visto_antes_em
        ? <div className="erro">Atenção: este link já tinha sido aberto em {new Date(r.visto_antes_em).toLocaleString("pt-BR")}. Se não foi você, avise o organizador.</div>
        : <p className="muted">Esta é a primeira vez que o link é aberto.</p>}
    </>
  );
}

export default function Pagina() {
  return <Suspense fallback={<p>Carregando…</p>}><Ver /></Suspense>;
}
