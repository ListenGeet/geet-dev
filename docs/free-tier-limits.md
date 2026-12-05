# Free-tier limits and alerts

The Admin Overview meters are estimates. Check the provider dashboards before a limit is reached.

- At **80%** of storage, egress, or email daily capacity, pause nonessential uploads or marketing and review growth.
- At **90% egress**, verify the play kill switch is limiting guest playback to previews. If the estimate is wrong, stop full playback via the configured cap while investigating.
- Keep at least **20 daily Resend sends** reserved for sign-in and account mail. Marketing must pause before using that reserve.
- For Supabase database or Realtime pressure, inspect the provider usage page and defer bulk admin or marketing work; do not raise caps blindly.
- For B2 storage or transfer growth, verify the current bucket totals and review the documented Cloudflare egress option before enabling it.

Test alert thresholds in the dev environment by lowering its configured cap and confirming the admin meter and applicable guard respond. Restore the intended dev value afterward. Never change production caps for a test.
