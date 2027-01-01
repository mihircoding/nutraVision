import { MODEL } from "./claude.ts";
import type { ClaimScan } from "./quota.ts";

// What every AI photo scan (food, menu) shares: the request checks, the daily allowance, the Claude call and the errors.

/** Asks Claude about the photo. `signal` aborts when its time is up. */
export type CallVision<T> = (imageB64: string, mediaType: string, signal?: AbortSignal) => Promise<T>;

/** Stands in for Claude when no key is set: the function still starts, and each scan says what's missing. */
export const noApiKey: CallVision<never> = async () => {
  throw Object.assign(new Error("No AI key configured (set ANTHROPIC_API_KEY)"), { error: { error: { type: "missing_api_key" } } });
};

/** Gives `call` at most `ms`: an overloaded model can hang without answering, and the scan should fail with a reason,
 *  not wait until the function is shut down (the app then shows "Analyzing…" forever). Rejects as soon as time is up,
 *  even if `call` ignores the signal and never settles; `askAboutPhoto` treats status 504 like "busy". */
export function withTimeLimit<T>(call: CallVision<T>, ms = 45_000): CallVision<T> {
  return (imageB64, mediaType) => new Promise((resolve, reject) => {
    const signal = AbortSignal.timeout(ms);
    const onAbort = () => reject(Object.assign(new Error(`Claude timed out after ${ms} ms`), { status: 504 }));
    signal.addEventListener("abort", onAbort, { once: true });
    call(imageB64, mediaType, signal).then(resolve, reject).finally(() => signal.removeEventListener("abort", onAbort));
  });
}

/** One kind of scan: what Claude is told, the shape it must answer in, and `parse`, which checks that answer. */
export type PhotoQuestion<T> = { system: string; question: string; schema: object; maxTokens: number; parse: (text: string) => T };

/** The part of the Anthropic SDK's client used here; the SDK itself is only imported by each function's index.ts. */
export type ClaudeClient = {
  // deno-lint-ignore no-explicit-any
  beta: { messages: { create: (body: any, options?: { signal?: AbortSignal }) => PromiseLike<any> } };
};

export function claudeCaller<T>(client: ClaudeClient, ask: PhotoQuestion<T>): CallVision<T> {
  return async (data, mediaType, signal) => {
    const res = await client.beta.messages.create({
      model: MODEL, max_tokens: ask.maxTokens,
      betas: ["server-side-fallback-2026-07-01"], fallbacks: "default",
      output_config: { effort: "low", format: { type: "json_schema", schema: ask.schema } },
      system: ask.system,
      messages: [{ role: "user", content: [
        { type: "image", source: { type: "base64", media_type: mediaType, data } },
        { type: "text", text: ask.question },
      ] }],
    }, { signal });  // withTimeLimit's time limit
    if (res.stop_reason === "refusal") throw new Error("refused");
    if (res.stop_reason === "max_tokens") {  // the JSON is cut off
      throw Object.assign(new Error("The answer didn't fit"), { error: { error: { type: "max_tokens" } } });
    }
    const text = res.content.find((b: { type: string }) => b.type === "text");
    return ask.parse(text && "text" in text ? text.text : "");
  };
}

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

/** Checks the request, counts the scan and asks Claude. A Response is an error to send back as it is.
 *  `ifBusy` ends the "busy" message with something else to try; `ifTooLong` is for answers that don't fit. */
export async function askAboutPhoto<T>(
  req: Request, deps: { callClaude: CallVision<T>; claimScan: ClaimScan }, say: { ifBusy: string; ifTooLong?: string },
): Promise<Response | { answer: T }> {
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

  try { return { answer: await deps.callClaude(img, mt) }; } catch (e) {
    // Log and surface the API's status and error type (never the key) so a bad key, an empty balance or an
    // unsupported parameter shows up in the function logs and in the app instead of a bare "failed".
    const status = (e as { status?: unknown }).status;
    const type = (e as { error?: { error?: { type?: unknown } } }).error?.error?.type;
    console.error("Claude call failed:", status ?? "-", type ?? "-", e instanceof Error ? e.message : String(e));
    // Overloaded (Anthropic's 529, or 503), rate-limited or timed out: temporary.
    if (status === 529 || status === 503 || status === 429 || status === 504) {
      return json({ error: `The food AI is busy right now. Wait a minute and try again, or ${say.ifBusy}.` }, 503);
    }
    if (type === "max_tokens" && say.ifTooLong) return json({ error: say.ifTooLong }, 422);
    const detail = [status, type].filter((v) => typeof v === "number" || typeof v === "string").join(" ");
    return json({ error: "AI analysis failed" + (detail && ` (${detail})`) }, 502);
  }
}
