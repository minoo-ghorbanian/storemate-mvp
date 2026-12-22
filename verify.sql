-- Read-only checks. Highlight ONE query and click Run (the editor shows one result at a time).

-- 1) Expect 12 products
select count(*) as products from public.products;

-- 2) Catalogue
select id, name, brand, category, wholesale_price, retail_price, available_stock
from public.products order by id;

-- 3) Expect rowsecurity = true on all four rows
select schemaname, tablename, rowsecurity from pg_tables
where (schemaname, tablename) in
  (('public','products'),('public','orders'),('public','order_items'),('private','admins'));

-- 4) Expect exactly three policies, all SELECT
select tablename, policyname, cmd, roles from pg_policies
where schemaname = 'public' order by tablename;

-- 5) Expect only SELECT rows (anon: products only)
select grantee, table_name, privilege_type from information_schema.role_table_grants
where table_schema = 'public' and table_name in ('products','orders','order_items')
  and grantee in ('anon','authenticated')
order by grantee, table_name;

-- 6) Expect one row: your admin email
select u.email from private.admins a join auth.users u on u.id = a.user_id;

-- 7) After real orders: difference must be 0 on every row
select o.order_number, o.status, o.total_amount,
       o.total_amount - sum(i.subtotal) as difference
from public.orders o join public.order_items i on i.order_id = o.id
group by o.id order by o.created_at desc;
