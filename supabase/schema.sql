-- FORMA shared database schema for Supabase
-- Run this file in Supabase Dashboard -> SQL Editor.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  role text not null default 'customer' check (role in ('customer', 'seller', 'admin')),
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  price numeric(12,2) not null check (price >= 0),
  category text not null default 'Інше',
  description text not null default '',
  image_url text not null default '',
  is_published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists products_published_created_idx
  on public.products (is_published, created_at desc);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  buyer_name text not null,
  buyer_phone text not null,
  delivery_address text not null,
  payment_method text not null default 'Готівкою під час отримання',
  items jsonb not null default '[]'::jsonb,
  total numeric(12,2) not null check (total >= 0),
  status text not null default 'new' check (status in ('new', 'processing', 'completed', 'cancelled')),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;

-- Profiles: users can read and update only their own profile.
drop policy if exists "Users can read own profile" on public.profiles;
create policy "Users can read own profile" on public.profiles
  for select to authenticated using (auth.uid() = id);
drop policy if exists "Users can update own display name" on public.profiles;
create policy "Users can update own display name" on public.profiles
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

-- Create a profile automatically whenever someone registers.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'name', ''));
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Everyone can see published products. Only approved sellers/admins can manage products.
drop policy if exists "Anyone can view published products" on public.products;
create policy "Anyone can view published products" on public.products
  for select to anon, authenticated
  using (is_published = true or owner_id = auth.uid());

drop policy if exists "Sellers can add products" on public.products;
create policy "Sellers can add products" on public.products
  for insert to authenticated
  with check (
    owner_id = auth.uid()
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  );

drop policy if exists "Owners and admins can update products" on public.products;
create policy "Owners and admins can update products" on public.products
  for update to authenticated
  using (
    owner_id = auth.uid()
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  )
  with check (
    owner_id = auth.uid()
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  );

drop policy if exists "Owners and admins can delete products" on public.products;
create policy "Owners and admins can delete products" on public.products
  for delete to authenticated
  using (
    owner_id = auth.uid()
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  );

-- Visitors may submit an order, but cannot read anyone's orders.
drop policy if exists "Visitors can submit orders" on public.orders;
create policy "Visitors can submit orders" on public.orders
  for insert to anon, authenticated
  with check (
    (user_id is null or user_id = auth.uid())
    and char_length(buyer_name) between 1 and 100
    and char_length(buyer_phone) between 3 and 40
    and char_length(delivery_address) between 1 and 300
    and jsonb_typeof(items) = 'array'
  );

-- Buyers can read their own orders; sellers/admins can read all orders.
drop policy if exists "Users can read own orders" on public.orders;
create policy "Users can read own orders" on public.orders
  for select to authenticated
  using (
    user_id = auth.uid()
    or exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  );

drop policy if exists "Sellers can update order status" on public.orders;
create policy "Sellers can update order status" on public.orders
  for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin')))
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin')));

-- Public product images bucket. Uploads are restricted to authenticated sellers/admins.
insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', true)
on conflict (id) do update set public = true;

drop policy if exists "Anyone can view product images" on storage.objects;
create policy "Anyone can view product images" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'product-images');

drop policy if exists "Sellers can upload product images" on storage.objects;
create policy "Sellers can upload product images" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'product-images'
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  );

drop policy if exists "Sellers can update product images" on storage.objects;
create policy "Sellers can update product images" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'product-images'
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  )
  with check (
    bucket_id = 'product-images'
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  );

drop policy if exists "Sellers can delete product images" on storage.objects;
create policy "Sellers can delete product images" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'product-images'
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('seller', 'admin'))
  );
