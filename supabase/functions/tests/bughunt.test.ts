import { test } from "node:test";
import assert from "node:assert/strict";
import type { ClaudeFood } from "../_shared/claude.ts";
import { handleAnalyzeText } from "../_shared/analyze.ts";
import { claimScanVia, type ClaimScan } from "../_shared/quota.ts";
import { offProductToItem } from "../_shared/nutrients.ts";
import { fakeFetch } from "./helpers.ts";

const none = { protein_g: 0, carbs_g: 0, fat_g: 0, sat_fat_g: 0, sodium_mg: 0, fiber_g: 0, sugar_g: 0 };
const hit = (fdcId: number, kcal: number) => ({ fdcId, description: "x", foodNutrients: [{ nutrientId: 1008, value: kcal }] });

async function look(kcal: number, grams: number, foods: unknown[], claimScan: ClaimScan = async () => "ok") {
  const food: ClaudeFood = { is_food: true, notes: "", package: null,
    items: [{ name: "x", fdc_query: "x", grams, cooking_method: "none", confidence: "high", estimate: { kcal, ...none } }] };
  const res = await handleAnalyzeText(new Request("http://x", { method: "POST", body: JSON.stringify({ text: "a food" }) }),
    { fdcKey: "k", fetchFn: fakeFetch([{ match: "api.nal.usda.gov", body: { foods } }]), callClaude: async () => food, claimScan });
  assert.equal(res.status, 200);
  const { source, source_ref, nutrients } = (await res.json()).items[0];
  return [source, source_ref, nutrients.kcal];
}

test("a USDA match in another form (coffee powder for a cup of coffee) is passed over", async () => {
  assert.deepEqual(await look(2, 240, [hit(1, 353), hit(2, 1)]), ["usda", "2", 2.4]);
  assert.deepEqual(await look(230, 180, [hit(3, 360)]), ["ai_estimate", undefined, 230]);  // dry rice for 180 g cooked
});

test("a USDA match that only differs as estimates do is still used", async () => {
  assert.deepEqual(await look(300, 150, [hit(1, 165)]), ["usda", "1", 247.5]);
  assert.deepEqual(await look(5, 100, [hit(1, 23)]), ["usda", "1", 23]);
  assert.deepEqual(await look(0, 250, [hit(1, 1)]), ["usda", "1", 2.5]);
});

test("a scan goes on when the daily count can't be reached", async () => {
  const down = claimScanVia("http://s", "k", (async () => { throw new TypeError("connection refused"); }) as typeof fetch);
  assert.equal((await look(100, 100, [hit(1, 100)], down))[0], "usda");
});

test("an Open Food Facts number that is null counts as not listed", () => {
  const item = offProductToItem("1", { product_name: "Soup", nutriments: { "energy-kcal_100g": 40, carbohydrates_100g: 5, "saturated-fat_100g": 1, sodium_100g: null } });
  assert.deepEqual(item?.missing, ["sodium"]);
});
