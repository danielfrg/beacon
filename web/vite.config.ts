import { svelte } from "@sveltejs/vite-plugin-svelte";
import { defineConfig } from "vite";

// The Blood server renders the HTML and loads this app into it, so there is no index.html here.
export default defineConfig({
  plugins: [svelte()],
  // The page comes from the Blood server's port, so assets need Vite's full address in development.
  server: { port: 5173, strictPort: true, origin: "http://localhost:5173" },
  build: { manifest: true, rollupOptions: { input: "src/app.ts" } },
});
