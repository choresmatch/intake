// Supabase Edge Function: receives Stripe webhooks and unlocks / locks the account.
// Deploy:  supabase functions deploy stripe-webhook --no-verify-jwt
// Secrets: supabase secrets set STRIPE_SECRET_KEY=sk_live_... STRIPE_WEBHOOK_SECRET=whsec_...
// In Stripe -> Developers -> Webhooks, point to https://<project>.supabase.co/functions/v1/stripe-webhook
// and send: checkout.session.completed, customer.subscription.updated, customer.subscription.deleted
import Stripe from "npm:stripe@17";
import { createClient } from "npm:@supabase/supabase-js@2";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!);
const webhookSecret = Deno.env.get("STRIPE_WEBHOOK_SECRET")!;
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

async function setActive(fields: Record<string, unknown>, match: Record<string, string>) {
  const row = { ...fields, updated_at: new Date().toISOString() };
  if (match.user_id) {
    const { error } = await db.from("entitlements").upsert({ ...match, ...row });
    if (error) throw error;
  } else {
    const { error } = await db.from("entitlements").update(row).match(match);
    if (error) throw error;
  }
}

Deno.serve(async (req) => {
  const signature = req.headers.get("stripe-signature");
  if (!signature) return new Response("missing signature", { status: 400 });
  let event: Stripe.Event;
  try {
    event = await stripe.webhooks.constructEventAsync(await req.text(), signature, webhookSecret);
  } catch {
    return new Response("bad signature", { status: 400 });
  }

  try {
    switch (event.type) {
      case "checkout.session.completed": {
        const s = event.data.object as Stripe.Checkout.Session;
        const userId = s.client_reference_id; // set by the app on the checkout link
        if (!userId) break;
        if (s.payment_status !== "paid" && s.payment_status !== "no_payment_required") break;
        await setActive({
          active: true,
          stripe_customer_id: typeof s.customer === "string" ? s.customer : s.customer?.id ?? null,
          stripe_subscription_id: typeof s.subscription === "string" ? s.subscription : s.subscription?.id ?? null,
        }, { user_id: userId });
        break;
      }
      // Subscriptions only: lock again when it is cancelled or stops being paid.
      case "customer.subscription.updated":
      case "customer.subscription.deleted": {
        const sub = event.data.object as Stripe.Subscription;
        const active = event.type === "customer.subscription.updated" &&
          (sub.status === "active" || sub.status === "past_due");
        await setActive({ active }, { stripe_subscription_id: sub.id });
        break;
      }
    }
  } catch (e) {
    console.error(e);
    return new Response("db error", { status: 500 }); // Stripe retries
  }
  return new Response("ok");
});
