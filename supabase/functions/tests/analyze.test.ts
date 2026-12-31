import { test } from "node:test";
import assert from "node:assert/strict";
import { parseClaudeFood, type ClaudeFood } from "../_shared/claude.ts";
import { handleAnalyzeFood, noApiKey, withTimeLimit } from "../_shared/analyze.ts";
import { claimScanVia, type ScanQuota } from "../_shared/quota.ts";
import { fakeFetch } from "./helpers.ts";

const est = { kcal: 200, protein_g: 4, carbs_g: 44, fat_g: 0.4, sat_fat_g: 0.1, sodium_mg: 2, fiber_g: 0.6, sugar_g: 0 };

test("parseClaudeFood clamps and drops", () => {
  const base = { name: "Rice", fdc_query: "Rice, white, cooked", cooking_method: "boiled", confidence: "high",
    estimate: { kcal: 200, protein_g: 4, carbs_g: 44, fat_g: 0.4, sat_fat_g: 0.1, sodium_mg: 2, fiber_g: 0.6, sugar_g: 0 } };
  const r = parseClaudeFood(JSON.stringify({ is_food: true, notes: "", package: null, items: [
    { ...base, grams: 0 }, { ...base, grams: -5 }, { ...base, grams: 5000 }, { ...base, name: "  ", grams: 100 }] }));
  assert.deepEqual(r.items.map(i => i.grams), [1, 1, 2000]);
  assert.equal(parseClaudeFood(JSON.stringify({ is_food: true, notes: "", package: null, items: [] })).is_food, false);
  assert.throws(() => parseClaudeFood("not json"));
});

const item = (name: string, grams: number) => ({
  name, fdc_query: name, grams, cooking_method: "none", confidence: "high" as const, estimate: est,
});
const food = (items: ReturnType<typeof item>[]): ClaudeFood =>
  ({ is_food: true, notes: "ok", package: null, items });
const fdcHit = { foods: [{ fdcId: 123, description: "Chicken", foodNutrients: [{ nutrientId: 1008, value: 165 }] }] };

const call = (claude: () => Promise<ClaudeFood>, routes: Parameters<typeof fakeFetch>[0], init?: RequestInit, quota: ScanQuota = "ok") =>
  handleAnalyzeFood(
    new Request("http://x/analyze-food", init ?? { method: "POST", body: JSON.stringify({ image_base64: "AAAA", media_type: "image/jpeg" }) }),
    { fdcKey: "k", fetchFn: fakeFetch(routes), callClaude: claude, claimScan: async () => quota },
  );

test("usda match scales per 100 g", async () => {
  const res = await call(async () => food([item("Chicken", 150)]), [{ match: "api.nal.usda.gov", body: fdcHit }]);
  assert.equal(res.status, 200);
  const j = await res.json();
  assert.equal(j.items[0].source, "usda");
  assert.equal(j.items[0].source_ref, "123");
  assert.equal(j.items[0].nutrients.kcal, 247.5);
  assert.equal(j.totals.kcal, 247.5);
});

test("a USDA entry without sodium or carbs uses the AI's numbers for them, not 0", async () => {
  const [bread] = [{ ...item("Bread", 50), estimate: { ...est, kcal: 130, sodium_mg: 240, carbs_g: 25 } }];
  const partial = { foods: [{ fdcId: 9, description: "Bread", foodNutrients: [{ nutrientId: 1008, value: 250 }, { nutrientId: 1003, value: 9 }] }] };
  const j = await (await call(async () => food([bread]), [{ match: "api.nal.usda.gov", body: partial }])).json();
  assert.deepEqual([j.items[0].source, j.items[0].nutrients.kcal, j.items[0].nutrients.protein_g], ["usda", 125, 4.5]);
  assert.deepEqual([j.items[0].nutrients.sodium_mg, j.items[0].nutrients.carbs_g], [240, 25]);
  const noCalories = { foods: [{ fdcId: 9, description: "Bread", foodNutrients: [{ nutrientId: 1003, value: 9 }] }] };
  const k = await (await call(async () => food([bread]), [{ match: "api.nal.usda.gov", body: noCalories }])).json();
  assert.deepEqual([k.items[0].source, k.items[0].nutrients.kcal], ["ai_estimate", 130]);
});

test("a deleted account's leftover token gets no scans", async () => {
  const claim = claimScanVia("http://s", "k", fakeFetch([{ match: "claim_ai_scan", body: { code: "23503" }, status: 409 }]));
  assert.equal(await claim(new Request("http://x", { method: "POST" })), "unauthorized");
});

test("no FDC match falls back to estimate", async () => {
  let n = 0;
  const fetchRoutes = [{ match: "api.nal.usda.gov", get body() { return n++ === 0 ? fdcHit : { foods: [] }; } }];
  const res = await call(async () => food([item("Chicken", 150), item("Mystery", 100)]), fetchRoutes);
  const j = await res.json();
  assert.equal(j.items[1].source, "ai_estimate");
  assert.equal(j.items[1].source_ref, undefined);
  assert.deepEqual(j.items[1].nutrients, est);
  assert.equal(j.totals.kcal, 447.5);
});

test("FDC errors fall back to estimates", async () => {
  const res = await call(async () => food([item("A", 100), item("B", 100)]), [{ match: "api.nal.usda.gov", body: {}, status: 500 }]);
  assert.equal(res.status, 200);
  assert.deepEqual((await res.json()).items.map((i: { source: string }) => i.source), ["ai_estimate", "ai_estimate"]);
});

test("not food", async () => {
  const res = await call(async () => ({ is_food: false, notes: "desk", package: null, items: [] }), []);
  const j = await res.json();
  assert.equal(j.is_food, false);
  assert.deepEqual(j.items, []);
  assert.equal(j.totals.kcal, 0);
});

