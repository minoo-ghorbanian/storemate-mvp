-- StoreMate migration 001: the wholesale catalogue is readable only after sign-in.
-- Safe to run more than once. Changes permissions only; no data or functions are touched.
begin;

revoke select on public.products from anon;
grant  select on public.products to authenticated;

drop policy if exists "catalogue is public" on public.products;
drop policy if exists "signed-in users read catalogue" on public.products;
create policy "signed-in users read catalogue"
  on public.products for select
  to authenticated
  using (not coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false));

commit;
