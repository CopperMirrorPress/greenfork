# GreenFork

GreenFork helps diners find restaurants, cafés and bakeries that share their values. Each listing is scored on five pillars, 0–3 points each, for 15 points in all:

- Green Footprint
- Responsible Sourcing
- Neighborhood Impact
- Fair Workplace
- Certified & Verified

A restaurant needs 5+ points to be listed, and 10+ earns **High Sustainability Performer**. **Feeds the Community** is a bonus badge.

- **Live site:** https://greenfork-app.netlify.app
- **Database:** Supabase project `GreenFork` (`obinqhxjuxdxtygtqwdm`, us-east-1)
- **Hosting:** Netlify site `greenfork-app`

## How it's built

A plain static site with no build step, the same pattern as the CMP Artist Portal:

| Path | What it is |
|---|---|
| `site/index.html` | The whole app: screens, styles, and logic, in vanilla JS |
| `site/config.js` | Supabase URL, publishable key, and which social sign-ins to show |
| `site/img/` | Logo mark, pillar badges, and article photos |
| `supabase/migrations/` | Database schema and security rules, in the order they were applied |
| `supabase/seed.sql` | The 37 launch listings, scored from public research and marked Unverified |
| `scripts/make_seed.py` | Rebuilds `seed.sql` from exported listing JSON |
| `netlify.toml` | Publishes the `site` folder and sets security headers |

The browser talks to Supabase directly with `@supabase/supabase-js` (loaded from jsDelivr). The publishable key is meant to be public. **Row-level security** decides who can read or change what:

| Table | Anyone | Signed-in diner | Admin |
|---|---|---|---|
| `restaurants` | reads live listings | same | adds, edits, hides |
| `applications` (self-certification) | — | submits and reads their own; can resubmit while it's pending or needs info | reads all, approves, declines, asks for info |
| `recs` (diner recommendations) | reads | adds their own | changes status |
| `votes` (+1s) | — | adds or removes their own | — |
| `profiles` (values, saved list) | — | reads and edits their own | — |

Database triggers keep the review fields locked:

- An applicant can't approve their own application.
- A diner can't change vote counts.
- A diner can't set the status of their own recommendation.

Admins are the accounts listed in the `admin_emails` table, and only once that email address is confirmed. `hello@coppermirrorpress.com` is already listed.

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

## Not built yet

- **Reservations.** The listing button links to the restaurant's website, or to directions when there's no website.
- **The embeddable website badge** (`badge.js`).
- **Premium listing payments.** The Premium checkbox in review only marks a listing.
- **Admin email alerts** for new applications.
