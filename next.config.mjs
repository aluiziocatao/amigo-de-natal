/** Export estático para o GitHub Pages. NEXT_PUBLIC_BASE_PATH = "/nome-do-repo" no Pages. */
const basePath = process.env.NEXT_PUBLIC_BASE_PATH || "";
export default {
  output: "export",
  basePath,
  trailingSlash: true,
  images: { unoptimized: true },
};
