-- In-app feedback from testers: what they hit, where, on which build.
-- The app sends it with submit_app_feedback(); the admin area reads and
-- marks it done with the service role. Testers never read anyone's
-- feedback, including their own (it may hold notes from the team).

create table if not exists public.app_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('problem', 'idea', 'other')),
  message text not null check (length(trim(message)) between 3 and 2000),
  screen text check (screen is null or length(screen) <= 80),
  app_version text check (app_version is null or length(app_version) <= 40),
  device text check (device is null or length(device) <= 120),
  status text not null default 'new' check (status in ('new', 'done')),
  admin_note text check (admin_note is null or length(admin_note) <= 1000),
  created_at timestamptz not null default now(),
  handled_at timestamptz
);

create index if not exists app_feedback_created_at_idx on public.app_feedback (created_at desc);
create index if not exists app_feedback_user_id_idx on public.app_feedback (user_id);

alter table public.app_feedback enable row level security;
-- No policies: the app writes through submit_app_feedback, the admin area
-- through the service role.

comment on table public.app_feedback is
  'Feedback sent from the app (Profile > Send feedback). Read in the admin area.';

-- Saves feedback from the signed-in person. At most 20 a day each, so a
-- stuck button can't flood the list.
create or replace function public.submit_app_feedback(
  p_kind text,
  p_message text,
  p_screen text default null,
  p_app_version text default null,
  p_device text default null
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  caller uuid := auth.uid();
  new_id uuid;
begin
  if caller is null then
    raise exception 'Sign in to send feedback';
  end if;
  if (select count(*) from public.app_feedback
      where user_id = caller and created_at > now() - interval '1 day') >= 20 then
    raise exception 'Thanks, we have plenty from you today. Try again tomorrow.';
  end if;
  if length(trim(coalesce(p_message, ''))) < 3 then
    raise exception 'Tell us a little more';
  end if;

  insert into public.app_feedback (user_id, kind, message, screen, app_version, device)
  values (
    caller,
    coalesce(nullif(p_kind, ''), 'other'),
    left(trim(p_message), 2000),
    left(nullif(trim(coalesce(p_screen, '')), ''), 80),
    left(nullif(trim(coalesce(p_app_version, '')), ''), 40),
    left(nullif(trim(coalesce(p_device, '')), ''), 120)
  )
  returning id into new_id;
  return new_id;
end;
$function$;

revoke all on function public.submit_app_feedback(text, text, text, text, text) from public, anon;
grant execute on function public.submit_app_feedback(text, text, text, text, text) to authenticated, service_role;
