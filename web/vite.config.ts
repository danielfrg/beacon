import { svelte } from "@sveltejs/vite-plugin-svelte";
import { defineConfig, loadEnv } from "vite";

const port = Number(loadEnv("", ".", "BEACON_").BEACON_VITE_PORT ?? 5173);

// The Blood server renders the HTML and loads this app into it, so there is no index.html here.
export default defineConfig({
  plugins: [svelte()],
  // The page comes from the Blood server's port, so assets need Vite's full address in development.
  server: { port, strictPort: true, origin: `http://localhost:${port}` },
  build: { manifest: true, rollupOptions: { input: "src/app.ts" } },
});
