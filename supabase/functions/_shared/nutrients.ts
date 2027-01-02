export type Nutrients = {
  kcal: number; protein_g: number; carbs_g: number; fat_g: number;
  sat_fat_g: number; sodium_mg: number; fiber_g: number; sugar_g: number;
  /** Absent when the food doesn't list it: many labels don't, and 0 would tell a kidney patient it's safe. */
  potassium_mg?: number; phosphorus_mg?: number;
};
export const ZERO: Nutrients = { kcal: 0, protein_g: 0, carbs_g: 0, fat_g: 0, sat_fat_g: 0, sodium_mg: 0, fiber_g: 0, sugar_g: 0 };
const KEYS = ["kcal", "protein_g", "carbs_g", "fat_g", "sat_fat_g", "sodium_mg", "fiber_g", "sugar_g"] as const;
export const MINERALS = ["potassium_mg", "phosphorus_mg"] as const;

export type FoodItem = {
  name: string; brand?: string; source: "usda" | "off"; source_ref: string;
  serving_desc: string; serving_grams?: number; per_serving: Nutrients;
  /** What the food's entry leaves out. Those are 0 in `per_serving`, which the app must not take as "none". */
  missing?: string[];
};
export type FdcFood = {
  fdcId: number; description: string; dataType?: string; brandName?: string; brandOwner?: string;
  servingSize?: number; servingSizeUnit?: string; householdServingFullText?: string;
  foodNutrients: { nutrientId: number; value?: number }[];
};
export type OffProduct = {
  product_name?: string; brands?: string; serving_size?: string;
  serving_quantity?: number | string; nutriments?: Record<string, unknown>;
};

const r1 = (x: number) => Math.round(x * 10) / 10;
const num = (v: unknown) => {
  const n = typeof v === "string" && v.trim() !== "" ? Number(v) : v;
  return typeof n === "number" && Number.isFinite(n) ? n : 0;
};

export function scale(n: Nutrients, factor: number): Nutrients {
  const out = { ...ZERO };
  for (const k of KEYS) out[k] = r1(n[k] * factor);
  for (const k of MINERALS) if (n[k] !== undefined) out[k] = r1(n[k]! * factor);
  return out;
}

export function sum(list: Nutrients[]): Nutrients {
  const out = { ...ZERO };
  for (const n of list) {
    for (const k of KEYS) out[k] += n[k];
    for (const k of MINERALS) if (n[k] !== undefined) out[k] = r1((out[k] ?? 0) + n[k]!);
  }
  for (const k of KEYS) out[k] = r1(out[k]);
  return out;
}

/**
 * Some product entries have kilojoules in the calorie field, which would show four times the calories. Nothing holds
 * more than about 900 kcal per 100 g (pure fat). Below that it's kilojoules when it is about 4.184 times what the
 * protein, carbs and fat add up to; only from 350 up, since a drink's alcohol can also explain a lower number.
 */
function realKcal(per100: Nutrients): Nutrients {
  const { kcal, protein_g, carbs_g, fat_g } = per100;
  const ratio = kcal / (4 * protein_g + 4 * carbs_g + 9 * fat_g);
  const isKj = kcal > 1000 || (kcal >= 350 && ratio > 3.7 && ratio < 4.7);
  return isKj ? { ...per100, kcal: r1(kcal / 4.184) } : per100;
}

const ENERGY = [1008, 2047, 2048, 1062];
type FdcNutrients = { nutrientId: number; value?: number }[];
const hasNutrient = (list: FdcNutrients, ...ids: number[]) =>
  list.some((n) => ids.includes(n.nutrientId) && typeof n.value === "number");
const hasMacros = (list: FdcNutrients) => [1003, 1004, 1005].every((id) => hasNutrient(list, id));

/** `estimate` for the nutrients the health verdict needs that a USDA entry leaves out, or null if it lists no calories.
 *  Otherwise a salty food whose entry has no sodium would show 0 mg. */
export function fromFdcOr(list: FdcNutrients, grams: number, estimate: Nutrients): Nutrients | null {
  if (!hasNutrient(list, ...ENERGY) && !hasMacros(list)) return null;
  const out = scale(fromFdc(list), grams / 100);
  const ids: [(typeof KEYS)[number], number[]][] = [["protein_g", [1003]], ["carbs_g", [1005]], ["fat_g", [1004]],
    ["sat_fat_g", [1258]], ["sodium_mg", [1093]], ["fiber_g", [1079]], ["sugar_g", [2000, 1063]]];
  for (const [key, from] of ids) if (!hasNutrient(list, ...from)) out[key] = r1(estimate[key]);
  for (const k of MINERALS) if (out[k] === undefined && estimate[k] !== undefined) out[k] = r1(estimate[k]!);
  // Part of the listed fat and carbs, so never more, however different the estimate.
  out.sat_fat_g = Math.min(out.sat_fat_g, out.fat_g);
  out.sugar_g = Math.min(out.sugar_g, out.carbs_g);
  return out;
}

export function fromFdc(list: { nutrientId: number; value?: number }[]): Nutrients {
  const v = (id: number) => num(list.find((x) => x.nutrientId === id)?.value);
  let kcal = v(1008) || v(2047) || v(2048) || v(1062) / 4.184;
  // Some Foundation foods list no calories at all: work them out rather than show 0.
  if (!hasNutrient(list, ...ENERGY) && hasMacros(list)) kcal = 4 * v(1003) + 4 * v(1005) + 9 * v(1004);
  return realKcal({
    kcal: r1(kcal), protein_g: r1(v(1003)), carbs_g: r1(v(1005)), fat_g: r1(v(1004)),
    sat_fat_g: r1(v(1258)), sodium_mg: r1(v(1093)), fiber_g: r1(v(1079)), sugar_g: r1(v(2000) || v(1063)),  // 1063: Foundation foods
    ...(hasNutrient(list, 1092) && { potassium_mg: r1(v(1092)) }),
    ...(hasNutrient(list, 1091) && { phosphorus_mg: r1(v(1091)) }),
  });
}

