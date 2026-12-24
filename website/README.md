# ShotMats website

Run `python3 build.py` here to render static HTML into `build/site`. Python 3.9+ is sufficient. Run `python3 test_site.py` to check the pages and localization. Wrangler runs the build automatically during `npx wrangler deploy`.

Edit text in `locales/en.json`. The common section holds shared labels. Other sections match filenames under `templates/`. Images, styles and headers live in `public/`. The build recreates its output, so keep edits in the source files.

## Adding a language

Copy `locales/en.json` to a language tag such as `locales/fr.json`. Translate values and keep keys, inline tags, link targets and app command names intact. Keep drafts outside this folder until ready to publish. Every catalog here ships. Missing keys, empty strings and altered inline tags fail the build.

English stays at the root. Additional languages get paths such as `/fr/` and `/fr/terms`, localized internal links, language metadata and alternate links. Review translated legal text, images containing text and narrow layouts before publishing. Add a language chooser when a second language is ready. Worker failures before page selection use the English error message.

## TestFlight review queue

Run `npx wrangler dev --local` from this directory and open http://localhost:8791.
Run `python3 test_invites.py` against that local Worker. Local requests stay in
the ignored Wrangler state directory. A static HTML server cannot accept requests.

The Worker uses the INVITES D1 binding and INVITE_LIMIT rate limiter. The first
deployment needs D1 provisioning for shotmats-invites. Keep the database ID
Wrangler assigns in the deployed config. The requests table is created with
the first valid submission. No invitation or notification email is sent automatically.

For manual review, use the private D1 console and run
`SELECT email, device, requested_at FROM requests WHERE reviewed_at IS NULL ORDER BY requested_at`.
After handling a request in TestFlight, set reviewed_at to CURRENT_TIMESTAMP
for that email and device. Repeated submissions leave earlier reviews intact.
Remove withdrawn requests by email from the same console. Never publish the queue.
