# Intake: App Store submission kit

Everything to paste into App Store Connect → your app. Fields are in the order they appear.

---

## 1. App Information

| Field | Value |
|---|---|
| Name | **Intake: Skin & Body Plan** (24/30) |
| Subtitle | **Eat for your skin and body** (26/30) |
| Primary category | Health & Fitness |
| Secondary category | Food & Drink |
| Privacy Policy URL | https://valjetahoxha.github.io/intake-site/privacy.html |
| Content rights | Does not contain third-party content |

## 2. Pricing and Availability

- Price: **Free** (the subscription is sold on the web through Stripe, not through Apple).
- Availability: **United States only** for now. The payment link is only allowed (and only shown) on the US App Store. If other countries are on, a reviewer outside the US can't reach paid features and the app gets rejected.

## 3. Version 1.0 page

**Promotional text** (170 max)
> Scan your face and body, then get a 7-day meal plan, daily essentials and a gym program built around what your skin and body need.

**Description**
> Intake turns a quick face and body scan into a plan you can actually follow.
>
> SCAN YOUR FACE AND BODY
> • A face scan reads your skin: redness, dryness, oiliness, dark circles and more, with a skin score you can track month to month.
> • See the colours that suit you: your colour season, undertone, best shades and the ones to avoid. Share your palette in one tap.
> • A body scan estimates your build and body-fat range and sets calorie and protein targets for your goal.
>
> YOUR 7-DAY PLAN
> • Four meals a day with exact amounts, built around foods that target what your scan found.
> • A daily booster: one small, specific food move for big results.
> • Daily essentials morning, day and night, with the why behind each one.
> • Swap any meal you don't like. A weekly check-in adapts next week to you.
>
> TRAIN FOR THE LOOK YOU WANT
> • Bulky and strong, or slim and defined: a full gym or home program for 2–6 days a week, with sets, reps, rest and form tips.
> • Workout reminders on your training days.
>
> MORE EVERY DAY
> • Track water with reminders that stop once you hit your goal.
> • A progress line shows how much of today is done.
> • Period tracker and calendar: your plan switches to period mode with the foods that help.
> • Monthly re-scans and a before-and-after slider show your real progress.
>
> SUBSCRIPTION
> Scans and results are free. The 7-day plan, daily essentials, training program and check-ins need a subscription of $19.99/month, paid on our website. It renews monthly until you cancel; cancel anytime in Profile → Manage subscription. No free trial. No refunds except where required by law.
>
> Intake gives general nutrition and fitness guidance. It is not medical advice. Talk to a doctor before big changes to your diet or exercise.
>
> Terms: https://valjetahoxha.github.io/intake-site/terms.html
> Privacy: https://valjetahoxha.github.io/intake-site/privacy.html

**Keywords** (99/100)
```
meal plan,skin care,glow,diet,nutrition,face scan,body scan,workout,gym,period tracker,water,colors
```

| Field | Value |
|---|---|
| Support URL | https://valjetahoxha.github.io/intake-site/ |
| Marketing URL | https://valjetahoxha.github.io/intake-site/ |
| Version | 1.0.0 |
| Copyright | 2026 Intake |

**Screenshots** (required): iPhone **6.9"** display, 1320 × 2868 (or 1290 × 2796), 3 to 10 images.
Take them on an iPhone Pro Max or the iPhone 17 Pro Max simulator: (1) Today with the progress line, (2) face scan result with skin score, (3) colour palette, (4) 7-day plan with booster, (5) training program, (6) period calendar.
No iPad screenshots needed: the app is iPhone-only.

## 4. App Review Information

- **Sign-in required:** No. The app works without an account (anonymous). Leave the demo account fields empty, or untick "Sign-in required".
- **Contact:** your name, phone, email.
- **Notes** (paste this):

> Thanks for reviewing Intake.
>
> ACCESS: No account is needed. Sign in with Apple or Google is optional (Profile).
>
> FLOW: Complete the short onboarding → tap Face scan or Body scan → allow AI analysis → take a photo. Results are free. Each scan type can be used once per 30 days by design; opening the scan again shows "See my last results".
>
> PAID FEATURES: On a scan result, tap "Build my 7-day plan". The app shows what's included and the price, and opens our web checkout (Stripe) in Safari. This external purchase link is shown only on the United States storefront, under Guideline 3.1.1(a). To unlock at no cost, use promo code APPREVIEW2026 on the checkout page (tap "Add promotion code"); no card is needed. Return to the app and tap "I've paid — unlock my plan" if it hasn't unlocked yet.
>
> AI: Scans are analysed by third-party AI (Google Gemini via OpenRouter, with Anthropic/OpenAI as fallback) only after the user explicitly allows it on a consent screen naming each provider. It can be turned off in Profile.
>
> ACCOUNT DELETION: Profile → Delete account. SUBSCRIPTION MANAGEMENT: Profile → Manage subscription (Stripe customer portal).
>
> HEALTH: Intake provides general nutrition and fitness guidance, shows a not-medical-advice note, and the period calendar states that predictions must not be used as birth control.

## 5. App Privacy (the "nutrition label")

Tracking: **No**, the app does not track users. For every type below, answer: used for **App Functionality** only, **Linked to the user**, **Not used for tracking**.

| Category | Type |
|---|---|
| Contact Info | Name, Email Address |
| Health & Fitness | Health, Fitness |
| User Content | Photos or Videos, Other User Content |
| Identifiers | User ID |
| Purchases | Purchase History |

Everything else: **Not collected** (no location, contacts, browsing, ads data, diagnostics or analytics SDKs).

## 6. Age Rating

Answer honestly. Everything is **None/No**, except:
- Medical or treatment information: **Infrequent/Mild** (general nutrition and wellness guidance)
- Health or wellness topics: **Yes**

Apple calculates the rating from these answers.

## 7. Before you press "Submit for Review"

1. Stripe is in **live mode**: live Payment Link in `Intake/Paywall.swift`, live webhook and keys in Supabase, and the **APPREVIEW2026** promo code recreated in live mode. The test-mode link only takes test cards, which reviewers can't use.
2. The site is online and the three URLs above open.
3. The newest build (6 or later) is uploaded and selected on the version page.
4. Export compliance is answered in the app itself (it only uses standard HTTPS), so App Store Connect won't ask.
