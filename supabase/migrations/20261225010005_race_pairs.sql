-- Pilots who meet again and again in public races while the same one always
-- wins. A hint for whoever looks after the game, never a punishment: with few
-- players online, two honest pilots also meet often. Private races never count,
-- because nothing public depends on them.
--
-- Rollback: drop function public.race_pairs(integer, integer);
begin;
set local lock_timeout = '5s';

create function public.race_pairs(p_days integer default 14, p_least integer default 6)
returns table (winner uuid, loser uuid, races bigint, wins bigint, quits bigint,
  duels bigint, share numeric, last_met timestamptz)
language sql stable security invoker set search_path = ''
as $$
  with seats as (
    select s.race_id, s.pilot_id, s.place, s.status, r.recorded_at,
      count(*) over (partition by s.race_id) as grid
    from public.race_seats s join public.races r on r.id = s.race_id
    where r.mode = 'quick' and r.outcome = 'finished'
      and r.recorded_at > now() - make_interval(days => p_days)
  ), raced as (
    select pilot_id, count(*) as total from seats group by pilot_id
  ), pairs as (
    -- Both directions, so that the winner can be on either side.
    select a.pilot_id as winner, b.pilot_id as loser, count(*) as races,
      count(*) filter (where a.place < coalesce(b.place, 7)) as wins,
      count(*) filter (where b.status = 'forfeit') as quits,
      count(*) filter (where a.grid = 2) as duels,
      max(a.recorded_at) as last_met
    from seats a join seats b on b.race_id = a.race_id and b.pilot_id <> a.pilot_id
    group by a.pilot_id, b.pilot_id
  )
  -- The part of the winner's public races that were against this one pilot.
  select p.winner, p.loser, p.races, p.wins, p.quits, p.duels,
    round(p.races::numeric / w.total, 2), p.last_met
  from pairs p join raced w on w.pilot_id = p.winner
  where p.races >= p_least and p.wins >= .8 * p.races
  order by p.quits desc, p.races desc, p.winner
$$;
revoke execute on function public.race_pairs(integer, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.race_pairs(integer, integer) to service_role;
commit;
