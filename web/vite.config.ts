import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";

// The UI and the API use separate origins. Local development and preview call
// http://127.0.0.1:3000 directly; a production build requires
// VITE_API_BASE_URL. Browser paths such as /traces/:id are SPA routes, not API
// paths, so there is no proxy or path rewrite.
export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    host: "127.0.0.1",
    port: 5173,
    strictPort: true,
    allowedHosts: ["localhost", "127.0.0.1"],
  },
  preview: {
    host: "127.0.0.1",
    port: 4173,
  },
});
