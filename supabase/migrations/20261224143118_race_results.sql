-- Results written once by the race host. Rooms stay in host memory, because a
-- room without its host cannot be resumed. Ratings arrive with their rules
-- in P07.1.
--
-- Rollback deletes every saved race and reward. Export the four tables first.
--   drop function public.record_race(uuid, jsonb, text);
--   drop table public.reward_ledger, public.race_replays, public.race_seats, public.races;
begin;
set local lock_timeout = '5s';

create table public.races (
  id uuid primary key,
  digest bytea not null,
  mode text not null check (mode in ('quick', 'private')),
  outcome text not null check (outcome in ('finished', 'void')),
  void_reason text check (char_length(void_reason) between 1 and 40),
  rules smallint not null check (rules > 0),
  seed bigint not null check (seed >= 0),
  laps smallint not null check (laps between 1 and 3),
  recorded_at timestamptz not null default now(),
  check ((outcome = 'void') = (void_reason is not null))
);

-- Equal places are allowed, because exact ties share one. A deleted account
-- leaves its seat behind without an owner, so rivals keep their history.
create table public.race_seats (
  race_id uuid not null references public.races(id) on delete cascade,
  seat smallint not null check (seat between 0 and 5),
  pilot_id uuid references auth.users(id) on delete set null,
  ship text not null check (char_length(ship) between 1 and 40),
  status text not null check (status in ('finished', 'dnf', 'forfeit', 'void')),
  place smallint check (place between 1 and 6),
  finish_seconds double precision check (finish_seconds > 0 and finish_seconds <= 600),
  primary key (race_id, seat),
  unique (race_id, pilot_id),
  check (case when status = 'finished'
    then place is not null and finish_seconds is not null
    else place is null and finish_seconds is null end)
);
create index race_seats_pilot on public.race_seats (pilot_id);

create table public.race_replays (
  race_id uuid primary key references public.races(id) on delete cascade,
  inputs text not null check (octet_length(inputs) between 1 and 1000000)
);

-- Append only. A balance is the sum of its rows, never an edited number.
create table public.reward_ledger (
  id bigint generated always as identity primary key,
  pilot_id uuid not null references auth.users(id) on delete cascade,
  race_id uuid references public.races(id) on delete restrict,
  kind text not null check (kind = 'race'),
  lumen integer not null check (lumen between 1 and 1000),
  created_at timestamptz not null default now(),
  check (kind <> 'race' or race_id is not null),
  unique (race_id, pilot_id, kind)
);
create index reward_ledger_pilot on public.reward_ledger (pilot_id);

alter table public.races enable row level security;
alter table public.race_seats enable row level security;
alter table public.race_replays enable row level security;
alter table public.reward_ledger enable row level security;

-- Not even the service key can edit a result. record_race is the only writer.
revoke all on public.races, public.race_seats, public.race_replays, public.reward_ledger
  from public, anon, authenticated, service_role;
grant select on public.races, public.race_seats, public.race_replays, public.reward_ledger
  to service_role;
grant select on public.race_seats, public.reward_ledger to authenticated;
grant select (id, mode, outcome, void_reason, laps, recorded_at) on public.races to authenticated;

create policy read_own_seats on public.race_seats for select to authenticated
  using (pilot_id = (select auth.uid()));
create policy read_own_rewards on public.reward_ledger for select to authenticated
  using (pilot_id = (select auth.uid()));
-- The inner read passes through read_own_seats.
create policy read_own_races on public.races for select to authenticated
  using (exists (select 1 from public.race_seats s where s.race_id = id));

-- Saves a race, its seats and its rewards together, or nothing at all.
-- Safe to repeat. The same race returns 'duplicate' and pays nothing more.
-- The same id with different contents is refused.
create function public.record_race(p_race_id uuid, p_race jsonb, p_inputs text)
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
  insert into public.race_seats (race_id, seat, pilot_id, ship, status, place, finish_seconds)
  select p_race_id, s.seat, u.id, s.ship, s.status, s.place, s.time
  from jsonb_to_recordset(v_seats) as s(seat smallint, pilot uuid, ship text,
    status text, place smallint, "time" double precision)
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
revoke execute on function public.record_race(uuid, jsonb, text)
  from public, anon, authenticated;
grant execute on function public.record_race(uuid, jsonb, text) to service_role;
commit;
