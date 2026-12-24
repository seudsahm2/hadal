-- Deployed after checking 001 against the deployed policies and grants.
-- Keep match creation, ratings and currency on the trusted server.
begin;
set local lock_timeout = '5s';
alter table public.profiles enable row level security;
alter table public.matchmaking_queue enable row level security;
alter table public.matches enable row level security;

-- The legacy app only upserts these fields. PostgREST includes id in
-- ON CONFLICT DO UPDATE. The owner check also applies to the new id.
revoke all privileges on public.profiles, public.matchmaking_queue, public.matches
  from public, anon, authenticated;
grant select on public.profiles, public.matchmaking_queue, public.matches
  to authenticated;
grant insert (id, selected_pod_id, selected_cosmetic_id, equipped_deck),
      update (id, selected_pod_id, selected_cosmetic_id, equipped_deck)
  on public.profiles to authenticated;
grant delete on public.matchmaking_queue to authenticated;

alter policy profiles_select_authenticated on public.profiles
  to authenticated using ((select auth.uid()) = id);
alter policy profiles_insert_own on public.profiles
  to authenticated with check ((select auth.uid()) = id);
alter policy profiles_update_own_loadout on public.profiles
  to authenticated using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);
alter policy matches_select_participant on public.matches
  to authenticated using ((select auth.uid()) in (player_a_id, player_b_id));
alter policy queue_select_own on public.matchmaking_queue
  to authenticated using ((select auth.uid()) = user_id);

-- Keep both triggers installed. Only trigger invocation is needed.
alter function public.guard_profile_competitive_fields() set search_path = pg_catalog;
revoke execute on function public.guard_profile_competitive_fields()
  from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_proc where oid = to_regprocedure('public.rls_auto_enable()')
             and prorettype = 'event_trigger'::regtype) then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end $$;

-- Keep cancellation, as used by the legacy queue. The Edge Function
-- inserts and updates reservations using its separate service role.
drop policy if exists queue_upsert_own on public.matchmaking_queue;
drop policy if exists queue_cancel_own on public.matchmaking_queue;
create policy queue_cancel_own on public.matchmaking_queue
  for delete to authenticated using ((select auth.uid()) = user_id);
commit;
