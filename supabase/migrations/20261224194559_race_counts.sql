-- What each pilot did in a race, and the summary behind the results screen.
-- Races saved earlier, and by an older host, have no counts.
--
-- Rollback loses the counts only. Results and rewards stay.
--   drop function public.race_summary(uuid);
--   Run the record_race definition from 20261224143118 with "or replace".
--   revoke select (rules) on public.races from authenticated;
--   alter table public.race_seats drop column passes, drop column hits,
--     drop column taken, drop column breaches, drop column escapes;
begin;
set local lock_timeout = '5s';

alter table public.race_seats
  add column passes smallint,
  add column hits smallint,
  add column taken smallint,
  add column breaches smallint,
  add column escapes smallint,
  add constraint race_seats_counts check (
    num_nulls(passes, hits, taken, breaches, escapes) = 5
    or (status <> 'void'
      and num_nulls(passes, hits, taken, breaches, escapes) = 0
      and least(passes, hits, taken, breaches, escapes) >= 0));

-- Unchanged apart from the counts.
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
  return 'saved';
end;
$$;

-- Needed to compare times under the same rules only.
grant select (rules) on public.races to authenticated;

-- One race as its pilot sees it. Null until the host has saved it, and for
-- anyone who was not in it. Row security limits every read to the caller.
create function public.race_summary(p_race uuid) returns jsonb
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
    'wins', (select count(*) from mine o where o.place = 1))
  from mine m where m.race_id = p_race
$$;
revoke execute on function public.race_summary(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.race_summary(uuid) to authenticated;
commit;
