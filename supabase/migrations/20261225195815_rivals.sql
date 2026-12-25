-- Favourite rivals (P08.2). A pilot marks others, sees who was ahead how often,
-- and is told when one of them beats their best time. Nobody learns that they
-- were marked. Friends are not needed for it.
--
-- Rollback loses the marks. Run friend_home and compare_pilots from
-- 20261225163657 with "or replace", then:
--   drop function public.my_rivals(integer), public.see_rivals(timestamptz),
--     public.mark_rival(text, boolean), public.rivals_of(uuid),
--     public.races_together(uuid, uuid), public.lap_times(uuid, integer);
--   drop table public.pilot_rivals;
begin;
set local lock_timeout = '5s';

create table public.pilot_rivals (
  pilot_id uuid not null references auth.users(id) on delete cascade,
  rival_id uuid not null references auth.users(id) on delete cascade,
  -- What happened before is no news.
  seen_at timestamptz not null default now(),
  primary key (pilot_id, rival_id),
  check (pilot_id <> rival_id)
);
create index pilot_rivals_rival on public.pilot_rivals (rival_id);
alter table public.pilot_rivals enable row level security;
revoke all on public.pilot_rivals from public, anon, authenticated, service_role;

-- A blocked pilot is no rival, until they are not blocked any more.
create function public.rivals_of(p_pilot uuid) returns setof public.pilot_rivals
language sql stable set search_path = ''
as $$
  select r.* from public.pilot_rivals r
  where r.pilot_id = p_pilot and not exists (select 1 from public.pilot_blocks b
    where b.pilot_id = p_pilot and b.blocked_id = r.rival_id)
$$;

-- Races of both, with friends too. Who did not finish was behind.
create function public.races_together(p_me uuid, p_them uuid) returns jsonb
language sql stable set search_path = ''
as $$
  select jsonb_build_object('races', count(*),
    'me', count(*) filter (where coalesce(a.place, 7) < coalesce(b.place, 7)),
    'them', count(*) filter (where coalesce(b.place, 7) < coalesce(a.place, 7)))
  from public.race_seats a
  join public.race_seats b on b.race_id = a.race_id and b.pilot_id = p_them
  join public.races r on r.id = a.race_id and r.outcome = 'finished'
  where a.pilot_id = p_me
$$;

-- The times that count on the leaderboards, as the app shows them.
create function public.lap_times(p_pilot uuid, p_rules integer)
returns table (seconds numeric, flown_at timestamptz)
language sql stable set search_path = ''
as $$
  select round(s.finish_seconds::numeric, 2), r.recorded_at
  from public.race_seats s join public.races r on r.id = s.race_id
  where s.pilot_id = p_pilot and s.status = 'finished' and r.outcome = 'finished'
    and r.mode in ('quick', 'ranked') and r.laps = 1 and r.rules = p_rules
$$;

-- 'beaten' is the best time of a rival who got under the best time of this pilot
-- since they last looked. Null for one who was there already or before this
-- pilot had a time, and for a hidden pilot who is no friend, because hidden
-- pilots show no times.
create function public.my_rivals(p_rules integer) returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_best numeric;
  v_first timestamptz;
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  select min(t.seconds), min(t.flown_at) into v_best, v_first
  from public.lap_times(v_me, p_rules) t;
  return jsonb_build_object('at', now(), 'rivals', (
    select coalesce(jsonb_agg(jsonb_build_object('name', n.display_name, 'beaten', b.beaten)
      || public.races_together(v_me, r.rival_id)
      order by b.beaten is null, n.display_name), '[]')
    from public.rivals_of(v_me) r
    join public.battle_names n on n.pilot_id = r.rival_id
    cross join lateral (
      select case when min(t.flown_at) > r.seen_at and min(t.flown_at) >= v_first
        then min(t.seconds) end as beaten
      from public.lap_times(r.rival_id, p_rules) t
      where t.seconds < v_best and (n.listed or exists (select 1 from public.friendships f
        where f.low = least(v_me, r.rival_id) and f.high = greatest(v_me, r.rival_id)
          and f.state = 'friends'))) b));
end;
$$;

-- p_at comes from my_rivals, so what happened meanwhile is still told.
create function public.see_rivals(p_at timestamptz) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  update public.pilot_rivals r set seen_at = least(p_at, now())
  where r.pilot_id = auth.uid() and r.seen_at < least(p_at, now());
end;
$$;

-- 'marked', 'gone' when taken back, or why not: 'unknown', 'self', 'blocked',
-- 'full'.
create function public.mark_rival(p_name text, p_yes boolean) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid := public.pilot_named(p_name);
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if v_them is null then return 'unknown'; end if;
  if v_them = v_me then return 'self'; end if;
  if not p_yes then
    delete from public.pilot_rivals r where r.pilot_id = v_me and r.rival_id = v_them;
    return 'gone';
  end if;
  if exists (select 1 from public.pilot_blocks b
    where b.pilot_id = v_me and b.blocked_id = v_them) then return 'blocked'; end if;
  -- One at a time for each pilot, so that nobody slips past the limit.
  perform pg_advisory_xact_lock(hashtextextended(v_me::text, 2));
  if (select count(*) from public.rivals_of(v_me) r where r.rival_id <> v_them) >= 20 then
    return 'full';
  end if;
  insert into public.pilot_rivals values (v_me, v_them) on conflict do nothing;
  return 'marked';
