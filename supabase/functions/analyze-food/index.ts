import Anthropic from "npm:@anthropic-ai/sdk@0.137.0";
import { OUTPUT_SCHEMA, SYSTEM_PROMPT, parseClaudeFood } from "../_shared/claude.ts";
import { handleAnalyzeFood } from "../_shared/analyze.ts";
import { claimScanVia } from "../_shared/quota.ts";
import { claudeCaller, noApiKey, withTimeLimit, type PhotoQuestion } from "../_shared/vision.ts";
import type { ClaudeFood } from "../_shared/claude.ts";

const FOOD: PhotoQuestion<ClaudeFood> = {
  system: SYSTEM_PROMPT, question: "Identify the food in this photo.",
  schema: OUTPUT_SCHEMA, maxTokens: 16000, parse: parseClaudeFood,
};

// Photos only ever go to Anthropic: the app's consent screen and privacy policy name no other AI provider.
// The client is only built when the key exists, so a missing key never stops the function from starting.
const anthropicKey = Deno.env.get("ANTHROPIC_API_KEY");
const vision = anthropicKey ? withTimeLimit(claudeCaller(new Anthropic({ apiKey: anthropicKey }), FOOD)) : noApiKey;

const claimScan = claimScanVia(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, fetch);
Deno.serve((req) => handleAnalyzeFood(req, { fdcKey: Deno.env.get("FDC_API_KEY") || "DEMO_KEY", fetchFn: fetch, callClaude: vision, claimScan }));
