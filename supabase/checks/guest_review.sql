-- Read only. Review ALL public policies, including any beyond migration 001.
-- Never return player records, session data, stored secrets or bucket contents.
select n.nspname as schema_name, c.relname as relation, c.relrowsecurity as rls,
       p.policyname, p.permissive, p.roles, p.cmd, p.qual, p.with_check,
       has_table_privilege('anon', c.oid, 'SELECT') as anon_read_grant,
       has_table_privilege('authenticated', c.oid, 'SELECT') as signed_read_grant,
       has_table_privilege('authenticated', c.oid, 'INSERT') as full_insert_grant,
       has_table_privilege('authenticated', c.oid, 'UPDATE') as full_update_grant,
       has_table_privilege('authenticated', c.oid, 'DELETE') as delete_grant
from pg_class c join pg_namespace n on c.relnamespace = n.oid
left join pg_policies p on p.schemaname = n.nspname and p.tablename = c.relname
where c.relkind in ('r','p','v','m')
  and (n.nspname = 'public' or (n.nspname = 'storage' and c.relname in ('objects','buckets')))
order by 1,2,4;

select table_name, grantee, privilege_type, array_agg(column_name order by column_name) as columns
from information_schema.column_privileges
where table_schema = 'public' and grantee in ('anon', 'authenticated', 'PUBLIC')
  and privilege_type in ('INSERT','UPDATE')
group by 1,2,3 order by 1,2,3;

select p.proname as function_name, p.prosecdef as security_definer,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as signed_execute
from pg_proc p join pg_namespace n on p.pronamespace=n.oid
where n.nspname='public' and p.prosecdef
order by 1;
