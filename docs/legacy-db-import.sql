-- Phase 3: run AFTER legacy-db-prepare.sql and AFTER applying all current
-- supabase/migrations/0001..0017 to public. Run once, in the same database.
-- Legacy tables remain untouched under geet_legacy for rollback/audit.
begin;

create table if not exists geet_legacy.profile_map (
  legacy_id text primary key,
  profile_id uuid not null unique
);
-- Also repairs the FK if a previous attempt created the table before failing.
alter table geet_legacy.profile_map
  drop constraint if exists profile_map_profile_id_fkey;

-- Fail closed on unsupported data rather than silently truncating or dropping it.
do $check$
declare
  t text;
  has_rows boolean;
begin
  if to_regclass('geet_legacy.profiles') is null or to_regclass('geet_legacy.tracks') is null then
    raise exception 'geet_legacy.profiles and geet_legacy.tracks must exist';
  end if;
  if exists (select 1 from geet_legacy.tracks where duration_s < 0) then
    raise exception 'Negative track duration found';
  end if;
  if exists (select 1 from geet_legacy.tracks where duration_s > 2147483) then
    raise exception 'A track duration cannot fit the current duration_ms integer column';
  end if;
  if exists (select 1 from geet_legacy.profiles where char_length(display_name) > 60) then
    raise exception 'A display name exceeds the current 60-character limit';
  end if;
  if exists (select 1 from geet_legacy.profiles
             where username !~ '^[a-z0-9_.]{3,20}$') then
    raise exception 'A username does not meet the current format/length rule';
  end if;
  if exists (select 1 from geet_legacy.profiles
             where cardinality(favorite_artists) > 50) then
    raise exception 'A profile has more than 50 favorite artists';
  end if;
  if exists (select 1 from geet_legacy.messages where char_length(body) > 2000) then
    raise exception 'A message exceeds the current 2000-character limit';
  end if;
  if exists (select 1 from geet_legacy.suggestions where char_length(note) > 200) then
    raise exception 'A suggestion note exceeds the current 200-character limit';
  end if;
  if exists (select 1 from geet_legacy.profiles where role not in ('user','admin')) then
    raise exception 'Unknown legacy profile role';
  end if;
  if exists (select 1 from geet_legacy.playlists where char_length(name) not between 1 and 100) then
    raise exception 'A playlist name is empty or exceeds the current 100-character limit';
  end if;
  if exists (select 1 from geet_legacy.upload_jobs group by track_id having count(*) > 1) then
    raise exception 'Multiple legacy upload jobs exist for one track; current schema permits one';
  end if;
  if exists (
    select 1 from geet_legacy.friendships
    where status <> 'declined'
    group by least(requester, addressee), greatest(requester, addressee)
    having count(*) > 1
  ) then
    raise exception 'Reciprocal legacy friendship rows conflict with the current one-row-per-pair rule';
  end if;
  if exists (select 1 from geet_legacy.tracks where plays < 0) then
    raise exception 'Negative track play count found';
  end if;
  if exists (select 1 from geet_legacy.play_history where listened_s > 2147483) then
    raise exception 'A listening duration cannot fit the current listened_ms integer column';
  end if;
  if exists (select 1 from geet_legacy.jams where rev < 0 or rev > 2147483647) then
    raise exception 'A jam revision cannot fit the current version integer column';
  end if;
  if exists (select 1 from geet_legacy.profile_map) then
    raise exception 'Legacy profile map already exists; this import is one-time only';
  end if;
  foreach t in array array[
    'profiles','identities','tracks','track_files','track_lyrics','favorites',
    'playlists','playlist_tracks','friendships','conversations','jams','jam_members',
    'jam_queue','messages','conversation_reads','play_history','search_history',
    'suggestions','devices','push_tokens','usage_daily','rate_limits','egress_daily',
    'upload_jobs','promos','reports'
  ] loop
    execute format('select exists (select 1 from public.%I)', t) into has_rows;
    if has_rows then
      raise exception 'public.% already contains rows; import requires empty target tables', t;
    end if;
  end loop;
end
$check$;

-- Keep Clerk subjects and give each profile its new UUID primary key.
insert into geet_legacy.profile_map (legacy_id, profile_id)
select id, gen_random_uuid() from geet_legacy.profiles;

