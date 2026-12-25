-- Ranks (P07.2). The rank itself follows from the rating, see pilot_rank.dart.
-- The summary of a ranked race now also says how far this pilot had ever come
-- before it, and how many ranked races in a row they have won with it. Both are
-- worked out from the saved changes, so nothing new can be wrong or forged.
--
-- Rollback: run race_summary from 20261225082633_ratings.sql again. An app
-- without these two fields shows no promotion and no streak.
begin;
set local lock_timeout = '5s';

create or replace function public.race_summary(p_race uuid) returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with mine as (
    select s.race_id, s.status, s.place, s.finish_seconds, r.outcome, r.laps, r.rules
    from public.race_seats s join public.races r on r.id = s.race_id
    where s.pilot_id = (select auth.uid())
  ), rated as (
    select c.race_id, c.races, c.rating_before, c.rating_after, m.place
    from public.rating_changes c join mine m on m.race_id = c.race_id
    where c.pilot_id = (select auth.uid())
  )
  select jsonb_build_object(
    'status', m.status,
    'lumen', (select coalesce(sum(l.lumen), 0) from public.reward_ledger l
      where l.pilot_id = (select auth.uid()) and l.race_id = m.race_id),
    'balance', (select coalesce(sum(l.lumen), 0) from public.reward_ledger l
      where l.pilot_id = (select auth.uid())),
    'best', (select min(o.finish_seconds) from mine o
      where o.race_id <> m.race_id and o.laps = m.laps and o.rules = m.rules),
    'races', (select count(*) from mine o where o.outcome = 'finished'),
    'wins', (select count(*) from mine o where o.place = 1),
    -- Null unless this race was ranked.
    'rating', (select jsonb_build_object('before', round(c.rating_before),
        'after', round(c.rating_after), 'races', c.races,
        -- Null until the placement races are over. They give no rank.
        'peak', (select round(max(o.rating_after)) from rated o
          where o.races >= 5 and o.races < c.races),
        'streak', c.races - (select coalesce(max(o.races), 0) from rated o
          where o.races <= c.races and o.place is distinct from 1))
      from rated c where c.race_id = m.race_id))
  from mine m where m.race_id = p_race
$$;
commit;
