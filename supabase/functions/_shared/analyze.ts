import { fromFdc, scale, sum, ZERO } from "./nutrients.ts";
import type { Nutrients } from "./nutrients.ts";
import { searchFdc } from "./fdc.ts";
import type { FetchFn } from "./fdc.ts";
import type { ClaudeFood } from "./claude.ts";
import type { ClaimScan } from "./quota.ts";

export type CallClaude = (imageB64: string, mediaType: string) => Promise<ClaudeFood>;

/** Tries each vision model in order (Claude, then Gemini) and returns the first answer. Each failure is logged;
 *  if all fail, the last error is thrown so the app shows the most relevant reason. */
export function firstSuccessful(callers: CallClaude[]): CallClaude {
  return async (imageB64, mediaType) => {
    if (callers.length === 0) throw new Error("No AI key configured (set ANTHROPIC_API_KEY or GEMINI_API_KEY)");
    let last: unknown;
    for (const [i, call] of callers.entries()) {
      try {
        return await call(imageB64, mediaType);
      } catch (e) {
        last = e;
        if (i < callers.length - 1) {
          console.warn("vision model failed, trying the next one:", e instanceof Error ? e.message : String(e));
        }
      }
    }
    throw last;
  };
}
export type AnalyzedItem = {
  name: string; grams: number; confidence: "high" | "medium" | "low";
  source: "usda" | "ai_estimate"; source_ref?: string; nutrients: Nutrients;
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export async function handleAnalyzeFood(
  req: Request, deps: { fdcKey: string; fetchFn: FetchFn; callClaude: CallClaude; claimScan: ClaimScan },
): Promise<Response> {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  let body: { image_base64?: unknown; media_type?: unknown };
  try { body = await req.json() ?? {}; } catch { body = {}; }
  const img = body.image_base64;
  const mt = body.media_type;
  if (typeof img !== "string" || img.length === 0 || img.length > 1_500_000 || (mt !== "image/jpeg" && mt !== "image/png")) {
    return json({ error: "Send image_base64 (jpeg/png, under 1.5 MB) and media_type" }, 400);
  }

  const quota = await deps.claimScan(req);
  if (quota === "unauthorized") return json({ error: "Sign in to scan food" }, 401);
  if (quota === "limit") {
    return json({ error: "You have used today's AI photo scans. Search or scan a barcode instead, or try again tomorrow." }, 429);
  }

  let food: ClaudeFood;
  try { food = await deps.callClaude(img, mt); } catch (e) {
    // Log and surface the API's status and error type (never the key) so a bad key, an empty balance or an
    // unsupported parameter shows up in the function logs and in the app instead of a bare "failed".
    const status = (e as { status?: unknown }).status;
    const type = (e as { error?: { error?: { type?: unknown } } }).error?.error?.type;
    console.error("Claude call failed:", status ?? "-", type ?? "-", e instanceof Error ? e.message : String(e));
    if (status === 503 || status === 429) {  // overloaded or rate-limited: temporary, so say so
      return json({ error: "The food AI is busy right now. Wait a minute and try again, or scan the barcode instead." }, 503);
    }
    const detail = typeof status === "number" ? ` (${status}${typeof type === "string" ? " " + type : ""})` : "";
    return json({ error: "AI analysis failed" + detail }, 502);
  }
  if (!food.is_food) return json({ is_food: false, items: [], totals: ZERO, notes: food.notes });

  const items: AnalyzedItem[] = await Promise.all(food.items.map(async (it): Promise<AnalyzedItem> => {
    try {
      const [hit] = await searchFdc(it.fdc_query, ["Survey (FNDDS)", "Foundation", "SR Legacy"], deps.fdcKey, deps.fetchFn, 5);
      if (hit) {
        return {
          name: it.name, grams: it.grams, confidence: it.confidence, source: "usda",
          source_ref: String(hit.fdcId), nutrients: scale(fromFdc(hit.foodNutrients), it.grams / 100),
        };
      }
    } catch { /* fall through to the AI estimate */ }
    return { name: it.name, grams: it.grams, confidence: it.confidence, source: "ai_estimate", nutrients: it.estimate };
  }));
  return json({ is_food: true, items, totals: sum(items.map((i) => i.nutrients)), notes: food.notes });
}
