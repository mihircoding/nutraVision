import { fromFdcOr, sum, ZERO } from "./nutrients.ts";
import type { Nutrients } from "./nutrients.ts";
import { searchFdc } from "./fdc.ts";
import type { FetchFn } from "./fdc.ts";
import type { ClaudeFood } from "./claude.ts";
import type { ClaimScan } from "./quota.ts";
import { askAboutPhoto, askAboutText, json, type CallText, type CallVision } from "./vision.ts";

export { noApiKey, withTimeLimit } from "./vision.ts";
export type CallClaude = CallVision<ClaudeFood>;

type Usda = { fdcKey: string; fetchFn: FetchFn };

export type AnalyzedItem = {
  name: string; grams: number; confidence: "high" | "medium" | "low";
  source: "usda" | "ai_estimate"; source_ref?: string; nutrients: Nutrients;
};

export async function handleAnalyzeFood(
  req: Request, deps: Usda & { callClaude: CallClaude; claimScan: ClaimScan },
): Promise<Response> {
  const asked = await askAboutPhoto(req, deps, { ifBusy: "scan the barcode instead", takesNote: true });
  return asked instanceof Response ? asked : withNutrients(asked.answer, deps);
}

/** A typed meal, answered in the same shape as a photo. Only the text goes to Claude. */
export async function handleAnalyzeText(
  req: Request, deps: Usda & { callClaude: CallText<ClaudeFood>; claimScan: ClaimScan },
): Promise<Response> {
  const asked = await askAboutText(req, deps, { ifBusy: "search for the food instead" });
  return asked instanceof Response ? asked : withNutrients(asked.answer, deps);
}

/** USDA's first match can be another form of the food, such as coffee powder for a cup of coffee, with many times the
 *  calories. A match counts when it is within 2.5 times the AI's own number, or within 40 kcal per 100 g of it. */
function plausible(kcal: number, estimate: number, grams: number): boolean {
  const [low, high] = kcal < estimate ? [kcal, estimate] : [estimate, kcal];
  return high <= low * 2.5 || (high - low) * 100 <= 40 * grams;
}

/** Looks each food up at USDA; the AI's own numbers stand in where it has none. */
async function withNutrients(food: ClaudeFood, deps: Usda): Promise<Response> {
  if (!food.is_food) return json({ is_food: false, items: [], totals: ZERO, notes: food.notes });

  const items: AnalyzedItem[] = await Promise.all(food.items.map(async (it): Promise<AnalyzedItem> => {
    try {
      const hits = await searchFdc(it.fdc_query, ["Survey (FNDDS)", "Foundation", "SR Legacy"], deps.fdcKey, deps.fetchFn, 5);
      for (const hit of hits) {
        const nutrients = fromFdcOr(hit.foodNutrients, it.grams, it.estimate);
        if (nutrients && plausible(nutrients.kcal, it.estimate.kcal, it.grams)) {
          return {
            name: it.name, grams: it.grams, confidence: it.confidence, source: "usda",
            source_ref: String(hit.fdcId), nutrients,
          };
        }
      }
    } catch { /* fall through to the AI estimate */ }
    return { name: it.name, grams: it.grams, confidence: it.confidence, source: "ai_estimate", nutrients: it.estimate };
  }));
  return json({ is_food: true, items, totals: sum(items.map((i) => i.nutrients)), notes: food.notes });
}
