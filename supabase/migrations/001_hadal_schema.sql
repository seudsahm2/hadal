-- HADAL: The Trench Protocol — Phase 13 PostgreSQL Schema & RLS
-- Idempotent migration: safe to run in Supabase SQL Editor.

create extension if not exists "pgcrypto";

-- 1. Pilot Profiles
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  callsign text not null default 'PILOT-01',
  elo_rating integer not null default 1000,
  aether_shards integer not null default 0,
  xp integer not null default 0,
  player_level integer not null default 1,
  selected_pod_id text not null default 'pod_vespera_dart',
  selected_cosmetic_id text not null default 'cosmetic_obsidian',
  equipped_deck text[] not null default array['mod_silt_cloud', 'mod_pressure_shear', 'mod_emp_charge'],
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "profiles_select_authenticated" on public.profiles;
create policy "profiles_select_authenticated"
  on public.profiles for select
  to authenticated
  using (true);

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
  on public.profiles for insert
  to authenticated
  with check (auth.uid() = id);

drop policy if exists "profiles_update_own_loadout" on public.profiles;
create policy "profiles_update_own_loadout"
  on public.profiles for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- Trigger to prevent client-side spoofing of competitive/currency columns
create or replace function public.guard_profile_competitive_fields()
returns trigger
language plpgsql
security definer
as $$
begin
  if auth.role() = 'authenticated' then
    new.elo_rating := old.elo_rating;
    new.aether_shards := old.aether_shards;
    new.xp := old.xp;
    new.player_level := old.player_level;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_guard_profile_competitive_fields on public.profiles;
create trigger trg_guard_profile_competitive_fields
  before update on public.profiles
  for each row
  execute function public.guard_profile_competitive_fields();

-- 2. Ranked ELO Matchmaking Queue
create table if not exists public.matchmaking_queue (
  user_id uuid primary key references auth.users (id) on delete cascade,
  elo_rating integer not null default 1000,
  selected_pod_id text not null default 'pod_vespera_dart',
  selected_cosmetic_id text not null default 'cosmetic_obsidian',
  equipped_deck text[] not null default array['mod_silt_cloud', 'mod_pressure_shear', 'mod_emp_charge'],
  status text not null default 'searching' check (status in ('searching', 'matched')),
  match_id uuid,
  enqueued_at timestamptz not null default now()
);

alter table public.matchmaking_queue enable row level security;

drop policy if exists "queue_select_own" on public.matchmaking_queue;
create policy "queue_select_own"
  on public.matchmaking_queue for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "queue_upsert_own" on public.matchmaking_queue;
create policy "queue_upsert_own"
  on public.matchmaking_queue for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 3. Authoritative 1v1 Matches
create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  player_a_id uuid not null references auth.users (id) on delete cascade,
  player_b_id uuid references auth.users (id) on delete set null,
  is_bot_fallback boolean not null default false,
  map_seed bigint not null,
  status text not null default 'active' check (status in ('active', 'completed', 'abandoned')),
  winner_id uuid references auth.users (id) on delete set null,
  elo_delta_a integer not null default 0,
  elo_delta_b integer not null default 0,
  created_at timestamptz not null default now(),
  ended_at timestamptz
);

alter table public.matches enable row level security;

drop policy if exists "matches_select_participant" on public.matches;
create policy "matches_select_participant"
  on public.matches for select
  to authenticated
  using (auth.uid() = player_a_id or auth.uid() = player_b_id);
