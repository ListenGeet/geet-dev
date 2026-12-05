# Production runbook

Use this after the production-readiness items in `PROD_REPORT.md` are accepted. Keep production credentials in the hosting provider and GitHub Environments; never put them in this repository or Preview builds.

## Deploy

1. Confirm CI is green, the dependency audit has no high or critical findings, and the owner has accepted the hosted checks in `GEET_OWNER_TASKS.md`.
2. Confirm a recent encrypted backup artifact exists and the required environment names are configured per `docs/12-architecture-hosting-dns.md` and `.env.example`.
3. Review new SQL migrations in order. Apply them to the intended Supabase project before deploying API code that depends on them. Do not apply development migrations to production.
4. Merge the reviewed release into the configured production branch. Vercel builds the web and API projects from their `web/` and `api/` roots. Verify both deployments are healthy before announcing the release.
5. Smoke-test the health endpoint, sign-in, guest preview, signed-in playback, reports, and unsubscribe flow. Check Vercel and provider logs for errors without copying tokens or personal data.

## Roll back

1. If a deployment is unhealthy, use Vercel's deployment history to restore the last known-good web and API deployments.
2. Revert the release commit in Git and deploy the revert so the repository matches the restored code.
3. Do not reverse database migrations automatically. Review each migration for backward compatibility first. If data is damaged, restore into a scratch project and compare counts before an operator plans any production recovery.
4. Record the affected release, time, symptoms, and follow-up owner in the incident log.

## Restore a backup

Follow `docs/backup-restore.md`: download the encrypted artifact, decrypt only into a restricted temporary directory, apply migrations to a scratch Supabase project, set `RESTORE_SUPABASE_URL`, `RESTORE_SUPABASE_SERVICE_ROLE_KEY`, and `BACKUP_DIRECTORY`, then run `npm run backup:restore`. Compare exported and restored row counts and sample records. This backup contains metadata only; audio and cover objects need a separate storage restore or migration. Never point a drill at production.

## Rotate keys

Follow `docs/secret-rotation.md`. Update one credential at a time in the dev environment, verify the affected flow, update production and the corresponding GitHub Environment, restart or redeploy consumers, then revoke the old credential. If a key may have entered Git history, revoke it first and scan every reachable commit before publishing changes.

## Remove a track urgently

Follow `docs/urgent-track-removal.md`. Use the authenticated admin removal flow, confirm the API returns `410`, verify the track is absent from public search and playlists, and check offline clients purge it after reconnect. Record only the report reference and removal time; keep claimant contact details out of the moderation log.
