-- Skill rating from ranked races (P07.1). tools/rating_sim.py shows why these
-- rules and numbers were chosen.
--
-- The rules follow Glicko. A pilot has a rating and an uncertainty that shrinks
-- with every race. Each pair of pilots in a race counts like one game:
--   * the better place wins, equal places share, and everyone who did not
--     finish shares the last place, whatever the reason,
--   * a game against an opponent with few ranked races counts less, so fresh
--     accounts are worth little to a cheater,
--   * from the fourth race of the same two pilots within a day, each counts
--     half as much as the one before,
--   * with more pilots there are more games, so each is scaled down by the
--     square root of the number of opponents.
-- Private and quick races never change a rating, nor does a void race.
--
-- Rollback loses the ratings. They can be worked out again from the races:
--   run record_race and race_summary from 20261224194559 and race_pairs from
--   20261225010005 with "or replace", then
--   drop function public.rate_race(uuid);
--   drop table public.rating_changes, public.pilot_ratings;
--   Ranked races must be removed before the old check on races.mode returns.
begin;
set local lock_timeout = '5s';

alter table public.races drop constraint races_mode_check,
  add constraint races_mode_check check (mode in ('quick', 'private', 'ranked'));

create table public.pilot_ratings (
  pilot_id uuid primary key references auth.users(id) on delete cascade,
  rating double precision not null default 1000,
  deviation double precision not null default 250 check (deviation between 60 and 250),
  races integer not null default 0 check (races >= 0),
  updated_at timestamptz not null default now()
);

-- One row for each rated seat, never edited. A change can be explained and
-- checked long after the race.
create table public.rating_changes (
  race_id uuid not null references public.races(id) on delete restrict,
  pilot_id uuid not null references auth.users(id) on delete cascade,
  rating_before double precision not null,
  rating_after double precision not null,
  deviation_after double precision not null,
  races integer not null,
  primary key (race_id, pilot_id)
);
create index rating_changes_pilot on public.rating_changes (pilot_id);

alter table public.pilot_ratings enable row level security;
alter table public.rating_changes enable row level security;
-- rate_race is the only writer.
revoke all on public.pilot_ratings, public.rating_changes
  from public, anon, authenticated, service_role;
grant select on public.pilot_ratings, public.rating_changes to authenticated, service_role;
create policy read_own_rating on public.pilot_ratings for select to authenticated
  using (pilot_id = (select auth.uid()));
create policy read_own_changes on public.rating_changes for select to authenticated
  using (pilot_id = (select auth.uid()));

create function public.rate_race(p_race_id uuid) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  c_q constant double precision := ln(10) / 400;
begin
  insert into public.pilot_ratings (pilot_id)
  select pilot_id from public.race_seats
  where race_id = p_race_id and pilot_id is not null order by pilot_id
  on conflict do nothing;
  -- Two races of one pilot saved at the same moment wait for each other here,
  -- always in the same order.
  perform 1 from public.pilot_ratings where pilot_id in (
    select pilot_id from public.race_seats where race_id = p_race_id)
  order by pilot_id for update;

  with seats as (
    select s.pilot_id, coalesce(s.place, 7) as place, p.rating, p.races,
      -- Skill is less certain after a break, fully open again after a year.
      least(250, sqrt(p.deviation ^ 2 + (250 ^ 2 - 60 ^ 2) / 52
        * extract(epoch from now() - p.updated_at) / 604800)) as deviation
    from public.race_seats s join public.pilot_ratings p using (pilot_id)
    where s.race_id = p_race_id
  ), games as (
    select a.pilot_id,
      case when a.place < b.place then 1 when a.place = b.place then .5 else 0 end as score,
      g.g, 1 / (1 + 10 ^ (g.g * (b.rating - a.rating) / 400)) as expected,
      least(1, (b.races + 1) / 5.0)
        * .5 ^ greatest(0, met.races - 2)
        / sqrt(count(*) over (partition by a.pilot_id)) as weight
    from seats a join seats b on b.pilot_id <> a.pilot_id
    cross join lateral (select
      1 / sqrt(1 + 3 * (c_q * b.deviation / pi()) ^ 2) as g) g
    cross join lateral (
      select count(*) as races from public.race_seats x
      join public.race_seats y on y.race_id = x.race_id and y.pilot_id = b.pilot_id
      join public.races r on r.id = x.race_id
      where x.pilot_id = a.pilot_id and r.mode = 'ranked' and r.outcome = 'finished'
        and r.id <> p_race_id and r.recorded_at > now() - interval '1 day') met
  ), totals as (
    select pilot_id, sum(weight * g * (score - expected)) as gain,
      sum(weight * (c_q * g) ^ 2 * expected * (1 - expected)) as learned
    from games group by pilot_id
  ), rated as (
    select s.pilot_id, s.rating as before,
      s.rating + c_q * t.gain / (1 / s.deviation ^ 2 + t.learned) as after,
      least(250, greatest(60, 1 / sqrt(1 / s.deviation ^ 2 + t.learned))) as deviation,
      s.races + 1 as races
    -- Without an opponent, because the accounts are gone, nothing changes.
    from seats s join totals t using (pilot_id)
  ), logged as (
    insert into public.rating_changes
    select p_race_id, pilot_id, before, after, deviation, races from rated
  )
  update public.pilot_ratings p set rating = r.after, deviation = r.deviation,
    races = r.races, updated_at = now()
  from rated r where p.pilot_id = r.pilot_id;
