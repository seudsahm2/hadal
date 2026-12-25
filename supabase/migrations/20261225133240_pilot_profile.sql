-- The pilot profile (P07.4). Everything in it is worked out from the races the
-- host saved, so there is nothing new to store, keep in step or forge.
-- Row security limits every read to the pilot who asks. Showing a profile to
-- others needs visibility controls first and is not part of this.
--
-- Rollback: drop function public.pilot_profile(integer);
begin;
set local lock_timeout = '5s';

-- p_rules: the rules of the app that asks. Times under other rules do not
-- compare, so they are left out of the best time.
create function public.pilot_profile(p_rules integer) returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with mine as (
    -- A cancelled race is not a race flown.
    select s.*, r.mode, r.laps, r.rules, r.recorded_at
    from public.race_seats s join public.races r on r.id = s.race_id
    where s.pilot_id = (select auth.uid()) and r.outcome = 'finished'
  ), rated as (
    select c.race_id, c.races, c.rating_before, c.rating_after, m.place
    from public.rating_changes c join mine m on m.race_id = c.race_id
    where c.pilot_id = (select auth.uid())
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
    'ship', (select f.ship from mine f group by f.ship
      order by count(*) desc, max(f.recorded_at) desc, f.ship limit 1),
    -- Null before the first ranked race.
    'rating', (select jsonb_build_object('now', round(p.rating), 'races', p.races,
        -- Null until the placement races are over. They give no rank.
        'peak', (select round(max(o.rating_after)) from rated o where o.races >= 5),
        'streak', p.races - (select coalesce(max(o.races), 0) from rated o
          where o.place is distinct from 1))
      from public.pilot_ratings p
      where p.pilot_id = (select auth.uid()) and p.races > 0),
    'recent', (select coalesce(jsonb_agg(jsonb_build_object(
        'mode', n.mode, 'ship', n.ship, 'status', n.status, 'place', n.place,
        'time', n.finish_seconds, 'at', n.recorded_at,
        'points', (select round(o.rating_after) - round(o.rating_before)
          from rated o where o.race_id = n.race_id))
        order by n.recorded_at desc, n.race_id), '[]')
      from (select * from mine order by recorded_at desc, race_id limit 5) n))
  from mine
$$;
revoke execute on function public.pilot_profile(integer)
  from public, anon, authenticated, service_role;
grant execute on function public.pilot_profile(integer) to authenticated;
commit;
