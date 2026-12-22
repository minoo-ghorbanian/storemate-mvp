-- StoreMate - Stage 1: database schema
-- Run ONCE in Supabase SQL Editor on an empty project, then run seed.sql.
-- All money values are whole Iranian tomans (bigint).
-- The whole file runs in one transaction: if anything fails, nothing is created.

begin;

-- ---------------------------------------------------------------
-- 1. Administrators (private schema, not reachable from the API)
-- ---------------------------------------------------------------
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table private.admins (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table private.admins enable row level security;
revoke all on private.admins from public, anon, authenticated;

-- ---------------------------------------------------------------
-- 2. Tables
-- ---------------------------------------------------------------
create table public.products (
  id              bigint generated always as identity primary key,
  name            text    not null check (char_length(btrim(name)) between 2 and 120),
  brand           text    not null check (char_length(btrim(brand)) between 1 and 60),
  category        text    not null check (category in
                    ('لبنیات','نوشیدنی','تنقلات','کنسرو و کمپوت','مواد اولیه','شوینده و بهداشتی')),
  wholesale_price bigint  not null check (wholesale_price between 1 and 1000000000),
  retail_price    bigint  not null check (retail_price between 1 and 1000000000),
  available_stock integer not null default 0 check (available_stock >= 0),
  return_policy   text    not null default '' check (char_length(return_policy) <= 300),
  image_url       text    check (image_url is null or image_url ~ '^(https://|images/)'),
  created_at      timestamptz not null default now(),
  unique (name, brand)
);

create sequence public.order_number_seq start with 100001;

create table public.orders (
  id               uuid primary key default gen_random_uuid(),
  order_number     text not null unique
                     default ('SM-' || nextval('public.order_number_seq')::text),
  buyer_id         uuid not null references auth.users (id) on delete restrict,
  idempotency_key  uuid not null,
  store_name       text not null check (char_length(store_name) between 2 and 100),
  customer_name    text not null check (char_length(customer_name) between 2 and 100),
  phone            text not null check (phone ~ '^0[0-9]{10}$'),
  delivery_address text not null check (char_length(delivery_address) between 10 and 500),
  total_amount     bigint not null check (total_amount > 0),
  status           text not null default 'confirmed'
                     check (status in ('confirmed','shipped','delivered','cancelled')),
  created_at       timestamptz not null default now(),
  unique (buyer_id, idempotency_key)
);
alter sequence public.order_number_seq owned by public.orders.order_number;
create index orders_created_at_idx on public.orders (created_at desc);

create table public.order_items (
  id           bigint generated always as identity primary key,
  order_id     uuid    not null references public.orders (id) on delete cascade,
  product_id   bigint  not null references public.products (id) on delete restrict,
  product_name text    not null,
  quantity     integer not null check (quantity > 0),
  unit_price   bigint  not null check (unit_price > 0),
  subtotal     bigint  not null check (subtotal = unit_price * quantity),
  unique (order_id, product_id)
);
create index order_items_product_id_idx on public.order_items (product_id);

-- ---------------------------------------------------------------
-- 3. Admin check
-- ---------------------------------------------------------------
create function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from private.admins a where a.user_id = (select auth.uid()));
$$;

-- ---------------------------------------------------------------
-- 4. Permissions and Row Level Security
--    Browsers may only READ. All writes go through the functions below.
-- ---------------------------------------------------------------
revoke all on public.products, public.orders, public.order_items from public, anon, authenticated;
revoke all on sequence public.order_number_seq from public, anon, authenticated;

grant usage  on schema public to anon, authenticated;
grant select on public.products to anon, authenticated;
grant select on public.orders, public.order_items to authenticated;

alter table public.products    enable row level security;
alter table public.orders      enable row level security;
alter table public.order_items enable row level security;

create policy "catalogue is public"
  on public.products for select
  to anon, authenticated
  using (true);

create policy "buyer reads own orders, admin reads all"
  on public.orders for select
  to authenticated
  using (buyer_id = (select auth.uid()) or (select public.is_admin()));

-- The inner query is itself filtered by the orders policy above.
create policy "items follow their order"
  on public.order_items for select
  to authenticated
  using (exists (select 1 from public.orders o where o.id = order_items.order_id));

