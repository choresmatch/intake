# Web payments setup (Stripe, outside Apple In-App Purchase)

1. **Stripe**: create the product and price (no trial). Create a **Payment Link** for it.
   - After payment: "Don't show confirmation page" → redirect to a simple "Payment done, go back to the app" page.
   - Turn on "Require customers to accept your terms of service" and put "no refunds" in those terms.
2. **Supabase** (the project the app already syncs to): run `supabase/entitlements.sql` in the SQL editor.
   Make the policy line match the one on `user_snapshots`.
3. Deploy the webhook:
   ```
   supabase functions deploy stripe-webhook --no-verify-jwt
   supabase secrets set STRIPE_SECRET_KEY=sk_live_... STRIPE_WEBHOOK_SECRET=whsec_...
   ```
   In Stripe → Developers → Webhooks, add `https://<project>.supabase.co/functions/v1/stripe-webhook`
   with events `checkout.session.completed`, `customer.subscription.updated`, `customer.subscription.deleted`.
4. In the app, `Intake/Paywall.swift` → `PaymentConfig`: paste the Payment Link into `checkoutURL`
   and the price into `priceText`. Edit `webCheckoutStorefronts` to choose which App Store countries see the link.

Test with Stripe test mode first (test keys + a test Payment Link).
