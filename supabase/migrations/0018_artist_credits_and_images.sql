-- Keep display credits intact while indexing each credited artist separately.
alter table public.tracks add column if not exists artist_keys text[] not null default '{}';

create or replace function public.tracks_derive() returns trigger
language plpgsql set search_path = public
as $$
begin
  new.artist_key := lower(btrim(normalize(new.artist, NFKC)));
  new.artist_keys := array(
    select distinct lower(btrim(normalize(credit, NFKC)))
    from unnest(string_to_array(new.artist, ',')) as credit
    where btrim(credit) <> ''
    order by lower(btrim(normalize(credit, NFKC)))
  );
  new.search_text := lower(normalize(concat_ws(' ', new.title, new.artist, new.album, new.translit), NFKC));
  return new;
end
$$;
update public.tracks set artist = artist;
create index if not exists tracks_artist_keys_gin on public.tracks using gin (artist_keys);

create or replace function public.top_artists(p_languages text[], p_limit int)
returns table (artist text, artist_key text, plays bigint)
language sql stable security definer set search_path = public
as $$
  select min(display.name) as artist, credit.key as artist_key, sum(t.plays)::bigint as plays
  from public.tracks t
  cross join lateral unnest(t.artist_keys) as credit(key)
  cross join lateral (select (select btrim(part) from unnest(string_to_array(t.artist, ',')) with ordinality as parts(part, n)
    where lower(btrim(normalize(part, NFKC))) = credit.key order by n limit 1) as name) display
  where t.status = 'ready' and credit.key <> ''
    and (p_languages is null or t.language = any (p_languages))
  group by credit.key
  order by sum(t.plays) desc, credit.key
  limit least(greatest(p_limit, 1), 50)
$$;
revoke all on function public.top_artists(text[], int) from public, anon, authenticated;
grant execute on function public.top_artists(text[], int) to service_role;

create table if not exists public.artist_images (
  artist_key text primary key,
  image_path text not null,
  version bigint not null default 1,
  updated_at timestamptz not null default now()
);
alter table public.artist_images enable row level security;
revoke all on public.artist_images from public, anon, authenticated;
grant select, insert, update, delete on public.artist_images to service_role;
