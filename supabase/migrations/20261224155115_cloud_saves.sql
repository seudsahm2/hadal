-- One private save per account, plus public pilot cards built from saved
-- races. Offline progress is whatever the phone claims, so nothing public or
-- ranked may read cloud_saves.
--
-- Rollback deletes every cloud save. Phones keep their own copy.
--   drop function public.pilot_cards(text[]), public.load_progress(uuid),
--     public.save_progress(integer, uuid, uuid, jsonb, boolean);
--   drop table public.cloud_saves;
create table public.cloud_saves (
  pilot_id uuid primary key references auth.users(id) on delete cascade,
  revision integer not null check (revision > 0),
  save_id uuid not null,
  data jsonb not null check (jsonb_typeof(data) = 'object' and octet_length(data::text) <= 65536),
  -- The last save each phone delivered. A phone that never got the reply finds
  -- out here, even after another phone has saved on top.
  phones jsonb not null default '{}',
  -- The save a pilot last chose to overwrite, so a wrong choice can be undone.
  replaced jsonb,
  replaced_at timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.cloud_saves enable row level security;
revoke all on public.cloud_saves from public, anon, authenticated, service_role;
grant select on public.cloud_saves to authenticated, service_role;
create policy read_own_save on public.cloud_saves for select to authenticated
  using (pilot_id = (select auth.uid()));

-- The save and every Lumen won online, read together.
create function public.load_progress(p_phone uuid) returns jsonb
language sql stable security invoker set search_path = ''
as $$
  select jsonb_build_object(
    'save', (select jsonb_build_object('revision', s.revision, 'id', s.save_id, 'data', s.data,
        'delivered', s.phones -> p_phone::text ->> 'id')
      from public.cloud_saves s where s.pilot_id = (select auth.uid())),
    'lumen', (select coalesce(sum(l.lumen), 0)
      from public.reward_ledger l where l.pilot_id = (select auth.uid())))
$$;

-- Saves only on top of the revision the phone last saw. Returns the new
-- revision, or 0 when another phone saved first. Repeating a delivered save
-- returns its revision again.
create function public.save_progress(
  p_revision integer, p_phone uuid, p_save_id uuid, p_data jsonb, p_replace boolean default false)
returns integer
language plpgsql security definer set search_path = ''
as $$
declare
  v_pilot uuid := auth.uid();
  v_revision integer;
  v_mark jsonb := jsonb_build_object(p_phone::text,
    jsonb_build_object('id', p_save_id, 'revision', p_revision + 1));
begin
  if v_pilot is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if p_revision = 0 then
    insert into public.cloud_saves (pilot_id, revision, save_id, data, phones)
    values (v_pilot, 1, p_save_id, p_data, v_mark)
    on conflict (pilot_id) do nothing
    returning revision into v_revision;
  else
    update public.cloud_saves set
      revision = revision + 1,
      save_id = p_save_id,
      data = p_data,
      -- Every reinstall is a new phone, so only the latest twenty stay.
      phones = v_mark || coalesce((
        select jsonb_object_agg(x.key, x.value) from (
          select key, value from jsonb_each(phones) where key <> p_phone::text
          order by (value ->> 'revision')::integer desc limit 19) x), '{}'),
      replaced = case when p_replace then data else replaced end,
      replaced_at = case when p_replace then now() else replaced_at end,
      updated_at = now()
    where pilot_id = v_pilot and revision = p_revision
    returning revision into v_revision;
  end if;
  if v_revision is null then
    select revision into v_revision from public.cloud_saves
    where pilot_id = v_pilot and save_id = p_save_id;
  end if;
  return coalesce(v_revision, 0);
end;
$$;

-- What other pilots may see. Races and wins come from public races the host
-- saved. Pilot names are already public in every race.
create function public.pilot_cards(p_names text[])
returns table (name text, ship text, races integer, wins integer)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if coalesce(cardinality(p_names), 0) not between 1 and 6 then
    raise exception 'ask for one to six pilots' using errcode = '22023';
  end if;
  return query
  select n.display_name, mode() within group (order by s.ship) filter (where r.id is not null),
    count(r.id)::integer, (count(r.id) filter (where s.place = 1))::integer
  from public.battle_names n
  left join public.race_seats s on s.pilot_id = n.pilot_id
  left join public.races r on r.id = s.race_id and r.outcome = 'finished' and r.mode = 'quick'
  where upper(normalize(n.display_name, NFKC)) in (
    select upper(normalize(x, NFKC)) from unnest(p_names) x)
  group by n.pilot_id, n.display_name;
end;
$$;

revoke execute on function public.load_progress(uuid),
  public.save_progress(integer, uuid, uuid, jsonb, boolean), public.pilot_cards(text[])
  from public, anon, authenticated, service_role;
grant execute on function public.load_progress(uuid),
  public.save_progress(integer, uuid, uuid, jsonb, boolean), public.pilot_cards(text[])
  to authenticated;