end;
$$;

-- As in 20261225163657, with the names of the rivals.
create or replace function public.friend_home(p_racing boolean default false) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  insert into public.pilot_presence values (v_me, now(), p_racing)
  on conflict (pilot_id) do update set seen_at = excluded.seen_at, racing = excluded.racing;
  return (with near as (
    select case when f.low = v_me then f.high else f.low end as id,
      f.state, f.asked_by = v_me as mine
    from public.friendships f where v_me in (f.low, f.high)
  ), named as (
    select x.*, n.display_name as name
    from near x join public.battle_names n on n.pilot_id = x.id
  )
  select jsonb_build_object(
    -- Friends are found by name, so a pilot needs one.
    'named', exists (select 1 from public.battle_names n where n.pilot_id = v_me),
    'friends', (select coalesce(jsonb_agg(jsonb_build_object('name', x.name,
        'now', x.now, 'points', x.points) order by x.now = 'away', x.name), '[]')
      from (select f.name, round(r.rating) as points,
          case when p.racing and p.seen_at > now() - interval '5 minutes' then 'racing'
            when p.seen_at > now() - interval '40 seconds' then 'here'
            else 'away' end as now
        from named f
        left join public.pilot_presence p on p.pilot_id = f.id
        left join public.pilot_ratings r on r.pilot_id = f.id and r.races >= 5
        where f.state = 'friends') x),
    'asking', (select coalesce(jsonb_agg(f.name order by f.name), '[]')
      from named f where f.state = 'asked' and not f.mine),
    'waiting', (select coalesce(jsonb_agg(f.name order by f.name), '[]')
      from named f where f.state in ('asked', 'declined') and f.mine),
    'blocked', (select coalesce(jsonb_agg(n.display_name order by n.display_name), '[]')
      from public.pilot_blocks b join public.battle_names n on n.pilot_id = b.blocked_id
      where b.pilot_id = v_me),
    'rivals', (select coalesce(jsonb_agg(n.display_name order by n.display_name), '[]')
      from public.rivals_of(v_me) r join public.battle_names n on n.pilot_id = r.rival_id),
    -- A room keeps a place for five minutes, so an older invite leads nowhere.
    'invites', (select coalesce(jsonb_agg(jsonb_build_object('name', f.name, 'code', i.code)
        order by i.sent_at desc), '[]')
      from public.race_invites i join named f on f.id = i.from_id and f.state = 'friends'
      where i.to_id = v_me and not i.dismissed and i.sent_at > now() - interval '5 minutes'),
    -- Who flew in the last races and is not on the page yet.
    'recent', (select coalesce(jsonb_agg(x.name order by x.last desc, x.name), '[]')
      from (select n.display_name as name, max(m.recorded_at) as last
        from (select r.id, r.recorded_at from public.race_seats s
          join public.races r on r.id = s.race_id
          where s.pilot_id = v_me and r.outcome = 'finished'
          order by r.recorded_at desc limit 20) m
        join public.race_seats o on o.race_id = m.id and o.pilot_id <> v_me
        join public.battle_names n on n.pilot_id = o.pilot_id and n.listed
        where not exists (select 1 from near x where x.id = o.pilot_id
            and (x.state <> 'closed' and (x.mine or x.state <> 'declined')))
          and not exists (select 1 from public.pilot_blocks b
            where b.pilot_id = v_me and b.blocked_id = o.pilot_id)
        group by n.display_name order by max(m.recorded_at) desc, n.display_name limit 6) x)));
end;
$$;

-- As in 20261225163657.
create or replace function public.compare_pilots(p_name text, p_rules integer) returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid;
  v_name text;
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  select n.pilot_id, n.display_name into v_them, v_name from public.battle_names n
  where upper(normalize(n.display_name, NFKC)) = upper(normalize(p_name, NFKC))
    and n.pilot_id <> v_me and (n.listed or exists (select 1 from public.friendships f
      where f.low = least(v_me, n.pilot_id) and f.high = greatest(v_me, n.pilot_id)
        and f.state = 'friends'));
  if v_them is null then return null; end if;
  return jsonb_build_object(
    'me', public.pilot_stats(v_me, p_rules, false) || jsonb_build_object('name',
      (select n.display_name from public.battle_names n where n.pilot_id = v_me)),
    'them', public.pilot_stats(v_them, p_rules, false) || jsonb_build_object('name', v_name),
    'together', public.races_together(v_me, v_them));
end;
$$;

revoke execute on function public.rivals_of(uuid), public.races_together(uuid, uuid),
  public.lap_times(uuid, integer), public.my_rivals(integer), public.see_rivals(timestamptz),
  public.mark_rival(text, boolean) from public, anon, authenticated, service_role;
grant execute on function public.my_rivals(integer), public.see_rivals(timestamptz),
  public.mark_rival(text, boolean) to authenticated;
commit;
