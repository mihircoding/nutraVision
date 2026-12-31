import { test } from "node:test";
import assert from "node:assert/strict";
import { ZERO, fromFdcOr, fromFdc, fromOff, scale, sum, barcodeVariants, titleCase, fdcFoodToItem, offProductToItem } from "../_shared/nutrients.ts";

test("fromFdc energy fallbacks and missing fields", () => {
  assert.deepEqual(fromFdc([{ nutrientId: 1008, value: 52 }, { nutrientId: 1003, value: 0.3 }, { nutrientId: 1093, value: 1 }]),
    { kcal: 52, protein_g: 0.3, carbs_g: 0, fat_g: 0, sat_fat_g: 0, sodium_mg: 1, fiber_g: 0, sugar_g: 0 });
  assert.equal(fromFdc([{ nutrientId: 2047, value: 100 }]).kcal, 100);
  assert.equal(fromFdc([{ nutrientId: 1062, value: 418.4 }]).kcal, 100);
  assert.equal(fromFdc([{ nutrientId: 1008 }]).kcal, 0);
  assert.equal(fromFdc([{ nutrientId: 1063, value: 15.8 }]).sugar_g, 15.8);
});
test("fromOff salt, kJ and strings", () => {
  assert.equal(fromOff({ sodium_100g: 0.4 }).sodium_mg, 400);
  assert.equal(fromOff({ salt_100g: 1 }).sodium_mg, 400);
  assert.equal(fromOff({ energy_100g: 1000 }).kcal, 239);
  assert.equal(fromOff({ "energy-kcal_100g": "120", "saturated-fat_100g": "2.5" }).sat_fat_g, 2.5);
});
test("scale and sum round to one decimal", () => {
  assert.equal(scale({ ...fromFdc([{ nutrientId: 1008, value: 165 }]) }, 1.5).kcal, 247.5);
  assert.equal(sum([scale(fromFdc([{ nutrientId: 1003, value: 1 }]), 0.33), scale(fromFdc([{ nutrientId: 1003, value: 1 }]), 0.33)]).protein_g, 0.6);
});
test("barcode variants", () => {
  assert.deepEqual(barcodeVariants("012345678905"), ["012345678905", "0012345678905"]);
  assert.deepEqual(barcodeVariants("0012345678905"), ["0012345678905", "012345678905"]);
  assert.deepEqual(barcodeVariants(" 4006381333931 "), ["4006381333931"]);
  // Short codes: 04252614 is printed for 042100005264.
  assert.deepEqual(barcodeVariants("04252614"), ["042100005264", "0042100005264", "04252614"]);
  assert.deepEqual(barcodeVariants("04252615"), ["04252615"]);  // wrong check digit for UPC-E
  assert.deepEqual(barcodeVariants("96385074"), ["96385074"]);  // EAN-8
});
test("titleCase", () => assert.equal(titleCase("GREEK YOGURT, PLAIN"), "Greek Yogurt, Plain"));
test("branded FDC food uses labeled serving", () => {
  const item = fdcFoodToItem({ fdcId: 2035482, description: "GREEK YOGURT", dataType: "Branded", brandName: "OCEAN SPRAY",
    servingSize: 30, servingSizeUnit: "g", householdServingFullText: "2 Tbsp",
    foodNutrients: [{ nutrientId: 1008, value: 400 }, { nutrientId: 1003, value: 3.33 }] });
  assert.deepEqual([item.name, item.brand, item.source, item.source_ref, item.serving_desc, item.serving_grams, item.per_serving.kcal],
    ["Greek Yogurt", "OCEAN SPRAY", "usda", "2035482", "2 Tbsp (30 g)", 30, 120]);
});
test("generic FDC food is per 100 g", () => {
  const item = fdcFoodToItem({ fdcId: 1, description: "Apples, raw", dataType: "Foundation", foodNutrients: [{ nutrientId: 2047, value: 52 }] });
  assert.deepEqual([item.name, item.serving_desc, item.serving_grams, item.per_serving.kcal], ["Apples, raw", "100 g", 100, 52]);
});
test("OFF product", () => {
  assert.equal(offProductToItem("1", { nutriments: {} }), null);
  const item = offProductToItem("3017620422003", { product_name: "Nutella", brands: "Ferrero", serving_size: "15 g", serving_quantity: "15",
    nutriments: { "energy-kcal_100g": 540, sodium_100g: 0.04 } })!;
  assert.deepEqual([item.source, item.serving_desc, item.serving_grams, item.per_serving.kcal, item.per_serving.sodium_mg],
    ["off", "15 g", 15, 81, 6]);
});
test("recorded fixtures map without NaN", async () => {
  const { readFile } = await import("node:fs/promises");
  for (const f of ["fdc_search_text.json", "fdc_search_barcode.json"]) {
    const foods = JSON.parse(await readFile(new URL(`./fixtures/${f}`, import.meta.url), "utf8")).foods;
    for (const item of foods.map(fdcFoodToItem)) for (const v of Object.values(item.per_serving)) assert.ok(Number.isFinite(v));
  }
});

