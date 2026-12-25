-- Friends (P08.1) and blocking, which has to come with them. No app reads or
-- writes these tables. Everything goes through the functions below, which take
-- and give names, never a pilot id.
--
-- Rollback loses the friends. Run compare_pilots from 20261225152401 with
-- "or replace", then:
--   drop function public.friend_home(boolean), public.ask_friend(text),
--     public.answer_friend(text, boolean), public.drop_friend(text),
--     public.block_pilot(text, boolean), public.invite_friend(text, text),
--     public.dismiss_invite(text), public.pilot_named(text), public.friends_full(uuid);
--   drop table public.race_invites, public.pilot_presence, public.pilot_blocks,
--     public.friend_asks, public.friendships;
begin;
set local lock_timeout = '5s';

-- One row for two pilots, whoever asked.
--   asked: waits for the other one.
--   declined: the other one said no or blocks. Who asked still reads "waiting",
--     so a no does not give itself away and cannot be asked away.
--   closed: declined, and who asked does not wait any more.
create table public.friendships (
  low uuid not null references auth.users(id) on delete cascade,
  high uuid not null references auth.users(id) on delete cascade,
  asked_by uuid not null,
  state text not null default 'asked'
    check (state in ('asked', 'friends', 'declined', 'closed')),
  changed_at timestamptz not null default now(),
  primary key (low, high),
  check (low < high and asked_by in (low, high))
);
create index friendships_high on public.friendships (high);

create table public.pilot_blocks (
  pilot_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  primary key (pilot_id, blocked_id),
  check (pilot_id <> blocked_id)
);
create index pilot_blocks_blocked on public.pilot_blocks (blocked_id);

-- Every try counts, so asking and taking back is no way around the limit.
create table public.friend_asks (
  pilot_id uuid not null references auth.users(id) on delete cascade,
  asked_at timestamptz not null default now()
);
create index friend_asks_pilot on public.friend_asks (pilot_id, asked_at);

create table public.pilot_presence (
  pilot_id uuid primary key references auth.users(id) on delete cascade,
  seen_at timestamptz not null,
  racing boolean not null
) with (fillfactor = 50);

-- The last invite of one friend to another.
create table public.race_invites (
  from_id uuid not null references auth.users(id) on delete cascade,
  to_id uuid not null references auth.users(id) on delete cascade,
  code text not null check (code ~ '^[A-HJ-NP-Z2-9]{6}$'),
  sent_at timestamptz not null default now(),
  dismissed boolean not null default false,
  primary key (from_id, to_id)
);
create index race_invites_to on public.race_invites (to_id);

alter table public.friendships enable row level security;
alter table public.pilot_blocks enable row level security;
alter table public.friend_asks enable row level security;
alter table public.pilot_presence enable row level security;
alter table public.race_invites enable row level security;
revoke all on public.friendships, public.pilot_blocks, public.friend_asks,
  public.pilot_presence, public.race_invites
  from public, anon, authenticated, service_role;

create function public.pilot_named(p_name text) returns uuid
language sql stable set search_path = ''
as $$
  select n.pilot_id from public.battle_names n
  where upper(normalize(n.display_name, NFKC)) = upper(normalize(p_name, NFKC))
$$;

create function public.friends_full(p_pilot uuid) returns boolean
language sql stable set search_path = ''
as $$
  select count(*) >= 100 from public.friendships f
  where p_pilot in (f.low, f.high) and f.state = 'friends'
$$;

-- What the friends page shows. The app asks again every few seconds while it is
-- open, and that is also how friends know who is there. p_racing: this pilot
-- starts a race now and will be quiet until it is over.
create function public.friend_home(p_racing boolean default false) returns jsonb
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

-- 'sent', 'friends' when the other one had asked already, or why not:
-- 'unnamed', 'unknown', 'self', 'blocked', 'slow', 'full'.
create function public.ask_friend(p_name text) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid;
  v_row public.friendships;
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if not exists (select 1 from public.battle_names n where n.pilot_id = v_me) then
    return 'unnamed';
  end if;
  -- One at a time for each pilot, so that nobody slips past the limits.
  perform pg_advisory_xact_lock(hashtextextended(v_me::text, 0));
  delete from public.friend_asks a
  where a.pilot_id = v_me and a.asked_at < now() - interval '1 day';
  if (select count(*) from public.friend_asks a where a.pilot_id = v_me) >= 30 then
    return 'slow';
  end if;
  insert into public.friend_asks values (v_me);

  v_them := public.pilot_named(p_name);
  if v_them is null then return 'unknown'; end if;
  if v_them = v_me then return 'self'; end if;
  if exists (select 1 from public.pilot_blocks b
    where b.pilot_id = v_me and b.blocked_id = v_them) then return 'blocked'; end if;
  if public.friends_full(v_me) then return 'full'; end if;

  insert into public.friendships (low, high, asked_by, state)
  values (least(v_me, v_them), greatest(v_me, v_them), v_me,
    case when exists (select 1 from public.pilot_blocks b
      where b.pilot_id = v_them and b.blocked_id = v_me) then 'declined' else 'asked' end)
  on conflict (low, high) do nothing;
  select * into v_row from public.friendships f
  where f.low = least(v_me, v_them) and f.high = greatest(v_me, v_them) for update;
  if v_row.state = 'friends' then return 'friends'; end if;
  if v_row.asked_by = v_me then
    -- Said no once. Asking again changes nothing for the other one.
    if v_row.state = 'closed' then
      update public.friendships f set state = 'declined'
      where f.low = v_row.low and f.high = v_row.high;
    end if;
    return 'sent';
  end if;
  if v_row.state = 'closed' then
    -- The other one does not wait any more, so this is a new request.
    update public.friendships f set state = 'asked', asked_by = v_me, changed_at = now()
    where f.low = v_row.low and f.high = v_row.high;
    return 'sent';
  end if;
  if public.friends_full(v_them) then return 'full'; end if;
  update public.friendships f set state = 'friends', changed_at = now()
  where f.low = v_row.low and f.high = v_row.high;
  return 'friends';
