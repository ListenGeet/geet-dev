# Production readiness report

All seven build phases are complete. This report tracks production acceptance; it does not claim the hosted launch checks are complete.

Reviewed: `README.md`, `phases/README.md`, Phase 0–7 briefs, production-relevant docs 12, 13, 15, 16, 18, and 20, the backup/restore, secret-rotation, storage-migration, takedown, and free-tier runbooks, `package.json`, and all four workflows under `.github/workflows/`.

| ID | Status | Evidence | Fix / next step |
|---|---|---|---|
| B1 | PASS | Reviewed the phase map/briefs, production docs, README, and `ci`, `backup`, `keepalive`, and `transcode` workflows; files listed above. | Differences and open gaps are recorded in `CHANGES.md`. |
| B2 | PASS | Clean `npm ci --ignore-scripts --no-audit --no-fund` installed 253 packages. Typecheck, lint, format check, tests (202 passed), and web/API production builds passed. | Keep CI's regular `npm ci`; the local install suppressed lifecycle scripts, and both production builds then succeeded. |
| S1 | PASS | Scanned all 70 reachable commits (non-shallow history) for Clerk, Resend, webhook, AWS, private-key, and JWT signatures; zero matches. | This is a high-confidence pattern scan; no standalone `gitleaks` binary was installed. |
| S2 | PASS | Scanned 80 built browser JS files. No service-role, B2, AI, Resend, worker, or high-confidence secret-value pattern found. `CLERK_SECRET_KEY` appears once as an identifier only. | Re-run after future client bundle or env changes. |
| S3 | BLOCKED | Static review found RLS enabled for all public tables by migration 0007, with explicit RLS for later notifications; server-only tables have no client policies. | `npm run test:sql` now fails fast at database creation with `fe_sendauth: no password supplied`; two-user isolation tests were not run. See `GEET_OWNER_TASKS.md`. |
| S4 | PASS | Admin and promo-image handlers use `withUser(..., { admin: true })`; middleware authenticates first and returns 403 for non-admins. Reports are public intake, rate-limited by IP; destructive takedown is in the admin handler. | Complete hosted admin/non-admin smoke checks before release. |
| S5 | PASS | Shared CORS implementation returns headers only for exact configured origins; tests cover allowed, missing, and unlisted origins. | Keep production `CORS_ORIGINS` limited to intended web origins. |
| S6 | BLOCKED | Code applies a 120/minute user default, 20/minute chat, 20/day friend requests, 5/hour reports, and a configurable AI global limit. | Database-backed limit enforcement and email-trigger limits were not exercised because local PostgreSQL credentials are unavailable. |
| S7 | PASS | CI PR builds use dummy values and read-only contents permission; no production secrets are referenced by the PR workflow. Backup artifacts are encrypted before upload; scheduled workflows are gated. | Review GitHub Environment names and `RUN_SCHEDULED` before enabling schedules. |
| S8 | PASS | `npm audit` reports 0 vulnerabilities after updating `cross-spawn`; CI now fails at high severity. | `npm run licenses:check` passes for 313 packages. |
| F1 | PASS | Play-route tests verify guests receive only a preview and never a full-file URL, including when the preview is missing. | Confirm real object permissions and the ~40-second preview on dev storage. |
| F2 | BLOCKED | Service-worker unit tests cover offline shell/cache behavior and updates. | Playlist playback and removal purge after reconnect require a hosted two-device test. |
| F3 | BLOCKED | User and social routes apply authorization and limits. | Friend/chat/jam reconnect resync requires two hosted accounts. |
| F4 | BLOCKED | Assistant code has configured fallback/disabled handling. | Catalog-only response and provider failure behavior were not exercised with a working AI service. |
| F5 | BLOCKED | Admin removal is present and the takedown runbook documents expected API and playlist checks. | File deletion, playlist hiding, and `410` response require a dev database and storage bucket. |
| F6 | BLOCKED | B2 signing adapter tests and shared object-key tests pass. | Supabase Storage path and both migration directions still need dev-bucket verification. |
| F7 | BLOCKED | Worker syntax is checked by CI. | Transcode success, failure/retry, and measured time need a dev worker run. |
| F8 | BLOCKED | At 360 px the Home document had no horizontal overflow (scroll width 345 px); the catalogue API could not resolve, so usable content was not available. | Verify key screens on dev at 360 px and 200% zoom; complete VoiceOver and TalkBack checks. |
| D1 | BLOCKED | Confirmed differences are listed in `CHANGES.md`. | A complete line-by-line comparison of every product screen and route spec remains to be done. |
| D2 | PASS | README, environment contract, hosting/CI docs, and runbooks were aligned with shipped behavior. | Update the relevant spec whenever behavior changes. |
| D3 | BLOCKED | README setup uses the lockfile and documents app-specific env handling; `.env.example` now includes required key names. | Local env files lack `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `RESEND_WEBHOOK_SECRET`, `UNSUBSCRIBE_SECRET`, and `EMAIL_FROM_ALERTS`; placeholders cannot prove a credentialed clean-clone run. |
| D4 | PASS | `docs/RUNBOOK.md` covers deploy, rollback, restore, key rotation, and urgent takedown. | Use the owner tasks to complete the live drills. |

## Open questions for the owner

- Can you provide disposable local PostgreSQL credentials and dev storage/provider access for the blocked integration checks?
- When should the project go public, which upload mode should be used, and will Vercel remain on Hobby?
- Who will run the real-device accessibility and hosted smoke checks before a production release?
