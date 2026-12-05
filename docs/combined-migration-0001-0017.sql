-- ============================================================================
-- Source: 0001_identity_and_people.sql
-- ============================================================================
-- 0001 · extensions, identity mapping, people (docs/13)
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;

-- Clerk user ids are strings, profiles use UUIDs. `provider` leaves room for firebase later.
create table if not exists public.identities (
  provider   text not null,
  subject    text not null,
  profile_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (provider, subject)
);

create table if not exists public.profiles (
  id                 uuid primary key default gen_random_uuid(),
  username           text unique check (username ~ '^[a-z0-9_.]{3,20}$'),
  display_name       text check (char_length(display_name) <= 60),
  avatar_url         text,
  role               text not null default 'user' check (role in ('user', 'uploader', 'admin')),
  language           text not null default 'en' check (language in ('en', 'pa', 'hi')),
  music_languages    text[] not null default '{}',
  favourite_artists  text[] not null default '{}',
  show_listening     text not null default 'friends' check (show_listening in ('friends', 'nobody')),
  accept_requests    text not null default 'everyone' check (accept_requests in ('everyone', 'nobody')),
  onboarded_at       timestamptz,
  username_changed_at timestamptz,
  email_news         boolean not null default false,
  email_news_at      timestamptz,
  welcome_sent_at    timestamptz,
  created_at         timestamptz not null default now(),
  constraint profiles_music_languages_len check (cardinality(music_languages) <= 12),
  constraint profiles_favourite_artists_len check (cardinality(favourite_artists) <= 50)
);

alter table public.identities
  drop constraint if exists identities_profile_id_fkey,
  add constraint identities_profile_id_fkey
    foreign key (profile_id) references public.profiles (id) on delete cascade;
create index if not exists identities_profile_idx on public.identities (profile_id);

-- Maps the Clerk `sub` in the request token to a profile. Security definer so it can read identities.
-- Legacy databases may already define public.uid() with a different return type.
drop function if exists public.uid() cascade;
create or replace function public.uid() returns uuid
language sql stable security definer set search_path = public
as $$
  select profile_id from public.identities
  where provider = 'clerk' and subject = (auth.jwt() ->> 'sub')
$$;
revoke all on function public.uid() from public;
grant execute on function public.uid() to anon, authenticated, service_role;

-- Safe columns only. Email is never stored in profiles.
create or replace view public.public_profiles as
  select id, username, display_name, avatar_url from public.profiles;
revoke all on public.public_profiles from anon;
grant select on public.public_profiles to authenticated, service_role;

create table if not exists public.devices (
  id                 uuid primary key default gen_random_uuid(),
  profile_id         uuid not null references public.profiles (id) on delete cascade,
  name               text not null,
  kind               text not null check (kind in ('web', 'android', 'ios')),
  last_seen_at       timestamptz not null default now(),
  listening_track_id uuid,
  listening_since    timestamptz
);
create index if not exists devices_profile_idx on public.devices (profile_id);

create table if not exists public.push_tokens (
  id          uuid primary key default gen_random_uuid(),
  profile_id  uuid not null references public.profiles (id) on delete cascade,
  device_id   uuid references public.devices (id) on delete cascade,
  kind        text not null check (kind in ('webpush', 'fcm')),
  endpoint    text not null,
  keys        jsonb,
  prefs       jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  unique (kind, endpoint)
);
create index if not exists push_tokens_profile_idx on public.push_tokens (profile_id);

-- No IP address is stored. Rows are deleted 90 days after last_seen (cleanup cron, later phase).
create table if not exists public.sign_in_devices (
  id               uuid primary key default gen_random_uuid(),
  profile_id       uuid not null references public.profiles (id) on delete cascade,
  fingerprint      text not null,
  label            text,
  city             text,
  country          text,
  first_seen       timestamptz not null default now(),
  last_seen        timestamptz not null default now(),
  clerk_session_id text,
  unique (profile_id, fingerprint)
);
create index if not exists sign_in_devices_last_seen_idx on public.sign_in_devices (last_seen);

-- ============================================================================
-- Source: 0002_email.sql
-- ============================================================================
-- 0002 · email tables (docs/13, docs/20). Server only: no policies.
create table if not exists public.email_campaigns (
  id            uuid primary key default gen_random_uuid(),
  template      text not null,
  language      text not null default 'en' check (language in ('en', 'pa', 'hi')),
  subject       text not null,
  preheader     text,
  content       jsonb not null default '{}'::jsonb,
  scheduled_for timestamptz,
  status        text not null default 'draft' check (status in ('draft', 'scheduled', 'sending', 'sent', 'cancelled')),
  created_by    uuid references public.profiles (id) on delete set null,
  created_at    timestamptz not null default now()
);

create table if not exists public.email_jobs (
  id              uuid primary key default gen_random_uuid(),
  kind            text not null check (kind in ('code', 'welcome', 'alert', 'marketing', 'copyright', 'digest')),
  priority        int not null default 5,
  profile_id      uuid references public.profiles (id) on delete cascade,
  template        text not null,
  data            jsonb not null default '{}'::jsonb,
  state           text not null default 'queued' check (state in ('queued', 'sent', 'failed', 'cancelled')),
  send_after      timestamptz not null default now(),
  campaign_id     uuid references public.email_campaigns (id) on delete set null,
  attempts        int not null default 0,
  idempotency_key text not null unique,
  created_at      timestamptz not null default now()
);
create index if not exists email_jobs_queue_idx on public.email_jobs (state, send_after, priority);

-- No address and no body, ever. Deleted after 90 days.
create table if not exists public.email_log (
  id         uuid primary key default gen_random_uuid(),
  job_id     uuid references public.email_jobs (id) on delete set null,
  template   text not null,
  profile_id uuid references public.profiles (id) on delete set null,
  resend_id  text,
  status     text not null,
  created_at timestamptz not null default now()
);
create index if not exists email_log_created_idx on public.email_log (created_at);

create table if not exists public.email_suppressions (
  profile_id uuid primary key references public.profiles (id) on delete cascade,
  reason     text not null check (reason in ('bounce', 'complaint', 'unsubscribe')),
  created_at timestamptz not null default now()
);

-- ============================================================================
-- Source: 0003_catalogue.sql
-- ============================================================================
-- 0003 · catalogue (docs/13)
create table if not exists public.tracks (
  id          uuid primary key default gen_random_uuid(),
  uploader_id uuid references public.profiles (id) on delete set null,
  title       text not null,
  artist      text not null,
  artist_key  text not null default '',
  album       text,
  language    text,
  genre       text,
  search_text text not null default '',
  translit    text,
  duration_ms int check (duration_ms is null or duration_ms >= 0),
  waveform    smallint[] check (waveform is null or cardinality(waveform) = 64),
  status      text not null default 'uploading'
              check (status in ('uploading', 'queued', 'processing', 'ready', 'failed', 'hidden', 'removed')),
  plays       int not null default 0,
  error       text,
  created_at  timestamptz not null default now(),
  removed_at  timestamptz,
  removed_by  uuid references public.profiles (id) on delete set null
);

