import Anthropic from "npm:@anthropic-ai/sdk@0.137.0";
import { OUTPUT_SCHEMA, parseClaudeFood, TEXT_PROMPT, TEXT_QUESTION } from "../_shared/claude.ts";
import { handleAnalyzeText } from "../_shared/analyze.ts";
import { claimScanVia } from "../_shared/quota.ts";
import { claudeTextCaller, noApiKey, withTextTimeLimit, type PhotoQuestion } from "../_shared/vision.ts";
import type { ClaudeFood } from "../_shared/claude.ts";

const MEAL: PhotoQuestion<ClaudeFood> = {
  system: TEXT_PROMPT, question: TEXT_QUESTION, schema: OUTPUT_SCHEMA, maxTokens: 16000, parse: parseClaudeFood,
};

// As in analyze-food: only ever Anthropic, and a missing key never stops the function from starting.
const anthropicKey = Deno.env.get("ANTHROPIC_API_KEY");
const callClaude = anthropicKey ? withTextTimeLimit(claudeTextCaller(new Anthropic({ apiKey: anthropicKey }), MEAL)) : noApiKey;

const claimScan = claimScanVia(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, fetch);
Deno.serve((req) => handleAnalyzeText(req, { fdcKey: Deno.env.get("FDC_API_KEY") || "DEMO_KEY", fetchFn: fetch, callClaude, claimScan }));
