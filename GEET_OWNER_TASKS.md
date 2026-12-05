# Geet owner tasks

These need credentials, hosted services, two real accounts, or a physical-device check. Do not use production data for the drills.

1. Provide local scratch PostgreSQL credentials (`PGHOST`, `PGUSER`, `PGPASSWORD`, and optional `PGDATABASE_ADMIN`), then run `npm run test:sql` and the two-user RLS isolation checks against a disposable database.
2. Add the missing local/dev environment names: `NEXT_PUBLIC_SUPABASE_ANON_KEY` (web), `EMAIL_FROM_ALERTS`, `RESEND_WEBHOOK_SECRET`, and `UNSUBSCRIBE_SECRET` (API). Configure `UNSUBSCRIBE_SECRET` separately from `CRON_SECRET`; retain the old cron key until existing unsubscribe links have expired. Store values only in provider secret stores.
3. Run the encrypted backup workflow once, restore it into a scratch Supabase project, compare row counts, and remove the scratch project and decrypted files. Set the GitHub Environment secret `BACKUP_PASSPHRASE` in the approved password manager first.
4. Test storage migration in both directions using development buckets. Compare object keys and counts, then test playback and cover delivery from each provider.
5. Restore dev API DNS/reachability (the local Home request failed to resolve its configured API), then use two hosted dev accounts to verify playlist/offline purge after reconnect, friend/chat/jam resync, AI catalog-only answers and disabled fallback, admin takedown, and email unsubscribe.
6. Test guest preview against real storage to confirm it stops at about 40 seconds and cannot retrieve a full object. Exercise transcode success, failure, retry, and record a measured transcode time.
7. Run mobile Lighthouse on Home and a track page, test sign-in/play/search/playlist add with VoiceOver and TalkBack, and confirm key screens at 360 px and 200% zoom.
8. Verify SPF, DKIM, and DMARC for the sending domains by checking received message headers. Test admin storage/egress/email meters and thresholds with safe dev values.
9. Add the requested screenshots and measured transcode result to the launch documentation. Decide when to go public, the upload mode, and whether Vercel Hobby is appropriate for the intended use.
