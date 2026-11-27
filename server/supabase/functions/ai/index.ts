// Supabase Edge Function "ai": the app's only way to reach the AI model.
// The AI key lives here as a secret, never in the app.
// Secrets: AI_API_KEY = your OpenRouter key (required). Optional AI_BASE_URL (any OpenAI-compatible API).
// Deploy with "Verify JWT" OFF: this code checks the caller's session itself (works with new ECC signing keys).
import { createClient } from "npm:@supabase/supabase-js@2";
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const BASE = Deno.env.get("AI_BASE_URL") ?? "https://openrouter.ai/api/v1";
const KEY = Deno.env.get("AI_API_KEY") ?? "";
const MODELS = ["google/gemini-3.8-flash", "anthropic/claude-sonnet-5.5", "openai/gpt-5-mini"];
const MAX_BODY = 8 * 1024 * 1024; // ~6 MB image after base64

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
  if (!KEY) return new Response("AI not configured", { status: 500 });
  const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data: who, error: authError } = await admin.auth.getUser(jwt);
  if (authError || !who.user) return new Response("unauthorized", { status: 401 });
  const raw = await req.text();
  if (raw.length > MAX_BODY) return new Response("too large", { status: 413 });

  let body: Record<string, unknown>;
  try { body = JSON.parse(raw); } catch { return new Response("bad json", { status: 400 }); }

  // Only pass through what the app needs; cap cost.
  const base = {
    messages: body.messages,
    max_tokens: Math.min(Number(body.max_tokens) || 4000, 8000),
    temperature: typeof body.temperature === "number" ? body.temperature : 0.4,
    response_format: { type: "json_object" },
  };
  const first = MODELS.includes(String(body.model)) ? String(body.model) : MODELS[0];
  const order = [first, ...MODELS.filter((m) => m !== first)];

  let last = new Response("upstream error", { status: 502 });
  for (const model of order) {
    const r = await fetch(`${BASE}/chat/completions`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${KEY}` },
      body: JSON.stringify({ ...base, model }),
    });
    if (r.ok) return new Response(await r.text(), { headers: { "Content-Type": "application/json" } });
    last = new Response(await r.text(), { status: r.status });
    if (r.status === 400 || r.status === 413) break; // the request itself is bad: don't retry other models
  }
  return last;
});
