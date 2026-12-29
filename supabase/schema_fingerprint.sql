-- One line for everything KwanPay's migrations create, with a short hash of
-- its definition, comments left out. Run it on two databases and compare: the lines that differ
-- are what changed. Reads the design only, never anyone's data.
with acl as (
  select x.oid, x.kind, string_agg(coalesce(r.rolname, 'public') || ':' || a.privilege_type, ',' order by r.rolname, a.privilege_type) as grants
  from (
    select oid, 'rel' as kind, relacl as list from pg_class where relnamespace = 'public'::regnamespace
    union all
    select oid, 'fn', coalesce(proacl, acldefault('f', proowner)) from pg_proc where pronamespace = 'public'::regnamespace
  ) x
  cross join lateral aclexplode(x.list) a
  left join pg_roles r on r.oid = a.grantee
  where a.grantee = 0 or r.rolname in ('anon', 'authenticated', 'service_role')
  group by 1, 2
), ours as (
  select oid, relname, relkind, relrowsecurity, reloptions from pg_class c
  where relnamespace = 'public'::regnamespace
    and not exists (select 1 from pg_depend d where d.objid = c.oid and d.deptype = 'e')
), lines as (
  select 'table' as kind, relname::text as name,
    relkind::text || relrowsecurity::text || coalesce(reloptions::text, '') || coalesce((select grants from acl where acl.oid = ours.oid and kind = 'rel'), '') as def
  from ours where relkind in ('r', 'v', 'm', 'p', 'S')
  union all
  select 'column', o.relname || '.' || a.attname,
    format_type(a.atttypid, a.atttypmod) || a.attnotnull::text || a.attidentity::text || a.attgenerated::text || coalesce(pg_get_expr(d.adbin, d.adrelid), '') || coalesce(a.attacl::text, '')
  from ours o join pg_attribute a on a.attrelid = o.oid and a.attnum > 0 and not a.attisdropped
  left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
  where o.relkind in ('r', 'v', 'm', 'p')
  union all
  select 'constraint', o.relname || '.' || c.conname, pg_get_constraintdef(c.oid) from ours o join pg_constraint c on c.conrelid = o.oid
  union all
  select 'index', indexname::text, indexdef from pg_indexes where schemaname = 'public'
  union all
  select 'view', viewname::text, definition from pg_views where schemaname = 'public' and viewname in (select relname from ours)
  union all
  select 'policy', schemaname || '.' || tablename || '.' || policyname, cmd || permissive || roles::text || coalesce(qual, '') || '|' || coalesce(with_check, '')
  from pg_policies where schemaname in ('public', 'storage')
  union all
  select 'trigger', o.relname || '.' || t.tgname, pg_get_triggerdef(t.oid) || t.tgenabled::text from ours o join pg_trigger t on t.tgrelid = o.oid and not t.tgisinternal
  union all
  select 'function', p.oid::regprocedure::text, pg_get_functiondef(p.oid) || coalesce((select grants from acl where acl.oid = p.oid and kind = 'fn'), '')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'p')
    and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  union all
  select 'job', jobname, schedule || command || active::text from cron.job
  union all
  select 'bucket', id, public::text || coalesce(file_size_limit::text, '') || coalesce(allowed_mime_types::text, '') from storage.buckets
)
select kind || ' ' || name || ' ' || left(md5(regexp_replace(regexp_replace(def, '--[^\n]*', '', 'g'), '\s+', ' ', 'g')), 10) as line
from lines order by kind collate "C", name collate "C";
