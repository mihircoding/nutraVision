import { MINERALS, type Nutrients } from "./nutrients.ts";

// Checks on what Claude answers: a photo or a typed text can try to put words in its mouth.

/** The most one dish or food can plausibly have; anything above is a slip. */
const LIMITS = { kcal: 5000, protein_g: 400, carbs_g: 600, fat_g: 400, sat_fat_g: 200, sodium_mg: 20_000, fiber_g: 100, sugar_g: 400 } as const;
const MINERAL_LIMITS = { potassium_mg: 10_000, phosphorus_mg: 5000 } as const;
export const NUTRIENTS = Object.keys(LIMITS) as (keyof typeof LIMITS)[];

export const isNum = (v: unknown): v is number => typeof v === "number" && Number.isFinite(v);
export const clamp = (v: number, min: number, max: number) => Math.round(Math.min(max, Math.max(min, v)) * 10) / 10;

/** One line of plain text: no line breaks (the app reads one food per line), control or invisible characters. */
export function line(v: unknown, max: number): string {
  if (typeof v !== "string") return "";
  const text = v.replace(/[\p{C}\p{Z}]+/gu, " ").trim();
  return text.length > max ? text.slice(0, max - 1).trimEnd() + "…" : text;
}

export const LINK = /https?:|www\.|\S@\S|\b[\w-]+\.(com|net|org|io|app|co)\b/i;
// A menu could print these to get them repeated as the app's own advice.
const CLAIM = /\b(safe|safely|guaranteed?|allergen[- ]free|cures?|instructions?|insulin|dos(e|age)|medic\w*)\b/i;
export const trusted = (text: string) => !LINK.test(text) && !CLAIM.test(text);

export const lines = (v: unknown, count: number, max: number) =>
  (Array.isArray(v) ? v : []).map((x) => line(x, max)).filter((x) => x && trusted(x)).slice(0, count);

/** Null when a number is missing; slips and contradictions are put right. */
export function checkNutrients(raw: Record<string, unknown> | null | undefined): Nutrients | null {
  if (!raw || typeof raw !== "object") return null;
  const out = {} as Nutrients;
  for (const k of NUTRIENTS) {
    const v = raw[k];
    if (!isNum(v)) return null;
    out[k] = clamp(v, 0, LIMITS[k]);
  }
  // Left out rather than 0 when missing: 0 would tell a kidney patient it's fine.
  for (const k of MINERALS) { const v = raw[k]; if (isNum(v) && v >= 0) out[k] = clamp(v, 0, MINERAL_LIMITS[k]); }
  out.sat_fat_g = Math.min(out.sat_fat_g, out.fat_g);
  out.sugar_g = Math.min(out.sugar_g, out.carbs_g);
  out.fiber_g = Math.min(out.fiber_g, out.carbs_g);
  // Far fewer calories than the protein, carbs and fat add up to can't be right.
  const fromMacros = 4 * out.protein_g + 4 * out.carbs_g + 9 * out.fat_g;
  if (out.kcal < fromMacros / 2) out.kcal = clamp(fromMacros, 0, LIMITS.kcal);
  return out;
}
