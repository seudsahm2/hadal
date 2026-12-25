-- Global standings (P07.3), worked out from the races the host saved. Row
-- security shows a pilot only their own races, so this one function reads all
-- of them and gives out names and numbers, never a pilot id.
--
-- Races with friends do not count. Friends could let each other win.
--
-- Rollback: drop function public.leaderboard(text, text, integer, integer);
--   alter table public.battle_names drop column listed;
begin;
set local lock_timeout = '5s';

-- A pilot who does not want to be shown turns this off. The existing policies
-- let each pilot change only their own row.
alter table public.battle_names add column listed boolean not null default true;

-- p_period starts on Monday or on the first of the month, 00:00 UTC, the same
-- moment for everyone. Points have no period: a rating is what it is now.
-- p_rules: times under other rules do not compare.
-- p_page starts at 1. A page that does not exist gives the nearest one.
-- 'me' names the page the asking pilot is on, 'listed' is null without a name.
create function public.leaderboard(p_board text, p_period text, p_rules integer,
  p_page integer default 1) returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_since timestamptz := case p_period
    when 'week' then date_trunc('week', now() at time zone 'utc') at time zone 'utc'
    when 'month' then date_trunc('month', now() at time zone 'utc') at time zone 'utc'
    when 'all' then '-infinity' end;
  v_size constant integer := 10;
  v jsonb;
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if v_since is null or p_board is null
    or p_board not in ('points', 'wins', 'time', 'hits') then
    raise exception 'unknown board' using errcode = '22023';
  end if;

  with flown as (
    select s.pilot_id, s.ship, s.place, s.finish_seconds, s.hits, r.laps, r.rules, r.recorded_at
    from public.race_seats s join public.races r on r.id = s.race_id
    where p_board <> 'points' and r.outcome = 'finished'
      and r.mode in ('quick', 'ranked') and r.recorded_at >= v_since
  ), scores as (
    -- A rank needs the five placement races.
    select p.pilot_id, round(p.rating)::numeric as value, null::text as ship
    from public.pilot_ratings p where p_board = 'points' and p.races >= 5
    union all
    select f.pilot_id, count(*), null from flown f
    where p_board = 'wins' and f.place = 1 group by f.pilot_id
    union all
    select f.pilot_id, sum(f.hits), null from flown f
    where p_board = 'hits' group by f.pilot_id having sum(f.hits) > 0
    union all
    select * from (select distinct on (f.pilot_id) f.pilot_id,
        round(f.finish_seconds::numeric, 2), f.ship
      from flown f
      where p_board = 'time' and f.laps = 1 and f.rules = p_rules
        and f.finish_seconds is not null
      order by f.pilot_id, f.finish_seconds, f.recorded_at) t
  ), standing as (
    -- Equal values share a place. The name only keeps the pages steady.
    select s.pilot_id, n.display_name, s.value, s.ship,
      rank() over (order by s.sort) as place,
      row_number() over (order by s.sort, n.display_name) as line
    from (select *, case when p_board = 'time' then value else -value end as sort
      from scores) s
    join public.battle_names n on n.pilot_id = s.pilot_id and n.listed
  ), size as (
    select greatest(1, ceil(count(*) / v_size::numeric))::integer as pages from standing
  ), page as (
    select least(pages, greatest(1, p_page)) as n from size
  )
  select jsonb_build_object(
    'page', page.n,
    'pages', size.pages,
    'listed', (select b.listed from public.battle_names b where b.pilot_id = v_me),
    'me', (select jsonb_build_object('place', m.place, 'value', m.value,
        'page', (m.line - 1) / v_size + 1)
      from standing m where m.pilot_id = v_me),
    'rows', (select coalesce(jsonb_agg(jsonb_build_object('place', l.place,
        'name', l.display_name, 'value', l.value, 'ship', l.ship,
        'me', l.pilot_id = v_me) order by l.line), '[]')
      from standing l where l.line > (page.n - 1) * v_size and l.line <= page.n * v_size))
  into v from page, size;
  return v;
end;
$$;
revoke execute on function public.leaderboard(text, text, integer, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.leaderboard(text, text, integer, integer) to authenticated;
commit;