insert into public.profiles (id, username, display_name, avatar_url, role, language,
                             favourite_artists, onboarded_at, created_at)
select m.profile_id, p.username, p.display_name, p.avatar_url,
       case when p.role = 'admin' then 'admin' else 'user' end,
       case when p.language in ('en','pa','hi') then p.language else 'en' end,
       coalesce(p.favorite_artists, '{}'),
       case when p.onboarded then p.created_at else null end, p.created_at
from geet_legacy.profiles p
join geet_legacy.profile_map m on m.legacy_id=p.id;

do $mapped_profiles$
begin
  if exists (
    select 1 from geet_legacy.profile_map m
    left join public.profiles p on p.id=m.profile_id
    where p.id is null
  ) then
    raise exception 'A legacy profile mapping has no matching imported profile';
  end if;
end
$mapped_profiles$;

insert into public.identities(provider, subject, profile_id)
select 'clerk', legacy_id, profile_id from geet_legacy.profile_map;

insert into public.tracks (id, uploader_id, title, artist, album, language,
                           duration_ms, status, plays, created_at)
select t.id, m.profile_id, t.title, coalesce(nullif(t.artist,''),'Unknown artist'),
       nullif(t.album,''), t.language,
       t.duration_s*1000,
       case t.status when 'processing' then 'processing' when 'ready' then 'ready'
            when 'failed' then 'failed' when 'removed' then 'removed' else 'queued' end,
       greatest(t.plays,0), t.created_at
from geet_legacy.tracks t
left join geet_legacy.profile_map m on m.legacy_id = t.uploader;

insert into public.track_files(track_id, kind, path, size_bytes, codec)
select track_id, kind, path, bytes, codec
from geet_legacy.track_files;

insert into public.track_files(track_id, kind, path)
select id, 'cover', cover_path from geet_legacy.tracks where cover_path is not null
on conflict (track_id, kind) do nothing;

insert into public.track_lyrics(track_id, plain, synced, source)
select track_id, body, null,
       case when source in ('lrclib') then 'lrclib' else 'uploader' end
from geet_legacy.track_lyrics;

insert into public.favorites(profile_id, track_id, created_at)
select m.profile_id, f.track_id, f.created_at
from geet_legacy.favorites f join geet_legacy.profile_map m on m.legacy_id=f.user_id;

insert into public.playlists(id, owner_id, name, kind, created_at, updated_at)
select p.id, m.profile_id, p.name, p.kind, p.created_at, p.created_at
from geet_legacy.playlists p join geet_legacy.profile_map m on m.legacy_id=p.owner;

insert into public.playlist_tracks(playlist_id, track_id, position)
select playlist_id, track_id, position from geet_legacy.playlist_tracks;

insert into public.friendships(id, requester_id, addressee_id, status, created_at, updated_at)
select f.id, a.profile_id, b.profile_id,
       f.status,
       f.created_at, f.created_at
from geet_legacy.friendships f
join geet_legacy.profile_map a on a.legacy_id=f.requester
join geet_legacy.profile_map b on b.legacy_id=f.addressee
where f.status <> 'declined';

insert into public.conversations(id, user_a, user_b, created_at)
select c.id, least(a.profile_id,b.profile_id), greatest(a.profile_id,b.profile_id), c.created_at
from geet_legacy.conversations c
join geet_legacy.profile_map a on a.legacy_id=c.user_a
join geet_legacy.profile_map b on b.legacy_id=c.user_b;

do $import_jams$
declare
  old_jam record;
  new_code text;
begin
  for old_jam in
    select j.*, m.profile_id
    from geet_legacy.jams j
    join geet_legacy.profile_map m on m.legacy_id=j.host
  loop
    loop
      select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + floor(random()*31)::int, 1), '')
      into new_code
      from generate_series(1,6);
      exit when not exists (select 1 from public.jams where code=new_code);
    end loop;

    insert into public.jams(id, code, host_id, track_id, position_ms, is_playing,
                            version, updated_at, ended_at, created_at)
    values (old_jam.id, new_code, old_jam.profile_id, old_jam.track_id,
            greatest(old_jam.position_ms,0), old_jam.is_playing, old_jam.rev::int,
            old_jam.updated_at,
            case when old_jam.ended then old_jam.updated_at else null end,
            old_jam.created_at);
  end loop;
