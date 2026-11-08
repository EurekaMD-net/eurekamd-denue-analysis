/**
 * Supabase browser client.
 *
 * The anon key is injected at build time from the stack's env
 * (VITE_SUPABASE_ANON_KEY, read from /opt/supabase/.env by
 * ops/deploy-audit-refactor.sh step 8) and must never be committed:
 * a hard-coded fallback went dead at the 2026-11-08 rotation and
 * silently shipped a key that got 401. It still ends up in the bundle
 * (it is a public, RLS-bound value), but only the build env decides
 * which one. VITE_SUPABASE_URL overrides the URL for staging /
 * sell-time client deployments pointed at a different instance.
 *
 * Session storage: defaults to localStorage with the supabase-js v2
 * key `sb-<projectref>-auth-token`. Auto-refresh is on so a logged-in
 * tab survives the JWT exp boundary (~1 hour) without forcing the
 * user to re-enter the password.
 *
 * Auth only (audit #179): the app calls nothing but `supabase.auth.*`
 * (data goes through our own API), and createClient() also bundled
 * PostgREST, Storage, Realtime and Functions (~740 KB of source). The
 * AuthClient below is built the way createClient() built it, so the
 * storage key and request headers are unchanged and existing sessions
 * survive the switch.
 */

import { AuthClient } from "@supabase/supabase-js";

// Self-hosted Supabase reachable via Caddy at db.mycommit.net.
const DEFAULT_SUPABASE_URL = "https://db.mycommit.net";

const SUPABASE_URL =
  (import.meta.env["VITE_SUPABASE_URL"] as string | undefined) ??
  DEFAULT_SUPABASE_URL;

// No fallback on purpose: a build without the key must fail loudly
// in the browser console, not ship a key that gets 401.
const SUPABASE_ANON_KEY = import.meta.env["VITE_SUPABASE_ANON_KEY"] as
  | string
  | undefined;
if (!SUPABASE_ANON_KEY) {
  throw new Error(
    "VITE_SUPABASE_ANON_KEY is missing or empty at build time: rebuild with the anon key from the stack env (see ops/deploy-audit-refactor.sh step 8).",
  );
}

// createClient() normalises the URL with a trailing slash before
// resolving `auth/v1` against it and deriving the storage key.
const baseUrl = new URL(
  SUPABASE_URL.endsWith("/") ? SUPABASE_URL : `${SUPABASE_URL}/`,
);

export const supabase: { auth: InstanceType<typeof AuthClient> } = {
  auth: new AuthClient({
    url: new URL("auth/v1", baseUrl).href,
    headers: {
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
      apikey: SUPABASE_ANON_KEY,
    },
    storageKey: `sb-${baseUrl.hostname.split(".")[0]}-auth-token`,
    autoRefreshToken: true,
    persistSession: true,
    detectSessionInUrl: false,
  }),
};
