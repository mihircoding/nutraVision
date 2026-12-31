import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { handleFoodSearch } from "../_shared/search.ts";
import { fakeFetch } from "./helpers.ts";

const fx = (name: string) => JSON.parse(readFileSync(new URL(`./fixtures/${name}`, import.meta.url), "utf8"));
const textFx = fx("fdc_search_text.json");
const barcodeFx = fx("fdc_search_barcode.json");
const offFx = fx("off_product.json");

const bearer = (role: string) => `Bearer h.${Buffer.from(JSON.stringify({ role, name: "Zoë?>" })).toString("base64url")}.s`;
const call = (init: RequestInit, routes: Parameters<typeof fakeFetch>[0]) =>
  handleFoodSearch(new Request("http://x/food-search", { headers: { Authorization: bearer("authenticated") }, ...init }), { fdcKey: "k", fetchFn: fakeFetch(routes) });
const post = (body: unknown) => ({ method: "POST", body: JSON.stringify(body) });

test("text query returns FDC items", async () => {
  const res = await call(post({ query: "greek yogurt" }), [{ match: "api.nal.usda.gov", body: textFx }]);
  assert.equal(res.status, 200);
  const { items } = await res.json();
  assert.equal(items.length, textFx.foods.length);
  assert.equal(items[0].source, "usda");
});

test("barcode matches FDC via EAN-13 variant", async () => {
  const res = await call(post({ barcode: "0031200037206" }), [{ match: "api.nal.usda.gov", body: barcodeFx }]);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).items.length, 1);
});

test("barcode falls back to Open Food Facts", async () => {
  const res = await call(post({ barcode: "3017620422003" }), [
    { match: "api.nal.usda.gov", body: { foods: [] } },
    { match: "openfoodfacts", body: offFx },
  ]);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).items[0].source, "off");
});

test("barcode still uses Open Food Facts when USDA is down or over its limit", async () => {
  const res = await call(post({ barcode: "3017620422003" }), [
    { match: "api.nal.usda.gov", body: {}, status: 429 },
    { match: "openfoodfacts", body: offFx },
  ]);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).items[0].source, "off");
});

test("a barcode isn't called unknown when a database couldn't be asked", async () => {
  const res = await call(post({ barcode: "3017620422003" }), [
    { match: "api.nal.usda.gov", body: {}, status: 500 },
    { match: "openfoodfacts", body: { status: 0 } },
  ]);
  assert.equal(res.status, 502);
});

test("over the USDA limit says to try again later", async () => {
  const res = await call(post({ query: "rice" }), [{ match: "api.nal.usda.gov", body: {}, status: 429 }]);
  assert.equal(res.status, 503);
  assert.match((await res.json()).error, /busy/i);
});

test("barcode found nowhere returns empty items", async () => {
  const res = await call(post({ barcode: "3017620422003" }), [
    { match: "api.nal.usda.gov", body: { foods: [] } },
    { match: "openfoodfacts", body: { status: 0 } },
  ]);
  assert.equal(res.status, 200);
  assert.deepEqual((await res.json()).items, []);
});

test("bad input, wrong method and upstream failure", async () => {
  assert.equal((await call(post({}), [])).status, 400);
  assert.equal((await call(post({ query: "a" }), [])).status, 400);
  assert.equal((await call({ method: "POST", body: "nope" }, [])).status, 400);
  assert.equal((await call({ method: "GET" }, [])).status, 405);
  const res = await call(post({ query: "rice" }), [{ match: "api.nal.usda.gov", body: {}, status: 500 }]);
  assert.equal(res.status, 502);
  assert.deepEqual(await res.json(), { error: "Food database unavailable" });
});

test("only signed-in people can search: the app's public key is not enough", async () => {
  const routes = [{ match: "api.nal.usda.gov", body: textFx }];
  for (const headers of [{ Authorization: bearer("anon") }, { Authorization: "Bearer junk" }, {}]) {
    assert.equal((await call({ ...post({ query: "rice" }), headers }, routes)).status, 401);
  }
});
