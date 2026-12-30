-- Row-level security already decides which rows people see. This is the
-- second lock: visitors and signed-in people keep only the table rights the
-- app and website use, and anything created later starts closed.

-- Visitors who are not signed in.
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon, authenticated;
grant select on public.listings to anon;
grant insert on public.bookings, public.demo_requests to anon;

-- Signed-in people: reading stays, limited by row-level security.
revoke insert, update, delete, truncate, references, trigger, maintain
  on all tables in schema public from authenticated;
grant insert, update, delete on public.payment_methods, public.withdrawal_methods to authenticated;
grant insert, update on public.profiles to authenticated;
grant insert on public.wallets to authenticated;
grant insert on public.bookings, public.demo_requests to authenticated;

-- Only the server uses these.
revoke select on public.app_feedback, public.beta_test_money_grants, public.bookings,
  public.demo_requests, public.rate_limits, public.sponsored_activations, public.waitlist
from authenticated;

-- New tables, sequences and functions start closed. A migration that adds
-- something for the app must grant it on purpose.
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke execute on functions from anon, authenticated;
alter default privileges revoke execute on functions from public;
