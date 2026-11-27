# Intake backend (your own Supabase, no Rork)

Everything the app needs runs in one Supabase project:

| Piece | What it does |
| --- | --- |
| `supabase/schema.sql` | Tables `user_snapshots` and `entitlements`, private bucket `scan-photos`, and row-level security so each user only sees their own data |
| `functions/ai` | Calls the AI (OpenRouter) with your key, so the key never ships in the app |
| `functions/stripe-webhook` | Marks an account as paid / unpaid when Stripe says so |
| `functions/billing-portal` | Gives a user a Stripe page to cancel or update their subscription |
| `functions/delete-account` | Deletes the user's account (App Store rule 5.1.1(v)) |

## 1. Project

1. Create a project at supabase.com. Copy **Project URL** and **anon / publishable key**
   into `Intake/AppConfig.swift` (`supabaseURL`, `supabaseAnonKey`). Both are safe to ship in the app.
2. SQL Editor → paste `supabase/schema.sql` → Run.

## 2. Sign-in (Authentication → Sign In / Providers)

- **Anonymous sign-ins: ON** (lets a new user scan before creating an account).
- **Apple: ON.** Add the app's bundle ID `com.valjetahoxha.intake` under *Client IDs*.
  In Xcode the target needs the *Sign in with Apple* capability (already in `Intake.entitlements`).
- **Google (optional):** add your Google OAuth client ID/secret.
- URL Configuration → Redirect URLs: add `intake://auth-callback`.

## 3. Functions

Deploy (dashboard → Edge Functions, or the CLI):

```
supabase functions deploy ai --no-verify-jwt
supabase functions deploy delete-account --no-verify-jwt
supabase functions deploy billing-portal --no-verify-jwt
supabase functions deploy stripe-webhook --no-verify-jwt
```

Secrets (Edge Functions → Secrets):

- `AI_API_KEY`: your OpenRouter API key
- `STRIPE_SECRET_KEY`: Stripe → Developers → API keys → secret key (`sk_test_...` while testing)
- `STRIPE_WEBHOOK_SECRET`: from the Stripe webhook in step 4 (`whsec_...`)

## 4. Stripe

Webhook endpoint: `https://<project>.supabase.co/functions/v1/stripe-webhook`, events
`checkout.session.completed`, `customer.subscription.updated`, `customer.subscription.deleted`.
Turn on the Customer Portal (Stripe → Settings → Billing → Customer portal) so "Manage subscription" works.
