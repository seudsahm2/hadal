-- Pilots side by side (P07.5). The own profile and the comparison take their
-- numbers from one function, so they cannot disagree.
--
-- pilot_cards goes. No app ever called it, it would show hidden pilots, and
-- compare_pilots does its work.
--
-- Rollback: run pilot_profile from 20261225133240 with "or replace" and
--   "security invoker", and pilot_cards with its grants from 20261224155115.
--   Then drop function public.compare_pilots(text, integer);
--   drop function public.pilot_stats(uuid, integer, boolean);
begin;
set local lock_timeout = '5s';

drop function public.pilot_cards(text[]);

-- Only for the two functions below, because it answers for any pilot.
-- p_friends: whether races with friends count, as they do in the own profile.
-- Others see the numbers of the leaderboards, where they do not.
create function public.pilot_stats(p_pilot uuid, p_rules integer, p_friends boolean)
returns jsonb language sql stable set search_path = ''
as $$
  with flown as (
    -- A cancelled race is not a race flown.
    select s.*, r.laps, r.rules, r.recorded_at
    from public.race_seats s join public.races r on r.id = s.race_id
    where s.pilot_id = p_pilot and r.outcome = 'finished'
      and (p_friends or r.mode in ('quick', 'ranked'))
  ), rated as (
    select c.races, c.rating_after, f.place
    from public.rating_changes c join flown f on f.race_id = c.race_id
    where c.pilot_id = p_pilot
  ), ranked as (
    -- As on the leaderboard of points.
    select p.pilot_id, round(p.rating) as points
    from public.pilot_ratings p
    join public.battle_names n on n.pilot_id = p.pilot_id and n.listed
    where p.races >= 5
  )
  select jsonb_build_object(
    'races', count(*),
    'finished', count(*) filter (where status = 'finished'),
    'wins', count(*) filter (where place = 1),
    'best', min(finish_seconds) filter (where laps = 1 and rules = p_rules),
    'passes', coalesce(sum(passes), 0),
    'hits', coalesce(sum(hits), 0),
    'taken', coalesce(sum(taken), 0),
    'breaches', coalesce(sum(breaches), 0),
    'escapes', coalesce(sum(escapes), 0),
    -- The ship flown most. Of two equal ones, the one flown last.
    'ship', (select f.ship from flown f group by f.ship
      order by count(*) desc, max(f.recorded_at) desc, f.ship limit 1),
    -- Null before the first ranked race.
    'rating', (select jsonb_build_object('now', round(p.rating), 'races', p.races,
        -- Null until the placement races are over. They give no rank.
        'peak', (select round(max(o.rating_after)) from rated o where o.races >= 5),
        'streak', p.races - (select coalesce(max(o.races), 0) from rated o
          where o.place is distinct from 1))
      from public.pilot_ratings p where p.pilot_id = p_pilot and p.races > 0),
    -- Null for a pilot without a rank or hidden.
    'world', (select jsonb_build_object(
        'place', 1 + (select count(*) from ranked o where o.points > w.points),
        'of', (select count(*) from ranked))
      from ranked w where w.pilot_id = p_pilot))
  from flown
$$;

create or replace function public.pilot_profile(p_rules integer) returns jsonb
language sql stable security definer set search_path = ''
as $$
  select public.pilot_stats((select auth.uid()), p_rules, true) || jsonb_build_object(
    'recent', (select coalesce(jsonb_agg(jsonb_build_object(
        'mode', n.mode, 'ship', n.ship, 'status', n.status, 'place', n.place,
        'time', n.finish_seconds, 'at', n.recorded_at,
        'points', (select round(c.rating_after) - round(c.rating_before)
          from public.rating_changes c
          where c.race_id = n.race_id and c.pilot_id = n.pilot_id))
        order by n.recorded_at desc, n.race_id), '[]')
      from (select s.*, r.mode, r.recorded_at
        from public.race_seats s join public.races r on r.id = s.race_id
        where s.pilot_id = (select auth.uid()) and r.outcome = 'finished'
        order by r.recorded_at desc, s.race_id limit 5) n))
$$;

-- Null for a pilot who is hidden, renamed or gone. The app cannot tell which,
-- so hiding does not give itself away.
create function public.compare_pilots(p_name text, p_rules integer) returns jsonb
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
    and n.listed and n.pilot_id <> v_me;
  if v_them is null then return null; end if;
  return jsonb_build_object(
    'me', public.pilot_stats(v_me, p_rules, false) || jsonb_build_object('name',
      (select n.display_name from public.battle_names n where n.pilot_id = v_me)),
    'them', public.pilot_stats(v_them, p_rules, false) || jsonb_build_object('name', v_name),
    -- Races of both, with friends too. Who did not finish was behind.
    'together', (select jsonb_build_object('races', count(*),
        'me', count(*) filter (where coalesce(a.place, 7) < coalesce(b.place, 7)),
        'them', count(*) filter (where coalesce(b.place, 7) < coalesce(a.place, 7)))
      from public.race_seats a
      join public.race_seats b on b.race_id = a.race_id and b.pilot_id = v_them
      join public.races r on r.id = a.race_id and r.outcome = 'finished'
      where a.pilot_id = v_me));
end;
$$;

revoke execute on function public.pilot_stats(uuid, integer, boolean),
  public.compare_pilots(text, integer) from public, anon, authenticated, service_role;
grant execute on function public.compare_pilots(text, integer) to authenticated;
commit;