test("kilojoules entered as calories are converted; real calories never are", () => {
  const fdc = (kcal: number, protein = 0, carbs = 0, fat = 0) => fromFdc([[1008, kcal], [1003, protein], [1005, carbs], [1004, fat]]
    .map(([nutrientId, value]) => ({ nutrientId, value }))).kcal;
  assert.equal(fdc(1580, 13, 68, 7), 377.6);  // oatmeal: 45 g showed 711 kcal
  assert.equal(fdc(1580), 377.6);             // nothing holds more than 900 kcal per 100 g
  assert.equal(fdc(420, 3, 20, 1), 100.4);    // possible as calories, but four times what the food adds up to
  assert.equal(fdc(929, 0, 0, 100), 929);     // oil, from a rounded label
  assert.equal(fdc(378, 13, 68, 7), 378);
  assert.equal(fdc(231), 231);                // spirits: the calories are alcohol, not in the macros
  assert.equal(fdc(29, 0.2, 1.6), 29);        // light beer
  assert.equal(fromOff({ "energy-kcal_100g": 1580, proteins_100g: 13, carbohydrates_100g: 68, fat_100g: 7 }).kcal, 377.6);
});

test("a serving that only repeats its weight is shown once", () => {
  const food = { fdcId: 1, description: "OATMEAL", dataType: "Branded", servingSize: 45, servingSizeUnit: "GRM", foodNutrients: [] };
  assert.equal(fdcFoodToItem({ ...food, householdServingFullText: "45 GRM" }).serving_desc, "45 g");
  assert.equal(fdcFoodToItem({ ...food, householdServingFullText: "1 packet" }).serving_desc, "1 packet (45 g)");
});

test("a drink's serving is in ml", () => {
  const cola = { fdcId: 1, description: "COLA", dataType: "Branded", servingSize: 355, servingSizeUnit: "MLT", foodNutrients: [] };
  assert.equal(fdcFoodToItem({ ...cola, householdServingFullText: "1 can" }).serving_desc, "1 can (355 ml)");
  assert.equal(fdcFoodToItem({ ...cola, servingSizeUnit: "ml" }).serving_desc, "355 ml");
});

test("a product says which nutrients its entry leaves out", () => {
  const nutrients = [1008, 1005, 1258, 1093].map((nutrientId) => ({ nutrientId, value: 0 }));
  const branded = { fdcId: 1, description: "SOUP", dataType: "Branded" };
  assert.equal(fdcFoodToItem({ ...branded, foodNutrients: nutrients }).missing, undefined);  // a listed 0 is a real 0
  assert.deepEqual(fdcFoodToItem({ ...branded, foodNutrients: nutrients.slice(0, 2) }).missing, ["saturated fat", "sodium"]);
  assert.deepEqual(fdcFoodToItem({ ...branded, dataType: "Foundation", foodNutrients: nutrients.slice(0, 2) }).missing, ["saturated fat", "sodium"]);
  assert.deepEqual(offProductToItem("1", { product_name: "Soup", nutriments: { energy_100g: 200, carbohydrates_100g: 5, salt_100g: "0" } })!.missing,
    ["saturated fat"]);
});

test("a plain food without listed calories gets them from its macros, and says when sodium is unknown", () => {
  const n = (nutrientId: number, value: number) => ({ nutrientId, value });
  const beans = fdcFoodToItem({ fdcId: 1, description: "Beans", dataType: "Foundation", foodNutrients: [n(1003, 20), n(1004, 0.9), n(1005, 60)] });
  assert.equal(beans.per_serving.kcal, 328.1);
  assert.deepEqual(beans.missing, ["sodium"]);
});

test("an estimated part of the fat is never more than the listed fat", () => {
  const list = [[1008, 40], [1003, 5], [1004, 0.5], [1005, 4]].map(([nutrientId, value]) => ({ nutrientId, value }));
  const n = fromFdcOr(list, 300, { ...ZERO, sat_fat_g: 12, sugar_g: 30, sodium_mg: 500 })!;
  assert.deepEqual([n.fat_g, n.sat_fat_g, n.carbs_g, n.sugar_g, n.sodium_mg], [1.5, 1.5, 12, 12, 500]);
});

test("potassium and phosphorus are left out when a food doesn't list them, never 0", () => {
  const banana = fromFdc([{ nutrientId: 1008, value: 89 }, { nutrientId: 1092, value: 358 }, { nutrientId: 1091, value: 22 }]);
  assert.deepEqual([banana.potassium_mg, banana.phosphorus_mg], [358, 22]);
  const unlisted = fromFdc([{ nutrientId: 1008, value: 89 }]);
  assert.ok(!("potassium_mg" in unlisted) && !("phosphorus_mg" in scale(unlisted, 2)));
  assert.equal(scale(banana, 1.18).potassium_mg, 422.4);
  assert.equal(sum([banana, unlisted, banana]).potassium_mg, 716);
  assert.ok(!("potassium_mg" in sum([unlisted])));
  assert.deepEqual([fromOff({ potassium_100g: "0.15" }).potassium_mg, fromOff({ potassium_100g: "" }).potassium_mg], [150, undefined]);
  // A photo's estimate fills the gap; the listed amount wins.
  const est = { ...ZERO, potassium_mg: 400, phosphorus_mg: 30 };
  const n = fromFdcOr([{ nutrientId: 1008, value: 89 }, { nutrientId: 1092, value: 358 }], 100, est)!;
  assert.deepEqual([n.potassium_mg, n.phosphorus_mg], [358, 30]);
});
