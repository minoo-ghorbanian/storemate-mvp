-- Run in Supabase SQL Editor AFTER the images are deployed. Changes image_url only.
begin;
update public.products set image_url = 'images/products/milk-lowfat-1l.svg'
 where name = 'شیر کم‌چرب یک لیتری' and brand = 'دشت نمونه';
update public.products set image_url = 'images/products/yogurt-lowfat-900g.svg'
 where name = 'ماست کم‌چرب ۹۰۰ گرمی' and brand = 'دشت نمونه';
update public.products set image_url = 'images/products/white-cheese-400g.svg'
 where name = 'پنیر سفید ۴۰۰ گرمی' and brand = 'کوهپایه نمونه';
update public.products set image_url = 'images/products/doogh-1-5l.svg'
 where name = 'دوغ ۱٫۵ لیتری' and brand = 'کوهپایه نمونه';
update public.products set image_url = 'images/products/mineral-water-1-5l.svg'
 where name = 'آب‌معدنی ۱٫۵ لیتری' and brand = 'چشمه نمونه';
update public.products set image_url = 'images/products/orange-juice-1l.svg'
 where name = 'آب‌پرتقال یک لیتری' and brand = 'چشمه نمونه';
update public.products set image_url = 'images/products/vinegar-chips.svg'
 where name = 'چیپس سرکه‌ای' and brand = 'خوشه نمونه';
update public.products set image_url = 'images/products/plain-biscuit.svg'
 where name = 'بیسکویت ساده' and brand = 'خوشه نمونه';
update public.products set image_url = 'images/products/canned-pinto-beans.svg'
 where name = 'کنسرو لوبیا چیتی' and brand = 'باغچه نمونه';
update public.products set image_url = 'images/products/tomato-paste-800g.svg'
 where name = 'رب گوجه‌فرنگی ۸۰۰ گرمی' and brand = 'باغچه نمونه';
update public.products set image_url = 'images/products/cooking-oil-1-6l.svg'
 where name = 'روغن مایع ۱٫۶ لیتری' and brand = 'خرمن نمونه';
update public.products set image_url = 'images/products/dishwashing-liquid-1l.svg'
 where name = 'مایع ظرفشویی یک لیتری' and brand = 'پاکان نمونه';
commit;
-- Expect 12:
select count(*) from public.products where image_url like 'images/products/%';
