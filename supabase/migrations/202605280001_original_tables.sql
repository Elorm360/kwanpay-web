-- The first tables, made in the Supabase dashboard before migrations were
-- kept. Written down on 2026-12-30 so the database can be rebuilt from this
-- folder. This is how they looked before 202608120001; later files change
-- them. It does nothing where the tables already exist.

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text,
  email text,
  phone text,
  country text,
  avatar_url text,
  wallet_address text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table if not exists public.wallets (
  id uuid primary key references auth.users (id) on delete cascade,
  wallet_id text not null unique,
  balance numeric(18, 2) not null default 0,
  status text not null default 'Active',
  created_at timestamptz default timezone('utc', now()),
  updated_at timestamptz default timezone('utc', now()),
  currency text not null default 'USD'
);

create table if not exists public.transactions (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.wallets (id) on delete cascade,
  type text not null,
  amount numeric(18, 2) not null,
  currency text not null default 'USD',
  status text not null default 'Pending',
  description text,
  created_at timestamptz default timezone('utc', now())
);

create table if not exists public.early_access (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  full_name text not null,
  email text not null,
  country text not null,
  role text not null
);

create table if not exists public.waitlist (
  id bigint generated always as identity primary key,
  created_at timestamptz default now(),
  full_name text not null,
  email text not null,
  country text,
  user_type text,
  company text,
  message text
);

create table if not exists public.demo_requests (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  full_name text not null,
  email text not null,
  country text not null,
  user_type text not null,
  company text,
  message text not null
);

create table if not exists public.listings (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  location text,
  price_per_night integer,
  image_url text,
  created_at timestamp default now()
);

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null default gen_random_uuid(),
  full_name text,
  email text,
  phone text,
  check_in date,
  check_out date,
  guests bigint,
  status text
);

alter table public.profiles enable row level security;
alter table public.wallets enable row level security;
alter table public.transactions enable row level security;
alter table public.early_access enable row level security;
alter table public.waitlist enable row level security;
alter table public.demo_requests enable row level security;
alter table public.listings enable row level security;
alter table public.bookings enable row level security;

do $$
begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'early_access') then
    create policy "Anyone can join waitlist" on public.early_access for insert with check (true);
  end if;
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'listings') then
    create policy "Enable read access for all users" on public.listings for select using (true);
    create policy "Public can read listings" on public.listings for select using (true);
  end if;
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'bookings') then
    create policy "Allow public booking inserts" on public.bookings for insert with check (true);
  end if;
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'demo_requests') then
    create policy "Anyone can submit demo request" on public.demo_requests for insert with check (true);
  end if;
end
$$;

insert into storage.buckets (id, name, public)
values ('listing - images', 'listing - images', false)
on conflict (id) do nothing;
