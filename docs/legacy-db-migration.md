# Import the legacy Supabase database

Use a full database backup and a staging Supabase project first. The import is split because the current project migrations must create the new schema between archiving and data import.

1. In the old database SQL editor, run [`legacy-db-prepare.sql`](legacy-db-prepare.sql). This moves the old tables intact to `geet_legacy`.
2. Apply [`combined-migration-0001-0017.sql`](combined-migration-0001-0017.sql) to that database. It is the ordered combination of the 17 source migration files.
3. Run [`legacy-db-import.sql`](legacy-db-import.sql). It aborts if target tables already have rows or if known field limits would be violated.

The old tables remain in `geet_legacy`. The import creates UUID profiles and `clerk` identities from old profile IDs. It keeps old values in the archive when the current app has no equivalent field: examples include jam names, playlist sharing metadata, egress request counts, upload retry schedules, and the old boolean lyric-sync flag. Declined friendships stay only in the archive because the current schema has no `declined` state. Review those differences before switching production traffic.

Do not run this directly against production before completing a staging import and verifying row counts and storage paths. The SQL cannot move audio objects in Supabase Storage; it preserves their existing paths, so the storage bucket and objects must remain available.
