# Urgent track removal

1. In `/admin`, open **Reports** or **Tracks**, verify the target track ID and report context, then choose **Remove**. This runs the audited removal procedure: deletes its storage objects and database row, removes it from playlists and favourites, and closes open reports.
2. Confirm the public track endpoint returns HTTP 410 and the track no longer appears in search, Home, or playlists.
3. For devices that have the song saved offline, confirm they purge the removed track when they reconnect. If a device remains online but has not synced, ask its owner to open Geet online before playing saved music.
4. Record the report reference and removal time in the moderation log. Do not copy claimant contact details into the log.

If the admin flow is unavailable, use the documented admin removal endpoint with an authenticated admin session. Never delete database rows or storage objects manually unless the normal procedure has failed and a database operator is coordinating the repair.
