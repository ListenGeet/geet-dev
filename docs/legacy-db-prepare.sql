-- Phase 1: preserve the old public tables before applying this project's migrations.
-- Run once in the old Supabase database, then apply supabase/migrations/0001..0017.
-- This moves intact tables (including their rows, constraints, indexes and RLS policies)
-- into geet_legacy. It does not delete data.
begin;

create schema if not exists geet_legacy;

do $move$
declare
  t text;
  tables text[] := array[
    'conversation_reads','conversations','devices','egress_daily','favorites',
    'friendships','jam_members','jam_queue','jams','messages','play_history',
    'playlist_tracks','playlists','profiles','promos','push_tokens','rate_limits',
    'reports','search_history','suggestions','track_files','track_lyrics','tracks',
    'upload_jobs','usage_daily'
  ];
begin
  foreach t in array tables loop
    if to_regclass(format('public.%I', t)) is not null then
      if to_regclass(format('geet_legacy.%I', t)) is not null then
        raise exception 'Both public.% and geet_legacy.% exist; refusing to overwrite', t, t;
      end if;
      execute format('alter table public.%I set schema geet_legacy', t);
    end if;
  end loop;
end
$move$;

commit;
