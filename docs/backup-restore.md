# Backup and restore

The weekly workflow exports catalogue metadata (`tracks`, `track_files`, `track_lyrics`, `promos`) and minimal profile IDs/roles needed to preserve track foreign keys. It encrypts the export with GPG AES-256 before upload. It does not contain audio or cover objects, usernames, emails, credentials, messages, or listening history. Keep `BACKUP_PASSPHRASE` outside GitHub and Git; store it in the approved password manager.

## Restore drill

1. Download a recent encrypted workflow artifact to a temporary directory with restricted access.
2. Create a scratch Supabase project, apply all migrations, and set its URL and service-role key outside the repository.
3. Decrypt and extract the artifact. GPG prompts for the passphrase:

   ```sh
   mkdir restore-work
   gpg --decrypt geet-backup.tgz.gpg | tar xz -C restore-work
   ```

4. Set `RESTORE_SUPABASE_URL`, `RESTORE_SUPABASE_SERVICE_ROLE_KEY`, and `BACKUP_DIRECTORY` to the scratch project and extracted `geet-*` folder. Run:

   ```sh
   npm run backup:restore
   ```

5. Compare restored counts with the export and inspect a sample track, lyric row, promo, file record, and ID-only profile. Do not point this drill at production. Playback assets require a separate storage restore or migration.
6. Remove the temporary project and local decrypted files when the drill is complete.

The restore script upserts rows and is safe to re-run against the same scratch database. It does not delete rows absent from the export.
