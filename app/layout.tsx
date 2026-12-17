import "./globals.css";
import type { ReactNode } from "react";

export const metadata = { title: "Amigo de Natal", description: "Sorteio de amigo secreto" };

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="pt-BR">
      <body>
        <header className="topo">🎁 Amigo de Natal</header>
        <main>{children}</main>
      </body>
    </html>
  );
}
