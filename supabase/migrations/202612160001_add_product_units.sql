alter table public.products add column if not exists unit text not null default 'pcs';

alter table public.products
  add constraint products_unit_allowed
  check (unit in ('pcs', 'kg', 'g', 'L', 'ml'));
