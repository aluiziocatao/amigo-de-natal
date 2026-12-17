import { createClient } from "@supabase/supabase-js";

// Chave pública (publishable/anon). As tabelas ficam fechadas; o app só chama funções seguras.
const url = process.env.NEXT_PUBLIC_SUPABASE_URL || "https://hqbomlaelkxziyuhymtd.supabase.co";
const key = process.env.NEXT_PUBLIC_SUPABASE_KEY || "sb_publishable_TqN_LEZcjxieZs_dwZwtPg_SbgMJ73G";

export const supabase = createClient(url, key, { auth: { persistSession: false } });

export async function rpc<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw new Error(error.message);
  return data as T;
}

export function formatarZap(z: string | null) {
  if (!z) return "";
  const d = z.startsWith("55") ? z.slice(2) : z;
  if (d.length === 11) return `(${d.slice(0, 2)}) ${d.slice(2, 7)}-${d.slice(7)}`;
  if (d.length === 10) return `(${d.slice(0, 2)}) ${d.slice(2, 6)}-${d.slice(6)}`;
  return z;
}

export function urlBase() {
  const base = process.env.NEXT_PUBLIC_BASE_PATH || "";
  return `${window.location.origin}${base}`;
}
