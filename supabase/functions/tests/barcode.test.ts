import { test } from "node:test";
import assert from "node:assert/strict";
import { handleFoodSearch } from "../_shared/search.ts";
import { fakeFetch } from "./helpers.ts";

const Authorization = `Bearer x.${btoa(JSON.stringify({ role: "authenticated" }))}.x`;
/** Whether scanning `barcode` finds the one USDA product, stored as `gtinUpc`. */
async function finds(barcode: string, gtinUpc: string): Promise<boolean> {
  const fetchFn = fakeFetch([
    { match: "api.nal.usda.gov", body: { foods: [{ fdcId: 5, description: "OATS", dataType: "Branded", gtinUpc, foodNutrients: [{ nutrientId: 1008, value: 380 }] }] } },
    { match: "openfoodfacts", body: {}, status: 404 }]);
  const res = await handleFoodSearch(new Request("http://x", { method: "POST", headers: { Authorization }, body: JSON.stringify({ barcode }) }), { fdcKey: "k", fetchFn });
  return (await res.json()).items.length === 1;
}

test("a USDA code padded with zeros matches the shorter code on the package, and the other way round", async () => {
  assert.ok(await finds("012345678905", "00012345678905"));
  assert.ok(await finds("0012345678905", "012345678905"));
  assert.ok(await finds("5000112637922", "05000112637922"));
  assert.ok(await finds("40170725", "00000040170725"));
});

test("another product's code still doesn't match", async () => {
  assert.equal(await finds("012345678905", "00012345678912"), false);
  assert.equal(await finds("012345678905", "12345678905000"), false);
  assert.equal(await finds("00000000", "00000000000000"), false);
});
