import type { FdcFood, OffProduct } from "./nutrients.ts";

export type FetchFn = typeof fetch;

/** A food database that hangs must not hold the search, or a finished photo scan, open. */
const TIMEOUT_MS = 8_000;

/** USDA refused because this key has used up its searches for the hour. */
export class FdcLimitError extends Error {}

export async function searchFdc(
  query: string, dataTypes: string[], apiKey: string, fetchFn: FetchFn, pageSize = 25,
): Promise<FdcFood[]> {
  const res = await fetchFn(`https://api.nal.usda.gov/fdc/v1/foods/search?api_key=${encodeURIComponent(apiKey)}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ query, dataType: dataTypes, pageSize }),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (res.status === 429) throw new FdcLimitError("fdc 429");
  if (!res.ok) throw new Error(`fdc ${res.status}`);
  const body = await res.json();
  return (body.foods ?? []) as FdcFood[];
}

export async function fetchOffProduct(code: string, fetchFn: FetchFn): Promise<OffProduct | null> {
  const res = await fetchFn(
    `https://world.openfoodfacts.org/api/v2/product/${code}.json?fields=product_name,brands,serving_size,serving_quantity,nutriments`,
    { headers: { "User-Agent": "NutraVision/1.0" }, signal: AbortSignal.timeout(TIMEOUT_MS) },
  );
  if (res.status === 404) return null;
  if (!res.ok) throw new Error(`off ${res.status}`);
  const body = await res.json();
  return body.status === 1 ? (body.product as OffProduct) : null;
}
