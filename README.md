# GreenFork

GreenFork helps diners find restaurants, cafés and bakeries that share their values. Each listing is scored on five pillars, 0–3 points each, for 15 points in all:

- Green Footprint
- Responsible Sourcing
- Neighborhood Impact
- Fair Workplace
- Certified & Verified

A restaurant needs 5+ points to be listed, and 10+ earns **High Sustainability Performer**. **Feeds the Community** is a bonus badge.

- **Live site:** https://greenfork.app (also https://greenfork-app.netlify.app; greenfork.info and greenfork.online forward here)
- **Database:** Supabase project `GreenFork` (`obinqhxjuxdxtygtqwdm`, us-east-1), in the **M25 Company, LLC** organization
- **Domains and email:** GoDaddy (DNS stays at GoDaddy; Microsoft 365 mailbox hello@greenfork.app)
- **Hosting:** Netlify site `greenfork-app`

## How it's built

A plain static site with no build step, the same pattern as the CMP Artist Portal:

| Path | What it is |
|---|---|
| `site/index.html` | The public website (home page) |
| `site/restaurants/` | For Restaurants page, with the Premium inquiry form |
| `site/terms/`, `site/privacy/`, `site/cookies/` | Legal pages. Have a lawyer review them before launch |
| `site/app/index.html` | The whole app: screens, styles and logic, in vanilla JS |
| `site/assets/site.css` | Styles for the website and legal pages |
| `site/config.js` | Supabase URL, publishable key, and which social sign-ins to show |
| `site/img/` | Logo mark, pillar badges, photos and app screenshots (`img/shots/`) |
| `supabase/migrations/` | Database schema and security rules, in the order they were applied |
| `supabase/seed.sql` | The 37 launch listings, scored from public research and marked Unverified |
| `scripts/` | One-time build helpers (seed builder, app patches) |
| `netlify.toml` | Publishes `site`, sends `/r/<listing>` and `/p/<plan>` links to the app, sets security headers |

**Shareable links:** `/r/<listing-id>` opens a listing, and `/p/<code>` opens a plan invite. Friends can answer a plan invite without an account: the app keeps a random guest ID in their browser.

The browser talks to Supabase directly with `@supabase/supabase-js` (loaded from jsDelivr). The publishable key is meant to be public. **Row-level security** decides who can read or change what:

| Table | Anyone | Signed-in diner | Admin |
|---|---|---|---|
| `restaurants` | reads live listings | same | adds, edits, hides |
| `applications` (self-certification) | — | submits and reads their own; can resubmit while it's pending or needs info | reads all, approves, declines, asks for info |
| `recs` (diner recommendations) | reads | adds their own | changes status |
| `votes` (+1s) | — | adds or removes their own | — |
| `plans`, `plan_members`, `plan_stops` | through a plan link only | creates plans; answers and suggests stops | reads all |
| `checkins` | answers "Did you go?" through a plan link | same | reads all |
| `listing_events` (anonymous counts) | adds view, save, share and website counts | same | reads all |
| `premium_leads` | sends an inquiry | same | reads all |
| `profiles` (values, saved list) | — | reads and edits their own | — |

Database triggers keep the review fields locked:

- An applicant can't approve their own application.
- A diner can't change vote counts.
- A diner can't set the status of their own recommendation.

Admins are the accounts listed in the `admin_emails` table, and only once that email address is confirmed. `hello@coppermirrorpress.com` and `hello@greenfork.app` are listed.

Heritage & ownership badges, such as Black-owned or Woman-owned, are **only** added by the restaurant on its application. GreenFork never assigns them.

## Run it locally

```sh
cd site && python3 -m http.server 8765
# open http://localhost:8765
```

It uses the live Supabase project, so anything you submit is real data.

## Change the database

Add a new numbered file to `supabase/migrations/` and apply it with the Supabase CLI (`supabase db push`) or in the Supabase SQL editor. Don't edit migrations that have already been applied.

## Deploy

Connect this repo in Netlify (**Site configuration → Build & deploy → Link repository**). Every push to `main` will then publish automatically. The publish folder comes from `netlify.toml`.

## Before public launch

1. **Supabase → Authentication → URL Configuration.**
   - Set **Site URL** to the live address.
   - Add the same address under **Redirect URLs**.
   - This makes confirmation and password-reset emails link back to the app.
2. **Custom email sender (SMTP).**
   - Supabase's built-in mailer only sends a few emails an hour, and only to your own team's addresses.
   - Add an SMTP provider (e.g. Resend or Postmark) under **Authentication → Emails → SMTP Settings** so diners can sign up.
3. **Sign up with hello@coppermirrorpress.com** and confirm the email. That account becomes the admin and sees the **Review queue** under Add.
4. *(Optional)* **Google / Apple sign-in.**
   - Turn each one on under **Authentication → Providers**.
   - Then add its name to `social` in `site/config.js`, e.g. `social: ['google']`.
5. *(Optional)* **Custom domain.** Add it in Netlify under **Domain management**, then update the Supabase Site URL to match.

## Restaurant insights

A restaurant that claimed its listing sees 30-day counts under **Add → See insights**: views, saves, times added to a plan, check-ins, website clicks, shares, and anonymous check-in comments. Admins see the same thing from any listing.

## Not built yet

- **Photos on check-ins.**
- **Reservations.** The listing button links to the restaurant's website, or to directions when there's no website.
- **The embeddable website badge** (`badge.js`).
- **Premium listing payments.** The Premium checkbox in review only marks a listing.
- **Admin email alerts** for new applications.
