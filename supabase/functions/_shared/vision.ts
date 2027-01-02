import { line } from "./answers.ts";
import { MODEL } from "./claude.ts";
import type { ClaimScan } from "./quota.ts";

// What every AI scan (food, menu, a typed meal) shares: the request checks, the daily allowance, the Claude call and
// the errors.

/** Asks Claude about the photo. `signal` aborts when its time is up. `note` is what the person typed about it. */
export type CallVision<T> = (imageB64: string, mediaType: string, signal?: AbortSignal, note?: string) => Promise<T>;
/** Asks Claude about a typed description. */
export type CallText<T> = (text: string, signal?: AbortSignal) => Promise<T>;

/** Stands in for Claude when no key is set: the function still starts, and each scan says what's missing. */
export const noApiKey = async (..._asked: unknown[]): Promise<never> => {
  throw Object.assign(new Error("No AI key configured (set ANTHROPIC_API_KEY)"), { error: { error: { type: "missing_api_key" } } });
};

/** Gives `call` at most `ms`: an overloaded model can hang without answering, and the scan should fail with a reason,
 *  not wait until the function is shut down (the app then shows "Analyzing…" forever). Rejects as soon as time is up,
 *  even if `call` ignores the signal and never settles; `askAboutPhoto` treats status 504 like "busy". */
export function withTimeLimit<T>(call: CallVision<T>, ms = TIME_LIMIT_MS): CallVision<T> {
  return (imageB64, mediaType, _signal, note) => limited((signal) => call(imageB64, mediaType, signal, note), ms);
}

/** `withTimeLimit` for a typed description. */
export function withTextTimeLimit<T>(call: CallText<T>, ms = TIME_LIMIT_MS): CallText<T> {
  return (text) => limited((signal) => call(text, signal), ms);
}

const TIME_LIMIT_MS = 45_000;

function limited<T>(ask: (signal: AbortSignal) => Promise<T>, ms: number): Promise<T> {
  return new Promise((resolve, reject) => {
    const signal = AbortSignal.timeout(ms);
    const onAbort = () => reject(Object.assign(new Error(`Claude timed out after ${ms} ms`), { status: 504 }));
    signal.addEventListener("abort", onAbort, { once: true });
    ask(signal).then(resolve, reject).finally(() => signal.removeEventListener("abort", onAbort));
  });
}

/** One kind of scan: what Claude is told, the shape it must answer in, and `parse`, which checks that answer. */
export type PhotoQuestion<T> = { system: string; question: string; schema: object; maxTokens: number; parse: (text: string) => T };

/** The part of the Anthropic SDK's client used here; the SDK itself is only imported by each function's index.ts. */
export type ClaudeClient = {
  // deno-lint-ignore no-explicit-any
  beta: { messages: { create: (body: any, options?: { signal?: AbortSignal }) => PromiseLike<any> } };
};

/** Someone's own words, marked off as data: as a JSON string without "<", they can't close the tag around them. */
const quoted = (tag: string, text: string) => `<${tag}>${JSON.stringify(text).replaceAll("<", "\\u003c")}</${tag}>`;

export function claudeCaller<T>(client: ClaudeClient, ask: PhotoQuestion<T>): CallVision<T> {
  return (data, mediaType, signal, note) => askClaude(client, ask, [
    { type: "image", source: { type: "base64", media_type: mediaType, data } },
    { type: "text", text: ask.question + (note ? `\n\n${quoted("meal_note", note)}` : "") },
  ], signal);
}

export function claudeTextCaller<T>(client: ClaudeClient, ask: PhotoQuestion<T>): CallText<T> {
  return (text, signal) => askClaude(client, ask, [
    { type: "text", text: `${ask.question}\n\n${quoted("meal_description", text)}` },
  ], signal);
}

