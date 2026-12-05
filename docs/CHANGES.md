# Spec and implementation changes

Reviewed Phase 7, the product/API/security/hosting/email docs, README, four GitHub workflows, and the reachable Git history. This records confirmed differences found during the production checklist; open verification gaps are in `PROD_REPORT.md`.

| Change | Spec said | Shipped | Files |
|---|---|---|---|
| Unsubscribe signing key | Doc 20 requires `UNSUBSCRIBE_SECRET`. | The API used `CRON_SECRET` for both cron authorization and unsubscribe links. New links use `UNSUBSCRIBE_SECRET`; old links signed by `CRON_SECRET` remain valid during migration. | `api/src/lib/marketing.ts`, `packages/shared/src/env.ts`, `.env.example` |
| Required environment contract | Docs 12 and 20 list the browser Supabase anon key, cron secret, Resend webhook secret, and unsubscribe secret. | The root example and runtime validation omitted some of those names. They are now included and checked. | `.env.example`, `packages/shared/src/env.ts`, `packages/shared/src/shared.test.ts` |
| Dependency audit gate | Phase 7 requires no unresolved high or critical dependency issues. | CI treated the production dependency audit as report-only. A critical Windows `cross-spawn` advisory was found and fixed in the lockfile; CI now fails on high or critical findings. | `package-lock.json`, `.github/workflows/ci.yml`, `docs/16-ci-and-open-source.md` |
| Launch status | Phase 7 acceptance requires hosted, storage, backup-restore, accessibility, and email-deliverability checks. | The build phase is complete, but those external acceptance checks are not evidenced locally and remain open. | `README.md`, `docs/PROD_REPORT.md`, `GEET_OWNER_TASKS.md` |

The Phase 7 brief also asks for screenshots and a measured transcode time. No valid deployed catalogue or worker benchmark was available during this review; those are owner tasks rather than fabricated results.