-- ---------------------------------------------------------------
-- 5. place_order: the only way to create an order
-- ---------------------------------------------------------------
create function public.place_order(
  p_idempotency_key  uuid,
  p_store_name       text,
  p_customer_name    text,
  p_phone            text,
  p_delivery_address text,
  p_items            jsonb      -- [{"product_id": 1, "quantity": 3}, ...]
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_order   public.orders;
  v_store   text := btrim(coalesce(p_store_name, ''));
  v_name    text := btrim(coalesce(p_customer_name, ''));
  v_address text := btrim(coalesce(p_delivery_address, ''));
  v_phone   text;
  v_item    jsonb;
  v_ids     bigint[] := '{}';
  v_qtys    integer[] := '{}';
  v_total   bigint := 0;
  v_row     record;
begin
  if v_uid is null or coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    raise exception 'NOT_AUTHENTICATED' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'MISSING_IDEMPOTENCY_KEY';
  end if;

  -- Two identical clicks arriving together wait for each other here.
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text || p_idempotency_key::text, 0));

  select * into v_order from public.orders
   where buyer_id = v_uid and idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object(
      'order_id', v_order.id, 'order_number', v_order.order_number,
      'total_amount', v_order.total_amount, 'status', v_order.status,
      'created_at', v_order.created_at, 'duplicate', true);
  end if;

  -- Accept Persian and Arabic digits in the phone number.
  v_phone := translate(btrim(coalesce(p_phone, '')),
                       '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩ -', '01234567890123456789');

  if char_length(v_store) not between 2 and 100 then raise exception 'INVALID_STORE_NAME'; end if;
  if char_length(v_name)  not between 2 and 100 then raise exception 'INVALID_CUSTOMER_NAME'; end if;
  if v_phone !~ '^0[0-9]{10}$' then raise exception 'INVALID_PHONE'; end if;
  if char_length(v_address) not between 10 and 500 then raise exception 'INVALID_ADDRESS'; end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'INVALID_ITEMS';
  end if;
  if jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'INVALID_ITEMS';
  end if;

  -- Only product_id and quantity are read. Any price sent by the browser is ignored.
  for v_item in select value from jsonb_array_elements(p_items) loop
    if jsonb_typeof(v_item) <> 'object'
       or coalesce(v_item ->> 'product_id', '') !~ '^[1-9][0-9]{0,11}$' then
      raise exception 'INVALID_ITEMS';
    end if;
    if coalesce(v_item ->> 'quantity', '') !~ '^[1-9][0-9]{0,3}$' then
      raise exception 'INVALID_QUANTITY';
    end if;
    if (v_item ->> 'product_id')::bigint = any (v_ids) then
      raise exception 'DUPLICATE_PRODUCT';
    end if;
    v_ids  := v_ids  || (v_item ->> 'product_id')::bigint;
    v_qtys := v_qtys || (v_item ->> 'quantity')::integer;
  end loop;

  -- Lock the product rows (always in id order, to avoid deadlocks).
  perform 1 from public.products where id = any (v_ids) order by id for update;

  for v_row in
    select t.pid, t.qty, p.id, p.wholesale_price, p.available_stock
      from unnest(v_ids, v_qtys) as t(pid, qty)
      left join public.products p on p.id = t.pid
  loop
    if v_row.id is null then
      raise exception 'PRODUCT_NOT_FOUND' using detail = v_row.pid::text;
    end if;
    if v_row.available_stock < v_row.qty then
      raise exception 'INSUFFICIENT_STOCK' using detail = v_row.pid::text;
    end if;
    v_total := v_total + v_row.wholesale_price * v_row.qty;
  end loop;

  insert into public.orders
    (buyer_id, idempotency_key, store_name, customer_name, phone, delivery_address, total_amount)
  values
    (v_uid, p_idempotency_key, v_store, v_name, v_phone, v_address, v_total)
  returning * into v_order;

  insert into public.order_items
    (order_id, product_id, product_name, quantity, unit_price, subtotal)
  select v_order.id, p.id, p.name || ' - ' || p.brand, t.qty,
         p.wholesale_price, p.wholesale_price * t.qty
    from unnest(v_ids, v_qtys) as t(pid, qty)
    join public.products p on p.id = t.pid;

  update public.products p
     set available_stock = p.available_stock - t.qty
    from unnest(v_ids, v_qtys) as t(pid, qty)
   where p.id = t.pid;

  return jsonb_build_object(
    'order_id', v_order.id, 'order_number', v_order.order_number,
    'total_amount', v_order.total_amount, 'status', v_order.status,
    'created_at', v_order.created_at, 'duplicate', false);
end;
$$;

-- ---------------------------------------------------------------
-- 6. update_order_status: administrators only
--    confirmed -> shipped -> delivered, or confirmed -> cancelled (restocks)
-- ---------------------------------------------------------------
create function public.update_order_status(p_order_id uuid, p_status text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old text;
begin
  if not public.is_admin() then
    raise exception 'NOT_ADMIN' using errcode = '42501';
  end if;

  select status into v_old from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'ORDER_NOT_FOUND';
  end if;

  if not coalesce(
       (v_old = 'confirmed' and p_status in ('shipped','cancelled'))
    or (v_old = 'shipped'   and p_status = 'delivered'), false) then
    raise exception 'INVALID_STATUS_CHANGE';
  end if;

  if p_status = 'cancelled' then
    perform 1 from public.products
      where id in (select product_id from public.order_items where order_id = p_order_id)
      order by id for update;
    update public.products p
       set available_stock = p.available_stock + i.quantity
      from public.order_items i
     where i.order_id = p_order_id and p.id = i.product_id;
  end if;

  update public.orders set status = p_status where id = p_order_id;
  return p_status;
end;
$$;

revoke all on function public.is_admin() from public, anon, authenticated;
revoke all on function public.place_order(uuid,text,text,text,text,jsonb) from public, anon, authenticated;
revoke all on function public.update_order_status(uuid,text) from public, anon, authenticated;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.place_order(uuid,text,text,text,text,jsonb) to authenticated;
grant execute on function public.update_order_status(uuid,text) to authenticated;

commit;