end;
$$;

-- 'friends', 'declined', 'full', or 'gone' when there is no request any more.
create function public.answer_friend(p_name text, p_yes boolean) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid := public.pilot_named(p_name);
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_me::text, 0));
  if p_yes and (public.friends_full(v_me) or public.friends_full(v_them)) then
    return 'full';
  end if;
  update public.friendships f
  set state = case when p_yes then 'friends' else 'declined' end, changed_at = now()
  where f.low = least(v_me, v_them) and f.high = greatest(v_me, v_them)
    and f.state = 'asked' and f.asked_by = v_them;
  if not found then return 'gone'; end if;
  return case when p_yes then 'friends' else 'declined' end;
end;
$$;

-- Ends a friendship, or takes back a request.
create function public.drop_friend(p_name text) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid := public.pilot_named(p_name);
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  delete from public.friendships f
  where f.low = least(v_me, v_them) and f.high = greatest(v_me, v_them)
    and (f.state = 'friends' or (f.state = 'asked' and f.asked_by = v_me));
  update public.friendships f set state = 'closed'
  where f.low = least(v_me, v_them) and f.high = greatest(v_me, v_them)
    and f.state = 'declined' and f.asked_by = v_me;
  delete from public.race_invites i
  where (i.from_id, i.to_id) in ((v_me, v_them), (v_them, v_me));
end;
$$;

create function public.block_pilot(p_name text, p_block boolean) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid := public.pilot_named(p_name);
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if v_them is null or v_them = v_me then return; end if;
  if not p_block then
    delete from public.pilot_blocks b where b.pilot_id = v_me and b.blocked_id = v_them;
    return;
  end if;
  insert into public.pilot_blocks values (v_me, v_them) on conflict do nothing;
  perform public.drop_friend(p_name);
  -- Their open request goes on "waiting" for them.
  update public.friendships f set state = 'declined'
  where f.low = least(v_me, v_them) and f.high = greatest(v_me, v_them)
    and f.state = 'asked' and f.asked_by = v_them;
end;
$$;

-- 'sent', 'gone' when they are not friends any more, or 'slow'.
create function public.invite_friend(p_name text, p_code text) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_them uuid := public.pilot_named(p_name);
begin
  if v_me is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if not exists (select 1 from public.friendships f
    where f.low = least(v_me, v_them) and f.high = greatest(v_me, v_them)
      and f.state = 'friends') then return 'gone'; end if;
  -- The same room again does not bring back an invite that was put away, and
  -- a new room has to wait a little.
  insert into public.race_invites as i (from_id, to_id, code) values (v_me, v_them, p_code)
  on conflict (from_id, to_id) do update
  set code = excluded.code, sent_at = now(),
    dismissed = i.dismissed and i.code = excluded.code
  where i.code = excluded.code or i.sent_at < now() - interval '30 seconds';
  if not found then return 'slow'; end if;
  return 'sent';
end;
$$;

-- Joined or not wanted.
create function public.dismiss_invite(p_name text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  update public.race_invites i set dismissed = true
  where i.from_id = public.pilot_named(p_name) and i.to_id = auth.uid();
end;
$$;

-- As in 20261225152401, but friends see each other hidden or not. Null for
-- anybody else who is hidden, renamed or gone. The app cannot tell which,
-- so hiding does not give itself away.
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

revoke execute on function public.pilot_named(text), public.friends_full(uuid), public.friend_home(boolean),
  public.ask_friend(text), public.answer_friend(text, boolean), public.drop_friend(text),
  public.block_pilot(text, boolean), public.invite_friend(text, text),
  public.dismiss_invite(text) from public, anon, authenticated, service_role;
grant execute on function public.friend_home(boolean),
  public.ask_friend(text), public.answer_friend(text, boolean), public.drop_friend(text),
  public.block_pilot(text, boolean), public.invite_friend(text, text),
  public.dismiss_invite(text) to authenticated;
commit;
