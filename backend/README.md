# Accounts using Neon

The Flutter web app uses a same-origin API for Managed Better Auth and account ledgers. The Worker hosts both the Flutter build and the API. Native builds configured with `MONEY_ACCOUNT_ORIGIN` use the same API over HTTPS. Guest mode uses the device's local store. Signed-in transactions require a connection to save.

## Configure Neon

1. Create a Neon project and enable Managed Better Auth on the same branch. Enable email and password sign-up and sign-in. On production, require email verification using a **verification code**, configure a custom email provider, add the site's HTTPS origin to trusted domains, and turn off localhost access. Use a separate development branch for local sign-in. The deployed Worker requires an email-verified session for account data.
2. For a project linked with `neon init`, the backend reads `DATABASE_URL` and `NEON_AUTH_BASE_URL` from the repository's `.env.local` or `.env`. Set `NEON_AUTH_COOKIE_SECRET` to a random secret of at least 32 characters in `backend/.env`. For manual setup, copy `.env.example` to `backend/.env` and fill in all three values there. Values in `backend/.env` take precedence over the repository's env files. These values are server-only.
3. Run `npm ci` and `npm run migrate` from this folder on an isolated branch first. Use a direct `DATABASE_URL` with permission to create the `money` schema and to reference `neon_auth."user"`. The second migration links ledger rows to their Neon Auth owners. It fails without changing existing data if an existing ledger has no matching user. Investigate any such rows before deployment. Switch the Worker to a database role with schema usage and only `SELECT`, `INSERT`, and `UPDATE` on `money.ledgers`.
4. Set `NEON_PROJECT_ID` and `NEON_BRANCH_ID` to the IDs for the **same branch** as `DATABASE_URL` and `NEON_AUTH_BASE_URL`. Set `NEON_ACCOUNT_DELETE_KEY` to a project-scoped Neon API key that can read Auth configuration and delete a user on that branch. Keep the key server-side. **Me → Delete account** requires the current password. The Worker confirms the branch's Auth URL before requesting deletion. Neon deletes the identity, and the database's foreign key removes its ledger in the same operation. Leave the key out of previews connected to non-test data.

## Preview and deploy

Build the Flutter release from the repository root with `dart run tool/build_web.dart`. From this folder, run `npm run dev` and open `http://127.0.0.1:8774`. The preview serves the release and routes account requests to the configured Neon branch. Use a development branch for test accounts.

For Cloudflare, use `wrangler secret put` for `DATABASE_URL`, `NEON_AUTH_BASE_URL`, `NEON_AUTH_COOKIE_SECRET`, and `NEON_ACCOUNT_DELETE_KEY`. Configure the two IDs as Worker environment variables or secrets. Use the Flutter SDK from the project root when running the backend scripts so they can compile the shared ledger validator. Run `npm run deploy` from this folder after the web build. Use `wrangler deploy --dry-run` after building the validator to check bundling without publishing.

Connect the HTTPS domain in Cloudflare, enable **Always Use HTTPS**, and add the origin to Neon Auth's trusted domains. Leave Web Analytics and script injection off unless the policy and site headers are updated to match. The Worker configuration applies short sign-in and email-code rate limits by IP address and email. Verify HTTPS, security headers, and session cookie flags on the final domain. Link `/privacy.html` and `/delete-account.html` from your store listing where applicable. Add the operator's privacy contact and confirm the configured backup and log retention before public launch.

The old local preview and the public site have distinct browser storage. Export a backup from the old preview and use **Import backup to account** on the new site to transfer records across origins.

## Ledger behavior

Each account stores one versioned ledger snapshot. The API uses the live Neon Auth session to select the account, and Postgres compares the revision before saving. The snapshot keeps the existing backup format and makes scheduled posting and balance changes atomic. Saving device records or importing a JSON backup into an empty account preserves the source. The import API recognizes repeated submissions of the same backup and reports a conflict if the account already has a different ledger. The app keeps the guest ledger separate from the signed-in ledger.

Run `npm test` for the local API check. Set `RUN_NEON_INTEGRATION=1` to also run sign-in, two-account isolation, import retries, and concurrent writes against a migrated test branch with email verification disabled for synthetic test accounts. Before public launch, verify email codes and account deletion using disposable accounts on a staging branch. Confirm a deleted account cannot sign in, its cloud ledger is gone, and a separate account still has its own ledger. Guest and exported backups belong to the device and can be removed separately.
