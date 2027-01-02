import { barcodeVariants, fdcFoodToItem, offProductToItem } from "./nutrients.ts";
import type { FdcFood, FoodItem } from "./nutrients.ts";
import { FdcLimitError, fetchOffProduct, searchFdc } from "./fdc.ts";
import type { FetchFn } from "./fdc.ts";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

/** Whether the caller is signed in. The app's public key is a valid token too, and anyone can copy it out of the app
 *  and use up everyone's USDA searches. Supabase has already checked the signature. */
function isSignedIn(req: Request): boolean {
  try {
    const payload = (req.headers.get("Authorization") ?? "").split(".")[1];
    return JSON.parse(atob(payload.replace(/-/g, "+").replace(/_/g, "/"))).role === "authenticated";
  } catch { return false; }
}

export async function handleFoodSearch(
  req: Request, deps: { fdcKey: string; fetchFn: FetchFn },
): Promise<Response> {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!isSignedIn(req)) return json({ error: "Sign in to search foods" }, 401);
  let body: { query?: unknown; barcode?: unknown };
  try { body = await req.json() ?? {}; } catch { body = {}; }
  const query = typeof body.query === "string" ? body.query.trim().slice(0, 200) : "";
  const barcode = typeof body.barcode === "string" ? body.barcode : "";
  const variants = barcodeVariants(barcode);
  if (query.length < 2 && variants.length === 0) return json({ error: "Send a query or a barcode" }, 400);

  const { fdcKey, fetchFn } = deps;
  try {
    let items: FoodItem[] = [];
    if (query.length >= 2) {
      const foods = await searchFdc(query, ["Foundation", "SR Legacy", "Survey (FNDDS)", "Branded"], fdcKey, fetchFn);
      items = foods.map(fdcFoodToItem);
    } else {
      // Either database can be down or over its limit; the other may still know the product.
      let failure: unknown;
      // USDA pads some codes with zeros, up to 14 digits.
      const bare = (code: string) => code.replace(/^0+/, "");
      const wanted = new Set(variants.map(bare).filter(Boolean));
      try {
        for (const v of variants) {
          const foods = await searchFdc(v, ["Branded"], fdcKey, fetchFn, 10) as (FdcFood & { gtinUpc?: string })[];
          const hit = foods.find((f) => f.gtinUpc && wanted.has(bare(f.gtinUpc.trim())));
          if (hit) { items = [fdcFoodToItem(hit)]; break; }
        }
      } catch (e) { failure = e; }
      for (const v of items.length ? [] : variants) {
        const p = await fetchOffProduct(v, fetchFn);
        const item = p && offProductToItem(v, p);
        if (item) { items = [item]; break; }
      }
      // Not found in one and no answer from the other: "unknown product" would be wrong.
      if (!items.length && failure) throw failure;
    }
    return json({ items });
  } catch (e) {
    if (e instanceof FdcLimitError) return json({ error: "Food search is busy. Try again in a few minutes." }, 503);
    return json({ error: "Food database unavailable" }, 502);
  }
}
