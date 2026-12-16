-- Suken Beje: grant authenticated users Data API access.
-- Row Level Security remains the authority for which rows each user can access.
-- No table access is granted to the anon role.

grant usage on schema public to authenticated;

grant select, insert, update, delete on
  public.businesses,
  public.business_members,
  public.products,
  public.customers,
  public.sales,
  public.sale_items,
  public.customer_payments,
  public.expenses
to authenticated;

revoke all on
  public.businesses,
  public.business_members,
  public.products,
  public.customers,
  public.sales,
  public.sale_items,
  public.customer_payments,
  public.expenses
from anon;

-- Do not grant access to auth/private schemas or expose service-role credentials.
