# Amigo de Natal — módulo 1

Cadastro de participantes (nome + WhatsApp), crianças ligadas a um responsável, sorteio seguro e envio pelo WhatsApp.

- Front: Next.js com export estático (GitHub Pages). Workflow em `.github/workflows/pages.yml`.
  No repositório, crie as *variables* `SUPABASE_URL` e `SUPABASE_KEY` (chave publishable) e ative Pages com origem "GitHub Actions".
- Banco: Supabase. As tabelas ficam fechadas (RLS sem políticas); o app só chama funções RPC.
  O organizador entra por um link com chave secreta e nunca recebe os pares.
- Rodar local: copie `.env.local.example` para `.env.local`, `npm install`, `npm run dev`.
