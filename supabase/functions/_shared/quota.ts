import type { FetchFn } from "./fdc.ts";

export type ScanQuota = "ok" | "unauthorized" | "limit";
export type ClaimScan = (req: Request) => Promise<ScanQuota>;

/** Counts one AI scan against the caller's daily allowance (`claim_ai_scan()`, migration 0005), as the caller. */
export function claimScanVia(supabaseUrl: string, anonKey: string, fetchFn: FetchFn): ClaimScan {
  return async (req) => {
    let res: Response;
    try {
      res = await fetchFn(`${supabaseUrl}/rest/v1/rpc/claim_ai_scan`, {
        method: "POST",
        headers: { apikey: anonKey, Authorization: req.headers.get("Authorization") ?? "", "Content-Type": "application/json" },
        body: "{}",
        signal: AbortSignal.timeout(8_000),
      });
    } catch (e) {  // no answer: like the database hiccup below
      console.error("claim_ai_scan failed", e instanceof Error ? e.message : String(e));
      return "ok";
    }
    if (res.status === 429) return "limit";
    // 409: the account was deleted. Its token still works for up to an hour, and there is no row left to count on.
    if (res.status === 401 || res.status === 403 || res.status === 409) return "unauthorized";
    // Anything else (the migration not applied yet, a database hiccup) shouldn't take scanning down.
    if (!res.ok) console.error("claim_ai_scan failed", res.status, await res.text());
    return "ok";
  };
}
