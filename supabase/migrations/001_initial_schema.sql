
-- Suken Beje (ሱቄን በእጄ) — initial multi-business database
-- Run this in a NEW Supabase project's SQL Editor.
-- This is a foundation migration, not a complete production accounting system.

create extension if not exists pgcrypto;

create type public.business_role as enum ('owner', 'admin', 'staff');
create type public.sale_status as enum ('completed', 'cancelled');
create type public.payment_method as enum ('cash', 'bank', 'telebirr', 'cbe_birr', 'credit', 'other');

create table public.businesses (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 1 and 120),
  preferred_language text not null default 'am' check (preferred_language in ('am','en')),
  currency_code text not null default 'ETB',
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  plan_code text not null default 'trial' check (plan_code in ('trial','starter','standard','premium')),
  subscription_status text not null default 'trial' check (subscription_status in ('trial','active','past_due','expired','cancelled')),
  subscription_ends_at timestamptz
);

create table public.business_members (
  business_id uuid not null references public.businesses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.business_role not null default 'staff',
  created_at timestamptz not null default now(),
  primary key (business_id, user_id)
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 160),
  sku text,
  category text,
  cost_price numeric(14,2) not null default 0 check (cost_price >= 0),
  selling_price numeric(14,2) not null default 0 check (selling_price >= 0),
  quantity numeric(14,3) not null default 0 check (quantity >= 0),
  low_stock_threshold numeric(14,3) not null default 0 check (low_stock_threshold >= 0),
  unit text not null default 'piece',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (business_id, sku)
);

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 160),
  phone text,
  notes text,
  created_at timestamptz not null default now()
);

create table public.sales (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  customer_id uuid references public.customers(id) on delete set null,
  receipt_number text not null,
  status public.sale_status not null default 'completed',
  payment_method public.payment_method not null default 'cash',
  subtotal numeric(14,2) not null default 0 check (subtotal >= 0),
  discount numeric(14,2) not null default 0 check (discount >= 0),
  total numeric(14,2) not null default 0 check (total >= 0),
  amount_paid numeric(14,2) not null default 0 check (amount_paid >= 0),
  notes text,
  sold_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (business_id, receipt_number),
  check (discount <= subtotal),
  check (amount_paid <= total)
);

create table public.sale_items (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  sale_id uuid not null references public.sales(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  quantity numeric(14,3) not null check (quantity > 0),
  unit_price numeric(14,2) not null check (unit_price >= 0),
  unit_cost numeric(14,2) not null default 0 check (unit_cost >= 0),
  line_total numeric(14,2) not null check (line_total >= 0)
);

create table public.customer_payments (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  customer_id uuid not null references public.customers(id) on delete restrict,
  sale_id uuid references public.sales(id) on delete set null,
  amount numeric(14,2) not null check (amount > 0),
  payment_method public.payment_method not null default 'cash',
  paid_at timestamptz not null default now(),
  notes text,
  created_by uuid references auth.users(id) on delete set null
);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 160),
  category text not null default 'other',
  amount numeric(14,2) not null check (amount > 0),
  expense_date date not null default current_date,
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index products_business_idx on public.products(business_id);
create index customers_business_idx on public.customers(business_id);
create index sales_business_date_idx on public.sales(business_id, sold_at desc);
create index sale_items_sale_idx on public.sale_items(sale_id);
create index expenses_business_date_idx on public.expenses(business_id, expense_date desc);
create index customer_payments_business_customer_idx on public.customer_payments(business_id, customer_id);

-- SECURITY DEFINER avoids recursive RLS evaluation on business_members.
create or replace function public.is_business_member(target_business uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.business_members m
    where m.business_id = target_business and m.user_id = auth.uid()
  );
$$;

create or replace function public.is_business_admin(target_business uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.business_members m
    where m.business_id = target_business
      and m.user_id = auth.uid()
      and m.role in ('owner','admin')
  );
$$;

alter table public.businesses enable row level security;
alter table public.business_members enable row level security;
alter table public.products enable row level security;
alter table public.customers enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.customer_payments enable row level security;
alter table public.expenses enable row level security;

create policy "members can view their businesses"
on public.businesses for select to authenticated
using (public.is_business_member(id));

create policy "authenticated users can create a business"
on public.businesses for insert to authenticated
with check (created_by = auth.uid());

create policy "business admins can update business settings"
on public.businesses for update to authenticated
using (public.is_business_admin(id))
with check (public.is_business_admin(id));

create policy "members can view business membership"
on public.business_members for select to authenticated
using (public.is_business_member(business_id));

create policy "creator can add themselves as owner"
on public.business_members for insert to authenticated
with check (
  user_id = auth.uid()
  and role = 'owner'
  and exists (
    select 1 from public.businesses b
    where b.id = business_id and b.created_by = auth.uid()
  )
);

create policy "admins can manage memberships"
on public.business_members for all to authenticated
using (public.is_business_admin(business_id))
with check (public.is_business_admin(business_id));

-- Standard business isolation for operational records.
do $$
declare t text;
begin
  foreach t in array array['products','customers','sales','sale_items','customer_payments','expenses']
  loop
    execute format(
      'create policy %I on public.%I for select to authenticated using (public.is_business_member(business_id))',
      t || '_members_select', t
    );
    execute format(
      'create policy %I on public.%I for insert to authenticated with check (public.is_business_member(business_id))',
      t || '_members_insert', t
    );
    execute format(
      'create policy %I on public.%I for update to authenticated using (public.is_business_member(business_id)) with check (public.is_business_member(business_id))',
      t || '_members_update', t
    );
    execute format(
      'create policy %I on public.%I for delete to authenticated using (public.is_business_admin(business_id))',
      t || '_admins_delete', t
    );
  end loop;
end $$;

-- Keep updated_at current for businesses and products.
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger businesses_updated_at
before update on public.businesses
for each row execute function public.set_updated_at();

create trigger products_updated_at
before update on public.products
for each row execute function public.set_updated_at();

-- NOTE: The app must validate that related customer/product/sale rows belong
-- to the same business. Use trusted server-side operations for sale creation,
-- stock changes, refunds and subscription/payment verification.