async function askClaude<T>(client: ClaudeClient, ask: PhotoQuestion<T>, content: object[], signal?: AbortSignal): Promise<T> {
  const res = await client.beta.messages.create({
    model: MODEL, max_tokens: ask.maxTokens,
    betas: ["server-side-fallback-2026-07-01"], fallbacks: "default",
    output_config: { effort: "low", format: { type: "json_schema", schema: ask.schema } },
    system: ask.system,
    messages: [{ role: "user", content }],
  }, { signal });  // withTimeLimit's time limit
  if (res.stop_reason === "refusal") throw new Error("refused");
  if (res.stop_reason === "max_tokens") {  // the JSON is cut off
    throw Object.assign(new Error("The answer didn't fit"), { error: { error: { type: "max_tokens" } } });
  }
  const text = res.content.find((b: { type: string }) => b.type === "text");
  try { return ask.parse(text && "text" in text ? text.text : ""); } catch (e) {
    // JSON's own message quotes the answer, which can hold what someone typed, and this ends up in the logs.
    throw e instanceof SyntaxError ? new Error("The answer isn't JSON") : e;
  }
}

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

/** Longest note with a photo, and longest typed meal. The app stops there too (`MealText` in NutraCore). */
export const MAX_NOTE = 200;
export const MAX_TEXT = 500;

/** What someone typed, on one line and without invisible characters. Null when it isn't text or is too long. */
function typed(value: unknown, max: number): string | null {
  if (typeof value !== "string" || value.length > 4 * max) return null;
  const text = line(value.trim().replace(/\s*[\r\n]+\s*/g, ", "), Infinity);
  return text.length > max ? null : text;
}

async function bodyOf(req: Request): Promise<Record<string, unknown>> {
  try { return await req.json() ?? {}; } catch { return {}; }
}

/** What to tell the user: `ifBusy` ends the "busy" message with something else to try; `ifTooLong` is for answers
 *  that don't fit. Only a scan that `takesNote` reads the note sent with the photo. */
type Say = { ifBusy: string; ifTooLong?: string; takesNote?: boolean };

/** Checks the request, counts the scan and asks Claude. A Response is an error to send back as it is. */
export async function askAboutPhoto<T>(
  req: Request, deps: { callClaude: CallVision<T>; claimScan: ClaimScan }, say: Say,
): Promise<Response | { answer: T }> {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const { image_base64: img, media_type: mt, note } = await bodyOf(req);
  if (typeof img !== "string" || img.length === 0 || img.length > 1_500_000 || (mt !== "image/jpeg" && mt !== "image/png")) {
    return json({ error: "Send image_base64 (jpeg/png, under 1.5 MB) and media_type" }, 400);
  }
  const words = typed(say.takesNote && note || "", MAX_NOTE);
  if (words === null) return json({ error: `Keep the note under ${MAX_NOTE} characters.` }, 400);

  return claimAndAsk(req, deps.claimScan, () => deps.callClaude(img, mt, undefined, words || undefined), say);
}

/** `askAboutPhoto` for a typed description. */
export async function askAboutText<T>(
  req: Request, deps: { callClaude: CallText<T>; claimScan: ClaimScan }, say: Say,
): Promise<Response | { answer: T }> {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const text = typed((await bodyOf(req)).text, MAX_TEXT);
  if (text === null) return json({ error: `Describe the meal in up to ${MAX_TEXT} characters.` }, 400);
  if (text.length < 2) return json({ error: "Describe what you ate or drank." }, 400);

  return claimAndAsk(req, deps.claimScan, () => deps.callClaude(text), say);
}

async function claimAndAsk<T>(req: Request, claimScan: ClaimScan, ask: () => Promise<T>, say: Say): Promise<Response | { answer: T }> {
  const quota = await claimScan(req);
  if (quota === "unauthorized") return json({ error: "Sign in to scan food" }, 401);
  if (quota === "limit") {
    return json({ error: "You have used today's AI photo scans and meal descriptions. Search or scan a barcode instead, or try again tomorrow." }, 429);
  }

  try { return { answer: await ask() }; } catch (e) {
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
