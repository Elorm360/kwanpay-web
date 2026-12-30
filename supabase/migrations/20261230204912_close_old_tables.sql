-- Four tables from the first website. Nothing uses them, but visitors could
-- still add bookings and demo requests, and read the listings. The rows are
-- kept; only the server can reach them now.
drop policy if exists "Allow public booking inserts" on public.bookings;
drop policy if exists "Anyone can submit demo request" on public.demo_requests;
drop policy if exists "Anyone can join waitlist" on public.early_access;
drop policy if exists "Enable read access for all users" on public.listings;
drop policy if exists "Public can read listings" on public.listings;

revoke all on public.bookings, public.demo_requests, public.early_access, public.listings
from public, anon, authenticated;