-- artist_key: lower, trimmed, NFKC. search_text: title + artist + album + transliteration.
create or replace function public.tracks_derive() returns trigger
language plpgsql set search_path = public
as $$
begin
  new.artist_key := lower(btrim(normalize(new.artist, NFKC)));
  new.search_text := lower(normalize(concat_ws(' ', new.title, new.artist, new.album, new.translit), NFKC));
  return new;
end
$$;
drop trigger if exists tracks_derive_trg on public.tracks;
create trigger tracks_derive_trg before insert or update of title, artist, album, translit
  on public.tracks for each row execute function public.tracks_derive();

create index if not exists tracks_search_trgm on public.tracks using gin (search_text extensions.gin_trgm_ops);
create index if not exists tracks_status_created on public.tracks (status, created_at desc);
create index if not exists tracks_artist_key on public.tracks (artist_key);
create index if not exists tracks_language on public.tracks (language);

create table if not exists public.track_files (
  track_id     uuid not null references public.tracks (id) on delete cascade,
  kind         text not null check (kind in ('full', 'preview', 'cover')),
  path         text not null,
  size_bytes   bigint,
  codec        text,
  bitrate_kbps int,
  content_type text,
  primary key (track_id, kind)
);

create table if not exists public.track_lyrics (
  track_id uuid primary key references public.tracks (id) on delete cascade,
  plain    text,
  synced   jsonb
);

create table if not exists public.promos (
  id           uuid primary key default gen_random_uuid(),
  kicker       text,
  title        text not null,
  button_label text,
  image_path   text,
  link         text,
  starts_at    timestamptz,
  ends_at      timestamptz,
  active       boolean not null default false,
  sort         int not null default 0,
  created_at   timestamptz not null default now()
);

create table if not exists public.reports (
  id             uuid primary key default gen_random_uuid(),
  track_id       uuid references public.tracks (id) on delete set null,
  reporter_id    uuid references public.profiles (id) on delete set null,
  reporter_email text,
  kind           text not null check (kind in ('song', 'copyright')),
  reason         text not null,
  note           text check (char_length(note) <= 500),
  claimant       jsonb,
  status         text not null default 'open' check (status in ('open', 'dismissed', 'removed')),
  handled_by     uuid references public.profiles (id) on delete set null,
  handled_at     timestamptz,
  created_at     timestamptz not null default now()
);
create index if not exists reports_status_idx on public.reports (status, created_at desc);