test("errors: claude failure, bad input, wrong method", async () => {
  const ok = async () => food([]);
  const res = await call(async () => { throw new Error("boom"); }, []);
  assert.equal(res.status, 502);
  assert.deepEqual(await res.json(), { error: "AI analysis failed" });
  const post = (b: unknown) => ({ method: "POST", body: JSON.stringify(b) });
  assert.equal((await call(ok, [], post({ media_type: "image/jpeg" }))).status, 400);
  assert.equal((await call(ok, [], post({ image_base64: "AAAA", media_type: "image/gif" }))).status, 400);
  assert.equal((await call(ok, [], { method: "POST", body: "nope" })).status, 400);
  assert.equal((await call(ok, [], { method: "GET" })).status, 405);
});

test("an Anthropic API error says which one, so a bad key or empty balance is visible", async () => {
  // Shape of the SDK's APIError: HTTP status plus the API's error body.
  const apiError = Object.assign(new Error("401 invalid x-api-key"),
    { status: 401, error: { type: "error", error: { type: "authentication_error", message: "invalid x-api-key" } } });
  const res = await call(async () => { throw apiError; }, []);
  assert.equal(res.status, 502);
  assert.deepEqual(await res.json(), { error: "AI analysis failed (401 authentication_error)" });
});

test("an overloaded or rate-limited model says the AI is busy (503), not a bare failure", async () => {
  for (const status of [529, 503, 429, 504]) {  // 529: Anthropic's overloaded_error; 504: timed out
    const busy = Object.assign(new Error(`${status} overloaded`), { status, error: { error: { type: "overloaded_error" } } });
    const res = await call(async () => { throw busy; }, []);
    assert.equal(res.status, 503);
    assert.deepEqual(await res.json(), { error: "The food AI is busy right now. Wait a minute and try again, or scan the barcode instead." });
  }
});

test("without an Anthropic key, a scan says the key is missing", async () => {
  const res = await call(() => noApiKey("AAAA", "image/jpeg"), []);
  assert.equal(res.status, 502);
  assert.deepEqual(await res.json(), { error: "AI analysis failed (missing_api_key)" });
});

test("withTimeLimit: passes answers and errors through, and hands the call an abort signal", async () => {
  const ok = food([]);
  let seen: AbortSignal | undefined;
  assert.equal(await withTimeLimit(async (_img, _mt, signal) => { seen = signal; return ok; })("A", "image/jpeg"), ok);
  assert.ok(seen instanceof AbortSignal);
  await assert.rejects(withTimeLimit(async () => { throw new Error("no credit"); })("A", "image/jpeg"), /no credit/);
});

test("withTimeLimit: a call that hangs is aborted and cut off with a 504", async () => {
  const timedOut = (e: unknown) => (e as { status?: number }).status === 504;
  const started = Date.now();
  // Hangs until aborted, like a request to an overloaded model.
  let aborted = false;
  const hang = (_img: string, _mt: string, signal?: AbortSignal) =>
    new Promise<ClaudeFood>((_, reject) => signal?.addEventListener("abort", () => { aborted = true; reject(signal.reason); }));
  await assert.rejects(withTimeLimit(hang, 50)("A", "image/jpeg"), timedOut);
  assert.equal(aborted, true);
  // Ignores the signal and never settles.
  await assert.rejects(withTimeLimit(() => new Promise<ClaudeFood>(() => {}), 50)("A", "image/jpeg"), timedOut);
  assert.ok(Date.now() - started < 1000);
});

test("scan quota: over the limit or signed out never reaches the model", async () => {
  let called = 0;
  const claude = async () => { called++; return food([]); };
  const limited = await call(claude, [], undefined, "limit");
  assert.equal(limited.status, 429);
  assert.match((await limited.json()).error, /AI photo scans/);
  assert.equal((await call(claude, [], undefined, "unauthorized")).status, 401);
  assert.equal(called, 0);
  // Bad input is rejected before it counts against the quota.
  let claimed = 0;
  const res = await handleAnalyzeFood(new Request("http://x", { method: "POST", body: "{}" }),
    { fdcKey: "k", fetchFn: fakeFetch([]), callClaude: claude, claimScan: async () => { claimed++; return "ok"; } });
  assert.equal(res.status, 400);
  assert.equal(claimed, 0);
});

test("claimScanVia maps PostgREST statuses and fails open on other errors", async () => {
  const req = new Request("http://x", { headers: { Authorization: "Bearer t" } });
  const via = (status: number) => claimScanVia("https://p.supabase.co", "anon", fakeFetch([{ match: "/rpc/claim_ai_scan", body: {}, status }]))(req);
  assert.equal(await via(200), "ok");
  assert.equal(await via(429), "limit");
  assert.equal(await via(401), "unauthorized");
  assert.equal(await via(403), "unauthorized");
  const err = console.error; console.error = () => {};
  try { assert.equal(await via(404), "ok"); } finally { console.error = err; }
});

test("a USDA lookup that hangs is cut off by its time limit", async (t) => {
  // Stand in for the 8 s limit with one that is already up; the fetch only ends when its signal does.
  t.mock.method(AbortSignal, "timeout", () => AbortSignal.abort(new Error("timed out")));
  const { searchFdc } = await import("../_shared/fdc.ts");
  const hang = ((_url: string, init?: RequestInit) => new Promise((_, reject) => {
    if (init?.signal?.aborted) reject(init.signal.reason);
  })) as unknown as typeof fetch;
  await assert.rejects(searchFdc("rice", ["Foundation"], "KEY", hang), /timed out/);
});
