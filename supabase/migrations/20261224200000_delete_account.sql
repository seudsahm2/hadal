-- A pilot deletes the own account. Profile, name, save and rewards go with it.
-- Finished races stay for the rivals, with that seat left without an owner.
--
-- Rollback: drop function public.delete_account();
create function public.delete_account() returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;
revoke execute on function public.delete_account() from public, anon, authenticated, service_role;
grant execute on function public.delete_account() to authenticated;
