-- StoreMate security tests. Paste the WHOLE file into SQL Editor and click Run.
-- Needs buyer1@example.com, buyer2@example.com and admin@example.com (already made admin).
-- Test orders and stock changes are rolled back. (Order numbers may skip; that is normal.)

drop table if exists pg_temp.results;
create temp table results (n int, test text, result text);

do $$
declare
  b1 uuid; b2 uuid; ad uuid; pid bigint; price bigint; stock int;
  k uuid := gen_random_uuid(); r1 jsonb; r2 jsonb; oid uuid; c int;
  names text[] := '{}'; oks boolean[] := '{}';

  -- expected to FAIL: returns true only if the statement raises an error
  q text;
  procedure_ok boolean;
begin
  select id into b1 from auth.users where email = 'buyer1@example.com';
  select id into b2 from auth.users where email = 'buyer2@example.com';
  select id into ad from auth.users where email = 'admin@example.com';
  if b1 is null or b2 is null or ad is null then
    raise exception 'Create the three test users first';
  end if;
  if not exists (select 1 from private.admins where user_id = ad) then
    raise exception 'admin@example.com is not in private.admins yet';
  end if;
  select id, wholesale_price, available_stock into pid, price, stock
    from public.products where available_stock >= 5 order by id limit 1;

  begin  -- everything inside is undone at the end
    -- visitor (not logged in)
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    set local role anon;
    begin execute 'select 1 from public.products'; procedure_ok := false;
    exception when others then procedure_ok := true; end;
    names := names || 'Visitor cannot read the catalogue'::text; oks := oks || procedure_ok;

    foreach q in array array[
      'select * from public.orders',
      'select * from private.admins',
      'update public.products set wholesale_price = 1',
      'select public.place_order(gen_random_uuid(),''ab'',''ab'',''09000000000'',''1234567890'',''[]'')'
    ] loop
      begin execute q; procedure_ok := false;
      exception when others then procedure_ok := true; end;
      names := names || ('Visitor blocked: ' || left(q, 45)); oks := oks || procedure_ok;
    end loop;

    -- buyer 1
    reset role;
    perform set_config('request.jwt.claims',
      json_build_object('sub', b1, 'role', 'authenticated')::text, true);
    set local role authenticated;

    r1 := public.place_order(k, 'فروشگاه آزمایشی', 'خریدار نمونه', '۰۹۰۰۰۰۰۰۰۰۰',
            'تهران، خیابان نمونه، پلاک ۱',
            jsonb_build_array(jsonb_build_object('product_id', pid, 'quantity', 2, 'unit_price', 1)));
    oid := (r1 ->> 'order_id')::uuid;
    names := names || 'Total uses the server price, not the browser price'::text;
    oks := oks || ((r1 ->> 'total_amount')::bigint = price * 2);

    r2 := public.place_order(k, 'فروشگاه آزمایشی', 'خریدار نمونه', '09000000000',
            'تهران، خیابان نمونه، پلاک ۱',
            jsonb_build_array(jsonb_build_object('product_id', pid, 'quantity', 2)));
    select count(*) into c from public.orders where idempotency_key = k;
    names := names || 'Same key twice creates one order'::text;
    oks := oks || (c = 1 and r2 ->> 'order_id' = r1 ->> 'order_id' and (r2 ->> 'duplicate')::boolean);

    select available_stock into c from public.products where id = pid;
    names := names || 'Stock reduced exactly once'::text; oks := oks || (c = stock - 2);

    foreach q in array array['0', '-1', '1.5', '"two"', '9999'] loop
      begin
        perform public.place_order(gen_random_uuid(), 'فروشگاه', 'خریدار', '09000000000',
          'تهران، خیابان نمونه', format('[{"product_id":%s,"quantity":%s}]', pid, q)::jsonb);
        procedure_ok := false;
      exception when others then procedure_ok := true; end;
      names := names || ('Rejects quantity ' || q); oks := oks || procedure_ok;
    end loop;

    foreach q in array array[
      'insert into public.orders(buyer_id) values (auth.uid())',
      'update public.orders set total_amount = 1',
      'delete from public.order_items',
      'update public.products set available_stock = 9999',
      'insert into private.admins(user_id) values (auth.uid())',
      format('select public.update_order_status(%L, ''shipped'')', oid)
    ] loop
      begin execute q; procedure_ok := false;
      exception when others then procedure_ok := true; end;
      names := names || ('Buyer blocked: ' || left(q, 45)); oks := oks || procedure_ok;
    end loop;

    -- buyer 2
    reset role;
    perform set_config('request.jwt.claims',
      json_build_object('sub', b2, 'role', 'authenticated')::text, true);
    set local role authenticated;
    select count(*) into c from public.orders where id = oid;
    names := names || 'Buyer 2 cannot see buyer 1 order'::text; oks := oks || (c = 0);
    select count(*) into c from public.order_items where order_id = oid;
    names := names || 'Buyer 2 cannot see buyer 1 items'::text; oks := oks || (c = 0);

    -- administrator
    reset role;
    perform set_config('request.jwt.claims',
      json_build_object('sub', ad, 'role', 'authenticated')::text, true);
    set local role authenticated;
    select count(*) into c from public.orders where id = oid;
    names := names || 'Admin can see the order'::text; oks := oks || (c = 1);
    perform public.update_order_status(oid, 'cancelled');
    select available_stock into c from public.products where id = pid;
    names := names || 'Admin cancel returns the stock'::text; oks := oks || (c = stock);
    begin perform public.update_order_status(oid, 'shipped'); procedure_ok := false;
    exception when others then procedure_ok := true; end;
    names := names || 'Cancelled order cannot be shipped'::text; oks := oks || procedure_ok;

    reset role;
    raise exception 'UNDO_TEST_DATA';
  exception when others then
    if sqlerrm <> 'UNDO_TEST_DATA' then raise; end if;
  end;

  for c in 1 .. array_length(names, 1) loop
    insert into results values (c, names[c], case when oks[c] then 'PASS' else 'FAIL' end);
  end loop;
end;
$$;

select * from results order by n;
