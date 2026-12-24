create table public.battle_names (
  pilot_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 3 and 12
    and display_name !~ '[[:space:][:cntrl:]]'
    and upper(normalize(display_name, NFKC)) <> 'YOU')
);
create unique index battle_names_unique on public.battle_names (upper(normalize(display_name, NFKC)));
alter table public.battle_names enable row level security;
revoke all on public.battle_names from public, anon, authenticated;
grant select, insert, update on public.battle_names to authenticated;
create policy read_own_name on public.battle_names for select to authenticated
  using (pilot_id = (select auth.uid()));
create policy reserve_own_name on public.battle_names for insert to authenticated
  with check (pilot_id = (select auth.uid()));
create policy rename_own_pilot on public.battle_names for update to authenticated
  using (pilot_id = (select auth.uid())) with check (pilot_id = (select auth.uid()));