end
$import_jams$;

insert into public.jam_members(jam_id, profile_id, joined_at)
select jm.jam_id, m.profile_id, jm.joined_at
from geet_legacy.jam_members jm join geet_legacy.profile_map m on m.legacy_id=jm.user_id;

insert into public.jam_queue(id, jam_id, track_id, added_by, position, created_at)
select q.id, q.jam_id, q.track_id, m.profile_id, q.position, q.created_at
from geet_legacy.jam_queue q left join geet_legacy.profile_map m on m.legacy_id=q.added_by;

insert into public.messages(id, conversation_id, sender_id, kind, body, track_id, jam_id, created_at)
select x.id, x.conversation_id, m.profile_id, x.type, x.body, x.track_id, x.jam_id, x.created_at
from geet_legacy.messages x join geet_legacy.profile_map m on m.legacy_id=x.sender;

insert into public.conversation_reads(conversation_id, profile_id, last_read_at)
select r.conversation_id, m.profile_id, r.last_read_at
from geet_legacy.conversation_reads r join geet_legacy.profile_map m on m.legacy_id=r.user_id;

insert into public.play_history(id, profile_id, track_id, played_at, listened_ms, outcome)
select h.id, m.profile_id, h.track_id, h.played_at,
       h.listened_s*1000,
       case when h.outcome='played' then case when h.finished then 'completed' else 'partial' end
            else h.outcome end
from geet_legacy.play_history h join geet_legacy.profile_map m on m.legacy_id=h.user_id;

alter table public.search_history disable trigger search_history_trim_trg;
insert into public.search_history(id, profile_id, query, created_at)
select h.id, m.profile_id, h.term, h.searched_at
from geet_legacy.search_history h join geet_legacy.profile_map m on m.legacy_id=h.user_id;
alter table public.search_history enable trigger search_history_trim_trg;

insert into public.suggestions(id, from_id, to_id, track_id, note, seen_at, created_at)
select s.id, a.profile_id, b.profile_id, s.track_id, s.note,
       case when s.seen then s.created_at else null end, s.created_at
from geet_legacy.suggestions s
join geet_legacy.profile_map a on a.legacy_id=s.sender
join geet_legacy.profile_map b on b.legacy_id=s.recipient;

insert into public.devices(profile_id, name, kind, last_seen_at)
select m.profile_id, d.name, 'web', d.last_seen
from geet_legacy.devices d join geet_legacy.profile_map m on m.legacy_id=d.user_id;

insert into public.push_tokens(profile_id, kind, endpoint, created_at, prefs)
select m.profile_id,
       case when lower(p.platform)='web' then 'webpush' else 'fcm' end,
       p.token, p.created_at, '{}'::jsonb
from geet_legacy.push_tokens p join geet_legacy.profile_map m on m.legacy_id=p.user_id;

insert into public.usage_daily(profile_id, day, plays, uploads, ai_count)
select m.profile_id, u.day, u.full_plays, u.uploads, u.ai_requests
from geet_legacy.usage_daily u join geet_legacy.profile_map m on m.legacy_id=u.user_id;

insert into public.rate_limits(key, window_start, count)
select key, window_start, hits from geet_legacy.rate_limits;

insert into public.egress_daily(day, provider, bytes)
select day, kind, bytes from geet_legacy.egress_daily;

insert into public.upload_jobs(id, track_id, state, attempts, lease_until, claimed_by, error, created_at, updated_at)
select j.id, j.track_id,
       case j.status when 'queued' then 'queued' when 'running' then 'running'
            when 'done' then 'done' when 'failed' then 'failed' else 'awaiting_upload' end,
       j.attempts, j.locked_until, j.uploader, j.last_error, j.created_at, j.updated_at
from geet_legacy.upload_jobs j;

insert into public.promos(id, title, image_path, link, starts_at, ends_at, active)
select id, title, image_url, nullif(link_url,''), starts_at, ends_at, active
from geet_legacy.promos;

insert into public.reports(id, track_id, reporter_id, kind, reason, status)
select r.id, r.track_id, m.profile_id, 'song', r.reason,
       case r.status when 'resolved' then 'dismissed' else r.status end
from geet_legacy.reports r
left join geet_legacy.profile_map m on m.legacy_id=r.reporter;

commit;