create table if not exists public.upload_jobs (
  id          uuid primary key default gen_random_uuid(),
  track_id    uuid not null references public.tracks (id) on delete cascade,
  state       text not null default 'awaiting_upload'
              check (state in ('awaiting_upload', 'queued', 'running', 'done', 'failed')),
  attempts    int not null default 0,
  lease_until timestamptz,
  claimed_by  text,
  error       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists upload_jobs_claim_idx on public.upload_jobs (state, created_at);

create table if not exists public.admin_log (
  id          uuid primary key default gen_random_uuid(),
  admin_id    uuid references public.profiles (id) on delete set null,
  action      text not null,
  target_type text,
  target_id   text,
  detail      jsonb,
  created_at  timestamptz not null default now()
);

-- ============================================================================
-- Source: 0004_library.sql
-- ============================================================================
-- 0004 · library (docs/13)
create table if not exists public.favorites (
  profile_id uuid not null references public.profiles (id) on delete cascade,
  track_id   uuid not null references public.tracks (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (profile_id, track_id)
);

create table if not exists public.playlists (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null references public.profiles (id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 80),
  kind       text not null default 'user' check (kind in ('user', 'daily_mix')),
  mix_index  int check (mix_index between 1 and 3),
  updated_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index if not exists playlists_owner_idx on public.playlists (owner_id);

create table if not exists public.playlist_tracks (
  playlist_id uuid not null references public.playlists (id) on delete cascade,
  track_id    uuid not null references public.tracks (id) on delete cascade,
  position    int not null,
  added_at    timestamptz not null default now(),
  primary key (playlist_id, track_id)
);
create index if not exists playlist_tracks_order_idx on public.playlist_tracks (playlist_id, position);

create table if not exists public.play_history (
  id          uuid primary key default gen_random_uuid(),
  profile_id  uuid not null references public.profiles (id) on delete cascade,
  track_id    uuid not null references public.tracks (id) on delete cascade,
  played_at   timestamptz not null default now(),
  listened_ms int not null default 0 check (listened_ms >= 0),
  outcome     text not null check (outcome in ('completed', 'skipped', 'partial'))
);
create index if not exists play_history_profile_idx on public.play_history (profile_id, played_at desc);
create index if not exists play_history_track_idx on public.play_history (track_id, played_at desc);

create table if not exists public.search_history (
  id         uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles (id) on delete cascade,
  query      text not null check (char_length(query) <= 100),
  created_at timestamptz not null default now()
);
create index if not exists search_history_profile_idx on public.search_history (profile_id, created_at desc);

-- Keep the newest 20 per user, on insert.
create or replace function public.search_history_trim() returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  delete from public.search_history
  where profile_id = new.profile_id
    and id in (
      select id from public.search_history where profile_id = new.profile_id
      order by created_at desc, id offset 20
    );
  return null;
end
$$;
drop trigger if exists search_history_trim_trg on public.search_history;
create trigger search_history_trim_trg after insert on public.search_history
  for each row execute function public.search_history_trim();

-- ============================================================================
-- Source: 0005_social.sql
-- ============================================================================
-- 0005 · social (docs/13)
create table if not exists public.friendships (
  id           uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  addressee_id uuid not null references public.profiles (id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending', 'accepted', 'blocked')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  check (requester_id <> addressee_id)
);
-- One row per pair, whichever way round.
create unique index if not exists friendships_pair_uniq on public.friendships (
  (case when requester_id < addressee_id then requester_id else addressee_id end),
  (case when requester_id < addressee_id then addressee_id else requester_id end)
);
create index if not exists friendships_addressee_idx on public.friendships (addressee_id);

create table if not exists public.suggestions (
  id         uuid primary key default gen_random_uuid(),
  from_id    uuid not null references public.profiles (id) on delete cascade,
  to_id      uuid not null references public.profiles (id) on delete cascade,
  track_id   uuid not null references public.tracks (id) on delete cascade,
  note       text check (char_length(note) <= 200),
  seen_at    timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists suggestions_to_idx on public.suggestions (to_id, created_at desc);

create table if not exists public.conversations (
  id              uuid primary key default gen_random_uuid(),
  user_a          uuid not null references public.profiles (id) on delete cascade,
  user_b          uuid not null references public.profiles (id) on delete cascade,
  created_at      timestamptz not null default now(),
  last_message_at timestamptz,
  check (user_a < user_b),
  unique (user_a, user_b)
);
create index if not exists conversations_b_idx on public.conversations (user_b);

create table if not exists public.jams (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique check (code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$'),
  host_id     uuid not null references public.profiles (id) on delete cascade,
  controls    text not null default 'host' check (controls in ('host', 'everyone')),
  track_id    uuid references public.tracks (id) on delete set null,
  position_ms int not null default 0,
  is_playing  boolean not null default false,
  version     int not null default 0,
  updated_at  timestamptz not null default now(),
  ended_at    timestamptz,
  created_at  timestamptz not null default now()
);

create table if not exists public.jam_members (
  jam_id     uuid not null references public.jams (id) on delete cascade,
  profile_id uuid not null references public.profiles (id) on delete cascade,
  joined_at  timestamptz not null default now(),
  left_at    timestamptz,
  primary key (jam_id, profile_id)
);
create index if not exists jam_members_profile_idx on public.jam_members (profile_id);

create table if not exists public.jam_queue (
  id         uuid primary key default gen_random_uuid(),
  jam_id     uuid not null references public.jams (id) on delete cascade,
  track_id   uuid not null references public.tracks (id) on delete cascade,
  added_by   uuid references public.profiles (id) on delete set null,
  position   int not null,
  created_at timestamptz not null default now()
);
create index if not exists jam_queue_order_idx on public.jam_queue (jam_id, position);

create table if not exists public.messages (
  id              uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id       uuid not null references public.profiles (id) on delete cascade,
  kind            text not null default 'text' check (kind in ('text', 'track', 'jam')),
  body            text check (char_length(body) <= 2000),
  track_id        uuid references public.tracks (id) on delete set null,
  jam_id          uuid references public.jams (id) on delete set null,
  deleted_at      timestamptz,
  created_at      timestamptz not null default now()
);
create index if not exists messages_conv_idx on public.messages (conversation_id, created_at desc);

create table if not exists public.conversation_reads (
  conversation_id      uuid not null references public.conversations (id) on delete cascade,
  profile_id           uuid not null references public.profiles (id) on delete cascade,
  last_read_at         timestamptz not null default now(),
  last_read_message_id uuid references public.messages (id) on delete set null,
  primary key (conversation_id, profile_id)
);

-- Operational
create table if not exists public.usage_daily (
  profile_id uuid not null references public.profiles (id) on delete cascade,
  day        date not null,
  plays      int not null default 0,
  uploads    int not null default 0,
  ai_count   int not null default 0,
  primary key (profile_id, day)
);

create table if not exists public.rate_limits (
  key          text not null,
  window_start timestamptz not null,
  count        int not null default 0,
  primary key (key, window_start)
);
create index if not exists rate_limits_window_idx on public.rate_limits (window_start);

create table if not exists public.egress_daily (
  day      date not null,
  provider text not null,
  bytes    bigint not null default 0,
  primary key (day, provider)
);

-- ============================================================================
-- Source: 0006_functions.sql
-- ============================================================================
-- 0006 · functions (docs/13). Sensitive ones are security definer with explicit grants.

create or replace function public.is_jam_member(p_jam uuid) returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.jam_members m
    where m.jam_id = p_jam and m.profile_id = public.uid() and m.left_at is null
  )
$$;

create or replace function public.are_friends(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester_id = p_a and f.addressee_id = p_b) or (f.requester_id = p_b and f.addressee_id = p_a))
  )
$$;

-- Creates the profile and identity together, once, even when two requests race.
create or replace function public.ensure_profile(
  p_provider text, p_subject text, p_display_name text, p_avatar_url text, p_role text
) returns public.profiles
language plpgsql security definer set search_path = public
as $$
declare
  v_id uuid;
  v_row public.profiles;
begin
  perform pg_advisory_xact_lock(hashtext(p_provider || ':' || p_subject));
  select profile_id into v_id from public.identities where provider = p_provider and subject = p_subject;
  if v_id is null then
    insert into public.profiles (display_name, avatar_url, role)
    values (nullif(left(btrim(coalesce(p_display_name, '')), 60), ''), p_avatar_url,
            case when p_role in ('user', 'uploader', 'admin') then p_role else 'user' end)
    returning id into v_id;
    insert into public.identities (provider, subject, profile_id) values (p_provider, p_subject, v_id);
  end if;
  select * into v_row from public.profiles where id = v_id;
  return v_row;
end
$$;

create or replace function public.claim_upload_job(p_worker text, p_lease_seconds int)
returns public.upload_jobs
language plpgsql security definer set search_path = public
as $$
declare
  v_job public.upload_jobs;
begin
  -- Expired leases that already used all 3 attempts end as failed.
  with dead as (
    update public.upload_jobs set state = 'failed', error = coalesce(error, 'Timed out'), updated_at = now()
    where state = 'running' and lease_until < now() and attempts >= 3
    returning track_id
  )
  update public.tracks set status = 'failed', error = coalesce(error, 'Timed out')
  where id in (select track_id from dead);

  update public.upload_jobs j
  set state = 'running', attempts = j.attempts + 1, claimed_by = p_worker,
      lease_until = now() + make_interval(secs => p_lease_seconds), updated_at = now()
  where j.id = (
    select id from public.upload_jobs
    where (state = 'queued' or (state = 'running' and lease_until < now())) and attempts < 3
    order by created_at
    for update skip locked
    limit 1
  )
  returning j.* into v_job;

  if v_job.id is not null then
    update public.tracks set status = 'processing' where id = v_job.track_id and status in ('queued', 'processing');
  end if;
  return v_job;
end
$$;

create or replace function public.complete_upload_job(
  p_job uuid, p_duration_ms int, p_waveform smallint[], p_files jsonb
) returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_track uuid;
begin
  update public.upload_jobs set state = 'done', lease_until = null, error = null, updated_at = now()
  where id = p_job returning track_id into v_track;
  if v_track is null then raise exception 'upload job not found'; end if;

  insert into public.track_files (track_id, kind, path, size_bytes, codec, bitrate_kbps, content_type)
  select v_track, f ->> 'kind', f ->> 'path', (f ->> 'size_bytes')::bigint, f ->> 'codec',
         (f ->> 'bitrate_kbps')::int, f ->> 'content_type'
  from jsonb_array_elements(coalesce(p_files, '[]'::jsonb)) f
  on conflict (track_id, kind) do update
    set path = excluded.path, size_bytes = excluded.size_bytes, codec = excluded.codec,
        bitrate_kbps = excluded.bitrate_kbps, content_type = excluded.content_type;

  update public.tracks set status = 'ready', duration_ms = p_duration_ms, waveform = p_waveform, error = null
  where id = v_track and status in ('queued', 'processing', 'failed');
end
$$;

-- Retries until 3 attempts, then the job and the track end as failed.
create or replace function public.fail_upload_job(p_job uuid, p_error text) returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_job public.upload_jobs;
begin
  select * into v_job from public.upload_jobs where id = p_job for update;
  if v_job.id is null then raise exception 'upload job not found'; end if;
  if v_job.attempts >= 3 then
    update public.upload_jobs set state = 'failed', error = left(p_error, 500), lease_until = null, updated_at = now()
    where id = p_job;
    update public.tracks set status = 'failed', error = left(p_error, 500) where id = v_job.track_id;
  else
    update public.upload_jobs set state = 'queued', error = left(p_error, 500), lease_until = null, updated_at = now()
    where id = p_job;
  end if;
end
$$;

-- Cross-instance counter. Returns true while the caller is within the limit.
create or replace function public.rate_limit_hit(p_key text, p_limit int, p_window_seconds int) returns boolean
language plpgsql security definer set search_path = public
as $$
declare
  v_start timestamptz := to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  v_count int;
begin
  insert into public.rate_limits (key, window_start, count) values (p_key, v_start, 1)
  on conflict (key, window_start) do update set count = public.rate_limits.count + 1
  returning count into v_count;
  return v_count <= p_limit;
end
$$;

create or replace function public.bump_usage(p_profile uuid, p_field text) returns void
language plpgsql security definer set search_path = public
as $$
begin
  if p_field not in ('plays', 'uploads', 'ai_count') then raise exception 'unknown usage field'; end if;
  execute format(
    'insert into public.usage_daily (profile_id, day, %1$I) values ($1, current_date, 1)
     on conflict (profile_id, day) do update set %1$I = public.usage_daily.%1$I + 1', p_field
  ) using p_profile;
end
$$;

create or replace function public.record_egress(p_provider text, p_bytes bigint) returns void
language sql security definer set search_path = public
as $$
  insert into public.egress_daily (day, provider, bytes) values (current_date, p_provider, p_bytes)
  on conflict (day, provider) do update set bytes = public.egress_daily.bytes + excluded.bytes
$$;

-- Top tracks by plays in the last p_days. Reads play_history of everyone, so security definer; ready tracks only.
create or replace function public.popular_tracks(p_language text, p_days int, p_limit int)
returns setof public.tracks
language sql stable security definer set search_path = public
as $$
  select t.* from public.tracks t
  left join (
    select track_id, count(*) c from public.play_history
    where played_at > now() - make_interval(days => p_days) group by track_id
  ) h on h.track_id = t.id
  where t.status = 'ready' and (p_language is null or t.language = p_language)
  order by coalesce(h.c, 0) desc, t.plays desc, t.created_at desc
  limit least(greatest(p_limit, 1), 100)
$$;

-- Trigram plus prefix search. Security invoker: RLS already hides tracks that are not ready.
create or replace function public.search_tracks(p_q text, p_language text, p_limit int, p_offset int)
returns setof public.tracks
language sql stable set search_path = public, extensions
as $$
  with q as (select lower(btrim(normalize(coalesce(p_q, ''), NFKC))) as n)
  select t.* from public.tracks t, q
  where q.n <> '' and t.status = 'ready'
    and (p_language is null or t.language = p_language)
    and (t.search_text ilike '%' || replace(replace(replace(q.n, '\', '\\'), '%', '\%'), '_', '\_') || '%'
         or t.search_text operator(extensions.%) q.n)
  order by (t.search_text like replace(replace(replace(q.n, '\', '\\'), '%', '\%'), '_', '\_') || '%') desc,
           (t.title ilike replace(replace(replace(q.n, '\', '\\'), '%', '\%'), '_', '\_') || '%') desc,
           extensions.similarity(t.search_text, q.n) desc, t.plays desc
  limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0)
$$;

-- Daily Mix 1 to 3, 25 songs each, from favourite artists, history, likes and language.
create or replace function public.generate_daily_mix(p_profile uuid) returns int
language plpgsql security definer set search_path = public
as $$
declare
  v_total int;
begin
  delete from public.playlists where owner_id = p_profile and kind = 'daily_mix';

  create temp table if not exists _mix (track_id uuid, rn int) on commit drop;
  truncate _mix;

  insert into _mix (track_id, rn)
  with me as (select music_languages, favourite_artists from public.profiles where id = p_profile),
  taste as (
    select lower(btrim(normalize(a, NFKC))) as artist_key, null::text as genre from me, unnest(me.favourite_artists) a
    union all
    select t.artist_key, t.genre from public.favorites f join public.tracks t on t.id = f.track_id where f.profile_id = p_profile
    union all
    select t.artist_key, t.genre from public.play_history h join public.tracks t on t.id = h.track_id
      where h.profile_id = p_profile and h.outcome <> 'skipped' and h.played_at > now() - interval '90 days'
  ),
  scored as (
    select t.id,
      (case when t.artist_key in (select artist_key from taste) then 3 else 0 end)
      + (case when t.language = any (me.music_languages) then 1 else 0 end)
      + (case when t.genre is not null and t.genre in (select genre from taste) then 1 else 0 end) as score
    from public.tracks t cross join me where t.status = 'ready'
  )
  select id, row_number() over (order by score desc, md5(id::text || p_profile::text || current_date::text))
  from scored where score > 0
  order by 2 limit 75;

  with mixes as (
    insert into public.playlists (owner_id, name, kind, mix_index)
    select p_profile, 'Daily Mix ' || i, 'daily_mix', i from generate_series(1, 3) i
    returning id, mix_index
  )
  insert into public.playlist_tracks (playlist_id, track_id, position)
  select m.id, x.track_id, (x.rn - 1) / 3
  from _mix x join mixes m on m.mix_index = ((x.rn - 1) % 3) + 1;

  delete from public.playlists p
  where p.owner_id = p_profile and p.kind = 'daily_mix'
    and not exists (select 1 from public.playlist_tracks pt where pt.playlist_id = p.id);

  select count(*) into v_total from _mix;
  return v_total;
end
$$;

create or replace function public.join_jam(p_code text) returns public.jams
language plpgsql security definer set search_path = public
as $$
declare
  v_me uuid := public.uid();
  v_jam public.jams;
begin
  if v_me is null then raise exception 'not signed in' using errcode = '28000'; end if;
  select * into v_jam from public.jams where code = upper(btrim(p_code)) for update;
  if v_jam.id is null then raise exception 'jam not found' using errcode = 'P0002'; end if;
  if v_jam.ended_at is not null then raise exception 'jam ended' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.jam_members where jam_id = v_jam.id and profile_id = v_me and left_at is null)
     and (select count(*) from public.jam_members where jam_id = v_jam.id and left_at is null) >= 8 then
    raise exception 'jam is full' using errcode = 'P0001';
  end if;
  insert into public.jam_members (jam_id, profile_id) values (v_jam.id, v_me)
  on conflict (jam_id, profile_id) do update set left_at = null,
    joined_at = case when public.jam_members.left_at is null then public.jam_members.joined_at else now() end;
  return v_jam;
end
$$;

-- The removal transaction (docs/09). Returns the storage paths; the server then deletes the objects.
create or replace function public.remove_track(p_track uuid, p_admin uuid) returns setof text
language plpgsql security definer set search_path = public
as $$
begin
  if not exists (select 1 from public.tracks where id = p_track) then raise exception 'track not found'; end if;
  update public.tracks set status = 'removed', removed_at = now(), removed_by = p_admin where id = p_track;
  delete from public.playlist_tracks where track_id = p_track;
  delete from public.favorites where track_id = p_track;
  delete from public.jam_queue where track_id = p_track;
  update public.jams set track_id = null where track_id = p_track;
  update public.reports set status = 'removed', handled_by = p_admin, handled_at = now()
  where track_id = p_track and status = 'open';
  insert into public.admin_log (admin_id, action, target_type, target_id) values (p_admin, 'remove_track', 'track', p_track::text);
  delete from public.track_lyrics where track_id = p_track;
  return query delete from public.track_files where track_id = p_track returning path;
end
$$;

-- Friends who are listening now, honouring each friend's privacy setting.
create or replace function public.friend_activity()
returns table (profile_id uuid, track_id uuid, listening_since timestamptz)
language sql stable security definer set search_path = public
as $$
  select p.id, d.listening_track_id, d.listening_since
  from public.devices d
  join public.profiles p on p.id = d.profile_id
  where public.uid() is not null
    and p.show_listening = 'friends'
    and d.listening_track_id is not null
    and d.last_seen_at > now() - interval '2 minutes'
    and public.are_friends(public.uid(), p.id)
$$;

-- Grants: nothing is executable by default.
do $$
declare
  f text;
begin
  foreach f in array array[
    'is_jam_member(uuid)', 'are_friends(uuid,uuid)', 'ensure_profile(text,text,text,text,text)',
    'claim_upload_job(text,int)', 'complete_upload_job(uuid,int,smallint[],jsonb)', 'fail_upload_job(uuid,text)',
    'rate_limit_hit(text,int,int)', 'bump_usage(uuid,text)', 'record_egress(text,bigint)',
    'popular_tracks(text,int,int)', 'search_tracks(text,text,int,int)', 'generate_daily_mix(uuid)',
    'join_jam(text)', 'remove_track(uuid,uuid)', 'friend_activity()'
  ] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
grant execute on function public.is_jam_member(uuid) to authenticated;
grant execute on function public.are_friends(uuid, uuid) to authenticated;
grant execute on function public.popular_tracks(text, int, int) to anon, authenticated;
grant execute on function public.search_tracks(text, text, int, int) to anon, authenticated;
grant execute on function public.join_jam(text) to authenticated;
grant execute on function public.friend_activity() to authenticated;

-- ============================================================================
-- Source: 0007_rls.sql
-- ============================================================================
-- 0007 · row level security on every table in public (docs/13)
do $$
declare
  t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- profiles: a user reads and edits only their own row. Others come through public_profiles.
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles for select to authenticated
  using (id = (select public.uid()));
drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select public.uid())) with check (id = (select public.uid()));
-- Column level: role, username, username_changed_at, onboarded_at, welcome_sent_at are server-written.
revoke insert, update, delete on public.profiles from anon, authenticated;
grant update (display_name, avatar_url, language, music_languages, favourite_artists, show_listening,
              accept_requests, email_news, email_news_at) on public.profiles to authenticated;

-- User data: own rows only.
do $$
declare
  r record;
begin
  for r in select * from (values
    ('favorites', 'profile_id'), ('play_history', 'profile_id'), ('search_history', 'profile_id'),
    ('devices', 'profile_id'), ('conversation_reads', 'profile_id'), ('playlists', 'owner_id')
  ) as v(tbl, col) loop
    execute format('drop policy if exists %1$I_own on public.%1$I', r.tbl);
    execute format(
      'create policy %1$I_own on public.%1$I for all to authenticated
         using (%2$I = (select public.uid())) with check (%2$I = (select public.uid()))', r.tbl, r.col);
  end loop;
end $$;

drop policy if exists playlist_tracks_own on public.playlist_tracks;
create policy playlist_tracks_own on public.playlist_tracks for all to authenticated
  using (exists (select 1 from public.playlists p where p.id = playlist_id and p.owner_id = (select public.uid())))
  with check (exists (select 1 from public.playlists p where p.id = playlist_id and p.owner_id = (select public.uid())));

-- Catalogue: ready tracks and live promos are public.
drop policy if exists tracks_public_ready on public.tracks;
create policy tracks_public_ready on public.tracks for select to anon, authenticated
  using (status = 'ready');
drop policy if exists promos_public_active on public.promos;
create policy promos_public_active on public.promos for select to anon, authenticated
  using (active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()));

-- Friends, suggestions
drop policy if exists friendships_select on public.friendships;
create policy friendships_select on public.friendships for select to authenticated
  using ((select public.uid()) in (requester_id, addressee_id));
drop policy if exists friendships_insert on public.friendships;
create policy friendships_insert on public.friendships for insert to authenticated
  with check (requester_id = (select public.uid()) and status = 'pending');

drop policy if exists suggestions_select on public.suggestions;
create policy suggestions_select on public.suggestions for select to authenticated
  using ((select public.uid()) in (from_id, to_id));
drop policy if exists suggestions_insert on public.suggestions;
create policy suggestions_insert on public.suggestions for insert to authenticated
  with check (from_id = (select public.uid()) and public.are_friends(from_id, to_id));

-- Conversations and messages: participants, friends only.
drop policy if exists conversations_select on public.conversations;
create policy conversations_select on public.conversations for select to authenticated
  using ((select public.uid()) in (user_a, user_b));
drop policy if exists conversations_insert on public.conversations;
create policy conversations_insert on public.conversations for insert to authenticated
  with check ((select public.uid()) in (user_a, user_b) and public.are_friends(user_a, user_b));

drop policy if exists messages_select on public.messages;
create policy messages_select on public.messages for select to authenticated
  using (exists (select 1 from public.conversations c
                 where c.id = conversation_id and (select public.uid()) in (c.user_a, c.user_b)));
drop policy if exists messages_insert on public.messages;
create policy messages_insert on public.messages for insert to authenticated
  with check (
    sender_id = (select public.uid())
    and exists (select 1 from public.conversations c
                where c.id = conversation_id and (select public.uid()) in (c.user_a, c.user_b)
                  and public.are_friends(c.user_a, c.user_b))
  );
drop policy if exists messages_update_sender on public.messages;
create policy messages_update_sender on public.messages for update to authenticated
  using (sender_id = (select public.uid())) with check (sender_id = (select public.uid()));
revoke update on public.messages from anon, authenticated;
grant update (deleted_at) on public.messages to authenticated;

-- Jams: current members only. Writes go through the API and join_jam().
drop policy if exists jams_select on public.jams;
create policy jams_select on public.jams for select to authenticated using (public.is_jam_member(id));
drop policy if exists jam_members_select on public.jam_members;
create policy jam_members_select on public.jam_members for select to authenticated using (public.is_jam_member(jam_id));
drop policy if exists jam_queue_select on public.jam_queue;
create policy jam_queue_select on public.jam_queue for select to authenticated using (public.is_jam_member(jam_id));
drop policy if exists jam_queue_insert on public.jam_queue;
create policy jam_queue_insert on public.jam_queue for insert to authenticated
  with check (added_by = (select public.uid()) and public.is_jam_member(jam_id));

-- Everything else (identities, push_tokens, sign_in_devices, email_*, track_files, track_lyrics,
-- reports, upload_jobs, admin_log, usage_daily, rate_limits, egress_daily): RLS on, no policies.
-- Writes by clients are removed even where a policy would otherwise allow them.
revoke insert, update, delete on public.tracks, public.promos from anon, authenticated;
revoke insert, update, delete on public.friendships, public.suggestions, public.conversations,
  public.jams, public.jam_members from anon, authenticated;
revoke insert, update, delete on public.jam_queue from anon;
grant insert on public.friendships, public.suggestions, public.conversations, public.jam_queue to authenticated;
revoke all on all tables in schema public from anon;
grant select on public.tracks, public.promos to anon;

-- ============================================================================
-- Source: 0008_realtime.sql
-- ============================================================================
-- 0008 · Realtime publication (docs/13). Subscribers only receive rows that RLS lets them see.
do $$
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
end $$;

do $$
declare
  t text;
begin
  foreach t in array array['messages', 'jams', 'jam_members', 'jam_queue', 'friendships', 'suggestions'] loop
    if not exists (
      select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ============================================================================
-- Source: 0009_top_artists.sql
-- ============================================================================
-- 0009 · artists for onboarding step 3: top by plays within the chosen languages (docs/05).
create or replace function public.top_artists(p_languages text[], p_limit int)
returns table (artist text, artist_key text, plays bigint)
language sql stable security definer set search_path = public
as $$
  select min(t.artist) as artist, t.artist_key, sum(t.plays)::bigint as plays
  from public.tracks t
  where t.status = 'ready' and t.artist_key <> ''
    and (p_languages is null or t.language = any (p_languages))
  group by t.artist_key
  order by sum(t.plays) desc, t.artist_key
  limit least(greatest(p_limit, 1), 50)
$$;
revoke all on function public.top_artists(text[], int) from public, anon, authenticated;
grant execute on function public.top_artists(text[], int) to service_role;

-- ============================================================================
-- Source: 0010_upload_metadata.sql
-- ============================================================================
-- Phase 2: retain the expected payload size and MIME type until the worker takes over.
alter table public.upload_jobs
  add column if not exists expected_size bigint check (expected_size is null or expected_size > 0),
  add column if not exists source_content_type text;

-- ============================================================================
-- Source: 0011_service_role_grants.sql
-- ============================================================================
-- The API uses the service role for trusted reads and writes after request
-- authorization. RLS remains enabled; anon/authenticated receive no access to
-- server-only data. Supabase's service role bypasses RLS but still needs SQL
-- object privileges, which are not guaranteed for manually created tables.
grant usage on schema public to service_role;
grant all privileges on all tables in schema public to service_role;
grant all privileges on all sequences in schema public to service_role;

-- Keep future migrations' tables and sequences usable by the trusted API role.
alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;

-- ============================================================================
-- Source: 0012_catalogue_play_count.sql
-- ============================================================================
-- Phase 3: count a play when the API grants an audio URL (guests and members).
create or replace function public.record_track_play(p_track uuid) returns void
language sql security definer set search_path = public
as $$
  update public.tracks set plays = plays + 1 where id = p_track and status = 'ready';
$$;

revoke all on function public.record_track_play(uuid) from public, anon, authenticated;
grant execute on function public.record_track_play(uuid) to service_role;

-- ============================================================================
-- Source: 0013_lyrics_source.sql
-- ============================================================================
-- Track whether lyrics came from the uploader or an automatic provider lookup.
alter table public.track_lyrics
  add column if not exists source text not null default 'uploader'
  check (source in ('uploader', 'lrclib', 'lyrics_ovh'));

-- ============================================================================
-- Source: 0014_phase4_library.sql
-- ============================================================================
-- Phase 4 library automation and playlist ordering.
alter table public.playlists drop constraint if exists playlists_name_check;
alter table public.playlists add constraint playlists_name_check check (char_length(name) between 1 and 100);
alter table public.tracks add column if not exists source_sha256 text check (source_sha256 is null or source_sha256 ~ '^[0-9a-f]{64}$');
create unique index if not exists tracks_uploader_source_sha256_idx on public.tracks (uploader_id, source_sha256) where source_sha256 is not null;
alter table public.profiles add column if not exists autoplay_similar boolean not null default true;
alter table public.profiles add column if not exists show_lyrics boolean not null default true;
alter table public.profiles add column if not exists keep_screen_awake boolean not null default false;
grant update (autoplay_similar, show_lyrics, keep_screen_awake) on public.profiles to authenticated;

create or replace function public.replace_playlist_tracks(p_playlist uuid, p_owner uuid, p_tracks uuid[])
returns void language plpgsql security definer set search_path = public
as $$
declare v_count int;
begin
  if cardinality(coalesce(p_tracks, '{}'::uuid[])) > 500 then raise exception 'playlist limit exceeded'; end if;
  select count(distinct track_id) into v_count from unnest(coalesce(p_tracks, '{}'::uuid[])) as items(track_id);
  if v_count <> cardinality(coalesce(p_tracks, '{}'::uuid[])) then raise exception 'duplicate tracks'; end if;
  perform 1 from public.playlists where id = p_playlist and owner_id = p_owner and kind = 'user' for update;
  if not found then raise exception 'playlist not found'; end if;
  select count(*) into v_count from public.tracks where id = any(coalesce(p_tracks, '{}'::uuid[])) and status = 'ready';
  if v_count <> cardinality(coalesce(p_tracks, '{}'::uuid[])) then raise exception 'track unavailable'; end if;
  delete from public.playlist_tracks where playlist_id = p_playlist;
  insert into public.playlist_tracks (playlist_id, track_id, position)
  select p_playlist, t, ord::int - 1 from unnest(coalesce(p_tracks, '{}'::uuid[])) with ordinality as x(t, ord);
  update public.playlists set updated_at = now() where id = p_playlist;
end $$;

create or replace function public.daily_mix_candidates()
returns table(profile_id uuid) language sql stable security definer set search_path = public
as $$
  select p.id from public.profiles p
  where (select count(*) from public.favorites f where f.profile_id = p.id)
      + (select count(*) from public.play_history h where h.profile_id = p.id and h.played_at > now() - interval '90 days') >= 5
$$;

create or replace function public.cleanup_retained_data()
returns void language plpgsql security definer set search_path = public
as $$
begin
  delete from public.play_history where played_at < now() - interval '12 months';
  delete from public.search_history where created_at < now() - interval '12 months';
  delete from public.rate_limits where window_start < now() - interval '1 day';
  delete from public.email_log where created_at < now() - interval '90 days';
  delete from public.sign_in_devices where last_seen < now() - interval '90 days';
  delete from public.upload_jobs where state in ('done', 'failed') and updated_at < now() - interval '14 days';
  update public.jams set ended_at = now(), is_playing = false, version = version + 1
    where ended_at is null and updated_at < now() - interval '6 hours';
  delete from public.jams where ended_at < now() - interval '30 days';
end $$;

revoke all on function public.replace_playlist_tracks(uuid, uuid, uuid[]) from public, anon, authenticated;
revoke all on function public.daily_mix_candidates() from public, anon, authenticated;
revoke all on function public.cleanup_retained_data() from public, anon, authenticated;
grant execute on function public.replace_playlist_tracks(uuid, uuid, uuid[]) to service_role;
grant execute on function public.daily_mix_candidates() to service_role;
grant execute on function public.cleanup_retained_data() to service_role;

-- ============================================================================
-- Source: 0015_phase5_social.sql
-- ============================================================================
-- 0015 · Phase 5 social extensions (notifications, jam state transactions, blocking)

create table if not exists public.notifications (
  id           uuid primary key default gen_random_uuid(),
  profile_id   uuid not null references public.profiles (id) on delete cascade,
  actor_id     uuid references public.profiles (id) on delete cascade,
  kind         text not null check (kind in ('friend_request', 'request_accepted', 'suggestion', 'jam_invite')),
  reference_id text,
  track_id     uuid references public.tracks (id) on delete set null,
  read_at      timestamptz,
  created_at   timestamptz not null default now()
);

create index if not exists notifications_profile_created_idx on public.notifications (profile_id, created_at desc);

alter table public.notifications enable row level security;

drop policy if exists notifications_select_own on public.notifications;
create policy notifications_select_own on public.notifications for select to authenticated
  using (profile_id = (select public.uid()));

drop policy if exists notifications_update_own on public.notifications;
create policy notifications_update_own on public.notifications for update to authenticated
  using (profile_id = (select public.uid())) with check (profile_id = (select public.uid()));

revoke insert, update, delete on public.notifications from anon, authenticated;
grant update (read_at) on public.notifications to authenticated;

-- Add notifications to supabase_realtime publication
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications'
    ) then
      alter publication supabase_realtime add table public.notifications;
    end if;
  end if;
end $$;

-- Helper to check if two profiles have a block between them
create or replace function public.is_blocked(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'blocked'
      and ((f.requester_id = p_a and f.addressee_id = p_b) or (f.requester_id = p_b and f.addressee_id = p_a))
  );
$$;

-- Leave jam function: advances host if host leaves, or ends jam if last member leaves
create or replace function public.leave_jam(p_jam uuid, p_profile uuid)
returns public.jams
language plpgsql security definer set search_path = public
as $$
declare
  v_jam public.jams;
  v_new_host uuid;
  v_active_count int;
begin
  select * into v_jam from public.jams where id = p_jam for update;
  if v_jam.id is null then raise exception 'jam not found' using errcode = 'P0002'; end if;

  update public.jam_members set left_at = now()
  where jam_id = p_jam and profile_id = p_profile and left_at is null;

  select count(*) into v_active_count from public.jam_members
  where jam_id = p_jam and left_at is null;

  if v_active_count = 0 then
    update public.jams set ended_at = now(), is_playing = false, version = version + 1, updated_at = now()
    where id = p_jam
    returning * into v_jam;
  elsif v_jam.host_id = p_profile then
    select profile_id into v_new_host from public.jam_members
    where jam_id = p_jam and left_at is null
    order by joined_at asc limit 1;

    update public.jams set host_id = v_new_host, version = version + 1, updated_at = now()
    where id = p_jam
    returning * into v_jam;
  end if;

  return v_jam;
end;
$$;

-- End jam function (host only)
create or replace function public.end_jam(p_jam uuid, p_host uuid)
returns public.jams
language plpgsql security definer set search_path = public
as $$
declare
  v_jam public.jams;
begin
  select * into v_jam from public.jams where id = p_jam and host_id = p_host for update;
  if v_jam.id is null then raise exception 'jam not found or not host' using errcode = 'P0002'; end if;

  update public.jams set ended_at = now(), is_playing = false, version = version + 1, updated_at = now()
  where id = p_jam
  returning * into v_jam;

  return v_jam;
end;
$$;

-- Update jam state function with version guard
create or replace function public.update_jam_state(
  p_jam uuid,
  p_caller uuid,
  p_track uuid,
  p_position int,
  p_playing boolean,
  p_expected_version int
)
returns public.jams
language plpgsql security definer set search_path = public
as $$
declare
  v_jam public.jams;
begin
  select * into v_jam from public.jams where id = p_jam for update;
  if v_jam.id is null or v_jam.ended_at is not null then
    raise exception 'jam not found or ended' using errcode = 'P0002';
  end if;

  -- Verify control permissions: host or everyone mode with active membership
  if v_jam.host_id <> p_caller then
    if v_jam.controls <> 'everyone' or not exists (
      select 1 from public.jam_members where jam_id = p_jam and profile_id = p_caller and left_at is null
    ) then
      raise exception 'not authorized to control playback' using errcode = '42501';
    end if;
  end if;

  if v_jam.version <> p_expected_version then
    raise exception 'version conflict' using errcode = '40001';
  end if;

  update public.jams
  set track_id = coalesce(p_track, track_id),
      position_ms = greatest(0, p_position),
      is_playing = p_playing,
      version = version + 1,
      updated_at = now()
  where id = p_jam and version = p_expected_version
  returning * into v_jam;

  return v_jam;
end;
$$;

-- Advance jam queue: pops next song from queue and advances jam
create or replace function public.advance_jam_queue(
  p_jam uuid,
  p_caller uuid,
  p_expected_version int
)
returns public.jams
language plpgsql security definer set search_path = public
as $$
declare
  v_jam public.jams;
  v_next_track uuid;
  v_queue_id uuid;
begin
  select * into v_jam from public.jams where id = p_jam for update;
  if v_jam.id is null or v_jam.ended_at is not null then
    raise exception 'jam not found or ended' using errcode = 'P0002';
  end if;

  if v_jam.host_id <> p_caller then
    if v_jam.controls <> 'everyone' or not exists (
      select 1 from public.jam_members where jam_id = p_jam and profile_id = p_caller and left_at is null
    ) then
      raise exception 'not authorized to control playback' using errcode = '42501';
    end if;
  end if;

  if v_jam.version <> p_expected_version then
    raise exception 'version conflict' using errcode = '40001';
  end if;

  select id, track_id into v_queue_id, v_next_track from public.jam_queue
  where jam_id = p_jam
  order by position asc
  limit 1
  for update;

  if v_queue_id is not null then
    delete from public.jam_queue where id = v_queue_id;
    update public.jams
    set track_id = v_next_track,
        position_ms = 0,
        is_playing = true,
        version = version + 1,
        updated_at = now()
    where id = p_jam and version = p_expected_version
    returning * into v_jam;
  else
    update public.jams
    set is_playing = false,
        version = version + 1,
        updated_at = now()
    where id = p_jam and version = p_expected_version
    returning * into v_jam;
  end if;

  return v_jam;
end;
$$;

-- Grants
do $$
declare
  f text;
begin
  foreach f in array array[
    'is_blocked(uuid,uuid)', 'leave_jam(uuid,uuid)', 'end_jam(uuid,uuid)',
    'update_jam_state(uuid,uuid,uuid,int,boolean,int)', 'advance_jam_queue(uuid,uuid,int)'
  ] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
end $$;
grant execute on function public.is_blocked(uuid, uuid) to authenticated;
grant execute on function public.leave_jam(uuid, uuid) to authenticated;
grant execute on function public.end_jam(uuid, uuid) to authenticated;
grant execute on function public.update_jam_state(uuid, uuid, uuid, int, boolean, int) to authenticated;
grant execute on function public.advance_jam_queue(uuid, uuid, int) to authenticated;

-- ============================================================================
-- Source: 0016_join_jam_for_profile.sql
-- ============================================================================
-- API requests are authenticated with Clerk and use the Supabase service-role client.
-- Pass the verified profile explicitly instead of relying on auth.uid(), which is null
-- for service-role requests.
create or replace function public.join_jam_for_profile(p_code text, p_profile uuid)
returns public.jams
language plpgsql security definer set search_path = public
as $$
declare
  v_jam public.jams;
begin
  if p_profile is null then
    raise exception 'profile is required' using errcode = '22023';
  end if;

  select * into v_jam
  from public.jams
  where code = upper(btrim(p_code))
  for update;

  if v_jam.id is null then
    raise exception 'jam not found' using errcode = 'P0002';
  end if;
  if v_jam.ended_at is not null then
    raise exception 'jam ended' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.jam_members
    where jam_id = v_jam.id and profile_id = p_profile and left_at is null
  ) and (
    select count(*) from public.jam_members
    where jam_id = v_jam.id and left_at is null
  ) >= 8 then
    raise exception 'jam is full' using errcode = 'P0001';
  end if;

  insert into public.jam_members (jam_id, profile_id)
  values (v_jam.id, p_profile)
  on conflict (jam_id, profile_id) do update
    set left_at = null,
        joined_at = case
          when public.jam_members.left_at is null then public.jam_members.joined_at
          else now()
        end;

  return v_jam;
end;
$$;

revoke all on function public.join_jam_for_profile(text, uuid) from public, anon, authenticated;
grant execute on function public.join_jam_for_profile(text, uuid) to service_role;

-- ============================================================================
-- Source: 0017_phase6_ai.sql
-- ============================================================================
-- Phase 6: atomically consume an assistant message from the caller's UTC daily allowance.
create or replace function public.consume_ai_message(p_profile uuid, p_limit int)
returns boolean
language plpgsql security definer set search_path = public
as $$
declare
  v_count int;
begin
  insert into public.usage_daily (profile_id, day, ai_count)
  values (p_profile, current_date, 1)
  on conflict (profile_id, day) do update
    set ai_count = public.usage_daily.ai_count + 1
    where public.usage_daily.ai_count < greatest(p_limit, 1)
  returning ai_count into v_count;
  return found;
end
$$;

revoke all on function public.consume_ai_message(uuid, int) from public, anon, authenticated;
grant execute on function public.consume_ai_message(uuid, int) to service_role;

-- Marketing queue: claim jobs under one advisory lock so overlapping cron requests share the same budget.
alter table public.email_jobs add column if not exists started_at timestamptz;
alter table public.email_jobs drop constraint if exists email_jobs_state_check;
alter table public.email_jobs add constraint email_jobs_state_check
  check (state in ('queued', 'sending', 'sent', 'failed', 'cancelled'));

create or replace function public.claim_marketing_jobs(p_limit int)
returns table (id uuid, profile_id uuid, campaign_id uuid)
language plpgsql security definer set search_path = public
as $$
declare
  v_total_sent int;
  v_marketing_sent int;
  v_total_sending int;
  v_marketing_sending int;
  v_capacity int;
begin
  perform pg_advisory_xact_lock(hashtext('geet:marketing-budget:' || current_date::text));

  select count(*) into v_total_sent from public.email_log
    where status = 'sent' and created_at >= date_trunc('day', now());
  select count(*) into v_marketing_sent from public.email_log l
    join public.email_jobs j on j.id = l.job_id
    where l.status = 'sent' and j.kind = 'marketing' and l.created_at >= date_trunc('day', now());
  select count(*) into v_total_sending from public.email_jobs
    where state = 'sending' and started_at >= date_trunc('day', now());
  select count(*) into v_marketing_sending from public.email_jobs
    where kind = 'marketing' and state = 'sending' and started_at >= date_trunc('day', now());

  v_capacity := least(
    greatest(p_limit - v_marketing_sent - v_marketing_sending, 0),
    greatest(80 - v_total_sent - v_total_sending, 0)
  );
  if v_capacity < 1 then return; end if;

  return query
  with candidates as (
    select j.id from public.email_jobs j
      join public.email_campaigns c on c.id = j.campaign_id
      where j.kind = 'marketing'
        and j.profile_id is not null
        and j.send_after <= now()
        and j.attempts < 3
        and j.state in ('queued', 'failed')
        and c.status in ('scheduled', 'sending')
      order by j.send_after, j.created_at
      for update of j skip locked
      limit v_capacity
  ), claimed as (
    update public.email_jobs j
      set state = 'sending', started_at = now()
      from candidates c where j.id = c.id
      returning j.id, j.profile_id, j.campaign_id
  )
  select claimed.id, claimed.profile_id, claimed.campaign_id from claimed;
end
$$;

revoke all on function public.claim_marketing_jobs(int) from public, anon, authenticated;
grant execute on function public.claim_marketing_jobs(int) to service_role;

create or replace function public.queue_marketing_campaign(p_campaign uuid, p_language text)
returns int
language plpgsql security definer set search_path = public
as $$
declare
  v_count int;
begin
  insert into public.email_jobs (kind, priority, profile_id, template, data, send_after, campaign_id, idempotency_key)
  select 'marketing', 10, p.id, c.template, c.content,
         coalesce(c.scheduled_for, now()), c.id, c.id::text || ':' || p.id::text
  from public.email_campaigns c
  join public.profiles p on p.email_news = true and (p_language is null or p.language = p_language)
  where c.id = p_campaign
    and not exists (select 1 from public.email_suppressions s where s.profile_id = p.id)
  on conflict (idempotency_key) do nothing;
  get diagnostics v_count = row_count;
  return v_count;
end
$$;

revoke all on function public.queue_marketing_campaign(uuid, text) from public, anon, authenticated;
grant execute on function public.queue_marketing_campaign(uuid, text) to service_role;
