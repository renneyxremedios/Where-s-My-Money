# Web accounts using Neon

The Flutter web app uses a same-origin API for Managed Better Auth and account ledgers. The Worker hosts both the Flutter build and the API. Guest mode and native builds use their current local stores. Signed-in web transactions require a connection to save.

## Configure Neon

1. Create a Neon project and enable Managed Better Auth on the same branch. Enable email and password sign-up and sign-in. For a public site, enable email verification using a **verification code** and configure the email provider. Add the site's HTTPS origin to Neon Auth's trusted domains.
2. Copy `.env.example` to `.env` in this folder. Set `DATABASE_URL` to a Neon Postgres connection string, `NEON_AUTH_BASE_URL` to the branch's Auth endpoint, and `NEON_AUTH_COOKIE_SECRET` to a random secret of at least 32 characters. These values are server-only.
3. Run `npm ci` and `npm run migrate` from this folder. `DATABASE_URL` for migration needs permission to create the `money` schema. In deployment, use a database role with schema usage and `SELECT`, `INSERT`, and `UPDATE` on `money.ledgers`.

## Preview and deploy

Build the Flutter release from the repository root with `dart run tool/build_web.dart`. From this folder, run `npm run dev` and open `http://127.0.0.1:8774`. The preview serves the release and routes account requests to the configured Neon branch. Use a development branch for test accounts.

For Cloudflare, set the same three variables as Worker secrets with `wrangler secret put`, then run `npm run deploy` from this folder. Connect the site's HTTPS domain in Cloudflare and add it to Neon Auth's trusted domains. The old local preview and the public site have distinct browser storage. Export a backup from the old preview and use **Import backup to account** on the new site to transfer records across origins.

## Ledger behavior

Each account stores one versioned ledger snapshot. The API uses the live Neon Auth session to select the account, and Postgres compares the revision before saving. The snapshot keeps the existing backup format and makes scheduled posting and balance changes atomic. Saving device records or importing a JSON backup into an empty account preserves the source. The import API recognizes repeated submissions of the same backup and reports a conflict if the account already has a different ledger. The app keeps the guest ledger separate from the signed-in ledger.

Run `npm test` for the local API check. Set `RUN_NEON_INTEGRATION=1` to also run sign-in, two-account isolation, import retries, and concurrent writes against a migrated test branch with email verification disabled for synthetic test accounts.
