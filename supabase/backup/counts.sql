-- One line per table: its name, how many rows, and a sum over their contents.
-- Taken with the backup and again after a restore; the two must be identical.
-- Sign-in tables belong to Supabase and gain columns, so only their ids count.
set local timezone = 'UTC';
select format('%I.%I', n.nspname, c.relname) || ' ' ||
  (xpath('/row/v/text()', query_to_xml(format(
    'select count(*) || '' '' || coalesce(sum(hashtextextended(%s, 0)), 0) as v from %I.%I t',
    case when n.nspname = 'auth' then 't.id::text' else 'to_jsonb(t)::text' end,
    n.nspname, c.relname), false, true, '')))[1]::text
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind = 'r'
  and (n.nspname = 'public' or (n.nspname = 'auth' and c.relname in ('users', 'identities', 'mfa_factors')))
order by n.nspname collate "C", c.relname collate "C";