export function fromOff(n: Record<string, unknown>): Nutrients {
  const v = (k: string) => num(n[k]);
  const has = (k: string) => n[k] !== undefined && n[k] !== null && n[k] !== "" && Number.isFinite(Number(n[k]));
  return realKcal({
    kcal: r1(v("energy-kcal_100g") || v("energy_100g") / 4.184),
    protein_g: r1(v("proteins_100g")), carbs_g: r1(v("carbohydrates_100g")), fat_g: r1(v("fat_100g")),
    sat_fat_g: r1(v("saturated-fat_100g")),
    sodium_mg: r1(v("sodium_100g") * 1000 || v("salt_100g") * 400),
    fiber_g: r1(v("fiber_100g")), sugar_g: r1(v("sugars_100g")),
    ...(has("potassium_100g") && { potassium_mg: r1(v("potassium_100g") * 1000) }),  // listed in grams
    ...(has("phosphorus_100g") && { phosphorus_mg: r1(v("phosphorus_100g") * 1000) }),
  });
}

/** The full 12-digit code (and its 13-digit form) of a short UPC-E one, as on soda cans; food databases list only those. */
function upcE(d: string): string[] {
  if (!/^[01]\d{7}$/.test(d)) return [];
  const [n, a, b, c, e, f, g, check] = d;
  const body = g <= "2" ? a + b + g + "0000" + c + e + f
    : g === "3" ? a + b + c + "00000" + e + f
    : g === "4" ? a + b + c + e + "00000" + f
    : a + b + c + e + f + "0000" + g;
  const digits = [...(n + body)].map(Number);
  const sum = digits.reduce((t, x, i) => t + x * (i % 2 ? 1 : 3), 0);
  if ((10 - (sum % 10)) % 10 !== Number(check)) return [];  // an ordinary 8-digit code
  return [n + body + check, "0" + n + body + check];
}

export function barcodeVariants(code: string): string[] {
  const d = code.replace(/\D/g, "");
  const out = [...upcE(d), d];
  if (d.length === 12) out.push("0" + d);
  if (d.length === 13 && d.startsWith("0")) out.push(d.slice(1));
  return [...new Set(out)].filter(Boolean);
}

export function titleCase(s: string): string {
  return s.toLowerCase().replace(/(^|[^a-z0-9'])([a-z])/g, (_, p, c) => p + c.toUpperCase());
}

/** The names of the nutrients the health verdict needs that `has` doesn't find. */
function missing(has: Record<string, boolean>): { missing?: string[] } {
  const names = Object.keys(has).filter((name) => !has[name]);
  return names.length ? { missing: names } : {};
}

export function fdcFoodToItem(food: FdcFood): FoodItem {
  const per100 = fromFdc(food.foodNutrients);
  const unit = food.servingSizeUnit?.toLowerCase();
  const size = food.servingSize;
  const labeled = food.dataType === "Branded" && size && size > 0 && ["g", "grm", "ml", "mlt"].includes(unit ?? "");
  const item: FoodItem = {
    name: food.dataType === "Branded" ? titleCase(food.description) : food.description, source: "usda", source_ref: String(food.fdcId),
    serving_desc: "100 g", serving_grams: 100, per_serving: per100,
  };
  const has = (...ids: number[]) => hasNutrient(food.foodNutrients, ...ids);
  Object.assign(item, missing({
    calories: has(...ENERGY) || hasMacros(food.foodNutrients), carbs: has(1005),
    // Plain foods with next to no fat often list only the total.
    "saturated fat": has(1258) || (food.dataType !== "Branded" && has(1004) && per100.fat_g < 1), sodium: has(1093),
  }));
  const brand = food.brandName ?? food.brandOwner;
  if (brand) item.brand = brand;
  if (labeled) {
    const text = food.householdServingFullText;
    const hh = text && !/^[\d.\s]+(g|grm|ml|mlt)$/i.test(text) ? text : undefined;  // "45 GRM" only repeats the weight
    const shown = unit?.startsWith("ml") ? "ml" : "g";  // the app reads the unit from here
    item.serving_desc = hh ? `${hh} (${size} ${shown})` : `${size} ${shown}`;
    item.serving_grams = size;
    item.per_serving = scale(per100, size / 100);
  }
  return item;
}

export function offProductToItem(code: string, p: OffProduct): FoodItem | null {
  if (!p.product_name) return null;
  const per100 = fromOff(p.nutriments ?? {});
  const q = num(p.serving_quantity);
  const item: FoodItem = {
    name: p.product_name, source: "off", source_ref: String(code),
    serving_desc: "100 g", serving_grams: 100, per_serving: per100,
  };
  if (p.brands) item.brand = p.brands;
  const has = (...keys: string[]) => keys.some((k) => ![undefined, null, ""].includes(p.nutriments?.[k] as string));
  Object.assign(item, missing({
    calories: has("energy-kcal_100g", "energy_100g"), carbs: has("carbohydrates_100g"),
    "saturated fat": has("saturated-fat_100g"), sodium: has("sodium_100g", "salt_100g"),
  }));
  if (q > 0) {
    item.serving_desc = p.serving_size ?? `${q} g`;
    item.serving_grams = q;
    item.per_serving = scale(per100, q / 100);
  }
  return item;
}
