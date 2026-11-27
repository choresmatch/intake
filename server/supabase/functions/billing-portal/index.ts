// Supabase Edge Function "billing-portal": returns a Stripe Customer Portal link
// where the signed-in user can cancel or update their subscription.
// Secrets: STRIPE_SECRET_KEY.
import Stripe from "npm:stripe@17";
import { createClient } from "npm:@supabase/supabase-js@2";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!);
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

Deno.serve(async (req) => {
  const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data, error } = await admin.auth.getUser(jwt);
  if (error || !data.user) return new Response("unauthorized", { status: 401 });

  const { data: row } = await admin.from("entitlements")
    .select("stripe_customer_id").eq("user_id", data.user.id).maybeSingle();
  if (!row?.stripe_customer_id) return new Response("no subscription", { status: 404 });

  const session = await stripe.billingPortal.sessions.create({ customer: row.stripe_customer_id });
  return Response.json({ url: session.url });
});
