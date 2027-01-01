import Anthropic from "npm:@anthropic-ai/sdk@0.137.0";
import { handleAnalyzeMenu, MENU_QUESTION, MENU_TIME_LIMIT_MS } from "../_shared/menu.ts";
import { claimScanVia } from "../_shared/quota.ts";
import { claudeCaller, noApiKey, withTimeLimit } from "../_shared/vision.ts";

// As in analyze-food: photos only ever go to Anthropic, and a missing key never stops the function from starting.
const anthropicKey = Deno.env.get("ANTHROPIC_API_KEY");
const vision = anthropicKey
  ? withTimeLimit(claudeCaller(new Anthropic({ apiKey: anthropicKey }), MENU_QUESTION), MENU_TIME_LIMIT_MS) : noApiKey;

const claimScan = claimScanVia(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, fetch);
Deno.serve((req) => handleAnalyzeMenu(req, { callClaude: vision, claimScan }));
