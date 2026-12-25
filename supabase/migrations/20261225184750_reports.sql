-- Reports (P08.3). Pilots only say quick messages, so what can be wrong is the
-- name, cheating or unfair flying. The developer reads open_reports in the
-- dashboard and answers with the two functions at the end. Nothing happens to a
-- pilot by itself, because reports can be wrong or arranged.
--
-- Rollback loses the reports and gives banned names free again:
--   drop trigger name_allowed on public.battle_names;
--   drop view public.open_reports;
--   drop function public.name_allowed(), public.report_pilot(text, text),
--     public.close_reports(text, text), public.take_name(text);
--   drop table public.pilot_reports, public.banned_names;
begin;
set local lock_timeout = '5s';

create table public.pilot_reports (
  id bigint generated always as identity primary key,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reported_id uuid not null references auth.users(id) on delete cascade,
  -- As it was then. The pilot may choose another one.
  reported_name text not null,
  reason text not null check (reason in ('name', 'cheating', 'unfair')),
  -- The last race of both. Its replay shows what happened.
  race_id uuid references public.races(id) on delete set null,
  created_at timestamptz not null default now(),
  closed_at timestamptz,
  note text,
  check (reporter_id <> reported_id)
);
create unique index pilot_reports_open on public.pilot_reports (reporter_id, reported_id, reason)
  where closed_at is null;
create index pilot_reports_reported on public.pilot_reports (reported_id);
create index pilot_reports_race on public.pilot_reports (race_id);

create table public.banned_names (
  name_key text primary key,
  banned_at timestamptz not null default now()
);

alter table public.pilot_reports enable row level security;
alter table public.banned_names enable row level security;
revoke all on public.pilot_reports, public.banned_names
  from public, anon, authenticated, service_role;

-- Answers like a name somebody else has, so app and host already know it.
create function public.name_allowed() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if exists (select 1 from public.banned_names b
    where b.name_key = upper(normalize(new.display_name, NFKC))) then
    raise exception 'name taken' using errcode = '23505';
  end if;
  return new;
end;
$$;
create trigger name_allowed before insert or update of display_name on public.battle_names
  for each row execute function public.name_allowed();

-- 'sent', 'again' while an earlier one is open, or why not: 'unknown', 'self',
-- 'unmet' without a race together, 'slow'.
create function public.report_pilot(p_name text, p_reason text) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid;
  v_name text;
  v_race uuid;
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  v_them := public.pilot_named(p_name);
  if v_them is null then return 'unknown'; end if;
  if v_them = v_me then return 'self'; end if;
  select r.id into v_race
  from public.race_seats a
  join public.race_seats b on b.race_id = a.race_id and b.pilot_id = v_them
  join public.races r on r.id = a.race_id
  where a.pilot_id = v_me and r.recorded_at > now() - interval '7 days'
  order by r.recorded_at desc limit 1;
  -- Everybody can see a name. How somebody flies, only who was there.
  if v_race is null and p_reason <> 'name' then return 'unmet'; end if;
  -- One at a time for each pilot, so that nobody slips past the limit.
  perform pg_advisory_xact_lock(hashtextextended(v_me::text, 1));
  if (select count(*) from public.pilot_reports p
    where p.reporter_id = v_me and p.created_at > now() - interval '1 day') >= 10 then
    return 'slow';
  end if;
  select n.display_name into v_name from public.battle_names n where n.pilot_id = v_them;
  insert into public.pilot_reports (reporter_id, reported_id, reported_name, reason, race_id)
  values (v_me, v_them, v_name, p_reason, v_race)
  on conflict (reporter_id, reported_id, reason) where closed_at is null do nothing;
  if not found then return 'again'; end if;
  return 'sent';
end;
$$;

-- The list of the developer, most reporters first. One pilot who reports often
-- counts once in "pilots".
create view public.open_reports with (security_invoker = true) as
select n.display_name as pilot,
  count(distinct p.reporter_id) as pilots,
  count(*) filter (where p.reason = 'name') as name,
  count(*) filter (where p.reason = 'cheating') as cheating,
  count(*) filter (where p.reason = 'unfair') as unfair,
  string_agg(distinct p.reported_name, ', ') as names_then,
  max(p.created_at) as latest,
  array_agg(distinct p.race_id) filter (where p.race_id is not null) as races
from public.pilot_reports p
left join public.battle_names n on n.pilot_id = p.reported_id
where p.closed_at is null
group by p.reported_id, n.display_name
order by count(distinct p.reporter_id) desc, max(p.created_at) desc;
revoke all on public.open_reports from public, anon, authenticated, service_role;

-- For the developer: select close_reports('NAME', 'what was found');
create function public.close_reports(p_name text, p_note text) returns integer
language plpgsql set search_path = ''
as $$
declare
  v_count integer;
begin
  update public.pilot_reports p set closed_at = now(), note = p_note
  where p.reported_id = public.pilot_named(p_name) and p.closed_at is null;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- For the developer: select take_name('NAME'); Nobody can use the name again.
-- The pilot flies on under the new one until they choose their own.
create function public.take_name(p_name text) returns text
language plpgsql set search_path = ''
as $$
declare
  v_pilot uuid := public.pilot_named(p_name);
  v_new text;
begin
  if v_pilot is null then return null; end if;
  insert into public.banned_names values (upper(normalize(p_name, NFKC)))
  on conflict do nothing;
  loop
    v_new := 'Pilot' || upper(substr(md5(gen_random_uuid()::text), 1, 6));
    exit when public.pilot_named(v_new) is null;
  end loop;
  update public.battle_names n set display_name = v_new where n.pilot_id = v_pilot;
  update public.pilot_reports p set closed_at = now(), note = 'name taken away'
  where p.reported_id = v_pilot and p.reason = 'name' and p.closed_at is null;
  return v_new;
end;
$$;

revoke execute on function public.name_allowed(), public.report_pilot(text, text),
  public.close_reports(text, text), public.take_name(text)
  from public, anon, authenticated, service_role;
grant execute on function public.report_pilot(text, text) to authenticated;
commit;