end;
$$;
revoke execute on function public.rate_race(uuid)
  from public, anon, authenticated, service_role;

-- Unchanged apart from the rating at the end.
create or replace function public.record_race(p_race_id uuid, p_race jsonb, p_inputs text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_digest bytea := sha256(convert_to(
    jsonb_build_array(p_race, p_inputs)::text, 'UTF8'));
  v_saved bytea;
  v_seats jsonb := p_race -> 'seats';
  v_count integer;
begin
  if p_race_id is null or jsonb_typeof(v_seats) is distinct from 'array' then
    raise exception 'invalid race' using errcode = '22023';
  end if;

  -- A simultaneous retry waits here until the first call commits.
  insert into public.races (id, digest, mode, outcome, void_reason, rules, seed, laps)
  values (p_race_id, v_digest, p_race ->> 'mode', p_race ->> 'outcome',
    p_race ->> 'reason', (p_race ->> 'rules')::smallint,
    (p_race ->> 'seed')::bigint, (p_race ->> 'laps')::smallint)
  on conflict (id) do nothing;
  if not found then
    select digest into strict v_saved from public.races where id = p_race_id;
    if v_saved <> v_digest then
      raise exception 'race already saved with another result' using errcode = '23505';
    end if;
    return 'duplicate';
  end if;

  -- A pilot can delete the account before the result arrives. That seat is
  -- saved without an owner and the others still get their result.
  insert into public.race_seats (race_id, seat, pilot_id, ship, status, place,
    finish_seconds, passes, hits, taken, breaches, escapes)
  select p_race_id, s.seat, u.id, s.ship, s.status, s.place, s.time,
    (s.stats ->> 'passes')::smallint, (s.stats ->> 'hits')::smallint,
    (s.stats ->> 'taken')::smallint, (s.stats ->> 'breaches')::smallint,
    (s.stats ->> 'escapes')::smallint
  from jsonb_to_recordset(v_seats) as s(seat smallint, pilot uuid, ship text,
    status text, place smallint, "time" double precision, stats jsonb)
  left join auth.users u on u.id = s.pilot;

  select count(*) into v_count from public.race_seats where race_id = p_race_id;
  if v_count not between 2 and 6
    or (select max(seat) from public.race_seats where race_id = p_race_id) <> v_count - 1
    or (select count(distinct s ->> 'pilot') from jsonb_array_elements(v_seats) s) <> v_count
    or exists (select 1 from public.race_seats where race_id = p_race_id
      and (status = 'void') <> (p_race ->> 'outcome' = 'void'))
    or (p_race ->> 'outcome' = 'finished' and not exists (
      select 1 from public.race_seats where race_id = p_race_id and status = 'finished'))
    or (p_race ->> 'outcome' = 'finished') <> (p_inputs is not null)
  then
    raise exception 'invalid race' using errcode = '22023';
  end if;

  if exists (select 1 from jsonb_to_recordset(v_seats) as s(status text, lumen integer)
    where coalesce(s.lumen, 0) <> 0 and s.status <> 'finished') then
    raise exception 'only a finisher can be paid' using errcode = '22023';
  end if;

  if p_inputs is not null then
    insert into public.race_replays (race_id, inputs) values (p_race_id, p_inputs);
  end if;
  insert into public.reward_ledger (pilot_id, race_id, kind, lumen)
  select r.pilot_id, p_race_id, 'race', s.lumen
  from jsonb_to_recordset(v_seats) as s(seat smallint, lumen integer)
  join public.race_seats r on r.race_id = p_race_id and r.seat = s.seat
  where coalesce(s.lumen, 0) <> 0 and r.pilot_id is not null;
  if p_race ->> 'mode' = 'ranked' and p_race ->> 'outcome' = 'finished' then
    perform public.rate_race(p_race_id);
  end if;
  return 'saved';
end;
$$;

-- Unchanged apart from the rating.
create or replace function public.race_summary(p_race uuid) returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with mine as (
    select s.race_id, s.status, s.place, s.finish_seconds, r.outcome, r.laps, r.rules
    from public.race_seats s join public.races r on r.id = s.race_id
    where s.pilot_id = (select auth.uid())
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
        'after', round(c.rating_after), 'races', c.races)
      from public.rating_changes c
      where c.race_id = m.race_id and c.pilot_id = (select auth.uid())))
  from mine m where m.race_id = p_race
$$;

-- Ranked races matter most in this report, so they count like public ones.
create or replace function public.race_pairs(p_days integer default 14, p_least integer default 6)
returns table (winner uuid, loser uuid, races bigint, wins bigint, quits bigint,
  duels bigint, share numeric, last_met timestamptz)
language sql stable security invoker set search_path = ''
as $$
  with seats as (
    select s.race_id, s.pilot_id, s.place, s.status, r.recorded_at,
      count(*) over (partition by s.race_id) as grid
    from public.race_seats s join public.races r on r.id = s.race_id
    where r.mode <> 'private' and r.outcome = 'finished'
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
commit;
