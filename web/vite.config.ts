/// <reference types="vitest" />
import { defineConfig, loadEnv, type Plugin } from "vite";
import react from "@vitejs/plugin-react";

// supabase.ts has no committed anon key (rotation 2026-11-08) and throws
// at load without one, so a build without VITE_SUPABASE_ANON_KEY would
// ship a white screen. Fail the build instead, and refuse any key whose
// JWT payload is not role=anon. Never put the key in a message.
function requireAnonKey(): Plugin {
  return {
    name: "require-supabase-anon-key",
    config(_, { command, mode }) {
      if (command !== "build") return;
      const key =
        process.env["VITE_SUPABASE_ANON_KEY"] ??
        loadEnv(mode, process.cwd(), "VITE_")["VITE_SUPABASE_ANON_KEY"];
      if (!key) {
        throw new Error(
          "VITE_SUPABASE_ANON_KEY is missing or empty: build with the anon key from the stack env (see ops/deploy-audit-refactor.sh step 8).",
        );
      }
      let role: unknown;
      try {
        const payload = JSON.parse(
          Buffer.from(key.split(".")[1] ?? "", "base64url").toString("utf8"),
        ) as { role?: unknown };
        role = payload.role;
      } catch {
        role = undefined;
      }
      if (role !== "anon") {
        throw new Error(
          "VITE_SUPABASE_ANON_KEY is not a role=anon JWT: refusing to bundle it (see ops/deploy-audit-refactor.sh step 8).",
        );
      }
    },
  };
}

export default defineConfig({
  plugins: [react(), requireAnonKey()],
  test: {
    // supabase.ts throws at load without a key; tests that reach it
    // through store.ts without mocking it need a placeholder.
    env: { VITE_SUPABASE_ANON_KEY: "test-anon-key" },
  },
  server: {
    port: 5173,
    strictPort: true,
    // Vite 5 host-header check defense. Caddy reverse-proxies the dev
    // server so requests arrive with `Host: uncharted.eurekamd.cloud`,
    // which the default localhost-only allowlist rejects with 403.
    // Whitelist the dev subdomain explicitly.
    allowedHosts: ["uncharted.eurekamd.cloud"],
    proxy: {
      "/api": {
        target: "http://localhost:3030",
        changeOrigin: true,
        rewrite: (path) => path.replace(/^\/api/, ""),
      },
    },
  },
  build: {
    outDir: "dist",
    // Audit 2026-09-26 #12/#190/#196: Caddy served the .map files (full
    // sourcesContent) publicly. Vite empties dist/ on build, so they go.
    sourcemap: false,
    rollupOptions: {
      output: {
        // Vendor code that rarely changes gets its own hashed chunks, so
        // a redeploy of app code doesn't re-download it (audit #179).
        // Matched by path: the object form mis-assigns the CommonJS
        // react/react-dom modules and leaves them in the router chunk.
        manualChunks(id) {
          if (/[\\/]node_modules[\\/](react|react-dom|scheduler)[\\/]/.test(id))
            return "react";
          if (/[\\/]node_modules[\\/]react-router(-dom)?[\\/]/.test(id))
            return "router";
          return undefined;
        },
      },
    },
  },
});
