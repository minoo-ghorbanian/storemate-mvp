# StoreMate - project context

Persian RTL B2B grocery procurement MVP for independent grocery store owners (university IT project).
Demo flow: catalogue -> cart -> checkout -> confirmed request -> admin.

## Stack
Single-file `index.html` (vanilla HTML/CSS/JS), Supabase (Auth, PostgreSQL), Netlify, GitHub. No build step.
Only the Supabase publishable key is in the frontend. Access is enforced by RLS.

## Public and private
Signed-out visitors see a static landing page and login only; no database queries are made.
Sign-up is disabled (accounts are created in Supabase). The app renders only with a Supabase session.
The landing page is static. Sample data in the HTML source is not secret; database data is protected by RLS.

## Database (schema.sql, seed.sql, then migration_001_private_catalogue.sql)
The migration removes anonymous read access to products.
- Tables: products, orders, order_items, private.admins
- RPCs: is_admin(), place_order(...), update_order_status(order_id, status)
- Status values: confirmed, shipped, delivered, cancelled
  (UI labels: ثبت‌شده، در حال پیگیری، بسته‌شده، لغوشده)
- confirmed -> shipped -> delivered; confirmed -> cancelled (returns stock)

## Stored in the database
Login, supplier catalogue and stock, purchase requests and their items, request status.

## Browser only (prototype)
Cart, store inventory, expiry and return reminders, brand advisor, settings, store profile.
Daily sales (below). Initial inventory is sample data. Barcode scanning and the assistant are simulated.

## Daily sales (فروش روزانه)
Records sales from the store's own inventory (`S.products`). Never touches supplier stock or Supabase.

Storage key `storemate.sales.v1`:
`{v:1, invoices:[{id, date, createdAt, lines:[{pid, name, qty, price, cost}], expenses:[{id, title, amount, desc}]}]}`
Money is integer tomans. `price` and `cost` are snapshots taken at the time of sale.
`S.saleOps[invoiceId]` (in `storemate.demo.v1`) is written together with the stock change. A temporary
`state` field (pending/deleting) lets an interrupted save or delete be completed or rolled back on load.

Revenue = sum(qty*price); COGS = sum(qty*cost); gross = revenue-COGS; net = gross-expenses.
Dashboard and Reports show recorded sales. The "estimated gross profit" card is still based on current inventory.

Limits: one browser only, shared by all accounts on it, not synced or backed up. No invoice editing
(delete and re-enter). Date picker is Gregorian with a Persian date shown. Resetting demo data keeps
invoices; deleting one made before the reset does not change stock.

## Would need external services (not built)
Phone OTP (SMS provider), payments, real supplier integration and delivery, notifications, real AI.

## Limits
No sign-up screen (test accounts are created in Supabase). No buyer order-history page.
Admin list shows the latest 1000 requests. Product cards show category icons, not packaging.

## Testing status
78 browser checks and 24 security tests passed against local PostgreSQL with a stand-in for the Supabase client.
Not yet verified against the live Supabase project or Netlify.
