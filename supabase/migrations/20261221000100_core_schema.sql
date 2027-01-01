create extension if not exists pgcrypto with schema extensions;

create type public.app_role as enum ('customer', 'admin');
create type public.order_status as enum ('pending', 'confirmed', 'out_for_delivery', 'completed', 'failed_delivery', 'rejected', 'cancelled');
create type public.payment_status as enum ('not_required', 'awaiting_payment', 'submitted', 'verified', 'not_found', 'refunded');
create type public.revision_status as enum ('pending', 'accepted', 'declined', 'superseded');
create type public.refund_status as enum ('requested', 'approved', 'declined', 'paid');
create type public.reservation_status as enum ('reserved', 'released', 'consumed');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  phone text not null unique,
  language text not null default 'en' check (language in ('en','am','om')),
  phone_verified boolean not null default false,
  promo_opt_in boolean not null default true,
  created_at timestamptz not null default now()
);
create table public.user_roles (user_id uuid not null references auth.users(id) on delete cascade, role public.app_role not null, primary key(user_id,role));
create table public.addresses (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id), label text, city text not null, description text not null, latitude double precision, longitude double precision, is_default boolean not null default false, created_at timestamptz not null default now());
create table public.categories (id uuid primary key default gen_random_uuid(), name text not null, name_am text, name_om text, sort_order integer not null default 0, visible boolean not null default true, created_at timestamptz not null default now());
create table public.products (id uuid primary key default gen_random_uuid(), category_id uuid references public.categories(id), name text not null, description text not null default '', image_path text, price_birr integer not null check(price_birr>=0), old_price_birr integer, own_stock_enabled boolean not null default false, own_stock_qty integer check(own_stock_qty is null or own_stock_qty>=0), active boolean not null default true, featured boolean not null default false, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table public.orders (id uuid primary key default gen_random_uuid(), order_number bigint generated always as identity unique, customer_id uuid not null references auth.users(id), address_id uuid references public.addresses(id), city text not null, address_snapshot text not null, latitude double precision, longitude double precision, location_missing boolean not null default false, payment_option text not null check(payment_option in ('call_confirm','cod_deposit')), status public.order_status not null default 'pending', subtotal_birr integer not null check(subtotal_birr>=0), delivery_fee_birr integer not null default 0 check(delivery_fee_birr>=0), total_birr integer not null check(total_birr>=0), deposit_required boolean not null default false, deposit_amount_birr integer not null default 0 check(deposit_amount_birr>=0), payment_state public.payment_status not null default 'not_required', current_revision integer not null default 0, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table public.order_items (id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id), product_id uuid references public.products(id) on delete set null, name_snapshot text not null, unit_price_birr integer not null check(unit_price_birr>=0), quantity integer not null check(quantity>0));
create table public.stock_reservations (id uuid primary key default gen_random_uuid(), order_item_id uuid not null unique references public.order_items(id), product_id uuid not null references public.products(id), quantity integer not null check(quantity>0), status public.reservation_status not null default 'reserved', created_at timestamptz not null default now(), resolved_at timestamptz);
create table public.order_revisions (id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id), revision_no integer not null, reason text not null, proposed_items jsonb not null, proposed_total_birr integer not null check(proposed_total_birr>=0), status public.revision_status not null default 'pending', created_by uuid not null references auth.users(id), created_at timestamptz not null default now(), decided_at timestamptz, unique(order_id,revision_no));
create table public.payment_submissions (id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id), amount_birr integer not null check(amount_birr>0), method text not null check(method in ('telebirr','cbe','other')), reference text, evidence_path text, submitted_at timestamptz not null default now(), transaction_paid_at timestamptz, verified_at timestamptz, verified_by uuid references auth.users(id), state public.payment_status not null default 'submitted');
create table public.refunds (id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id), amount_birr integer not null check(amount_birr>0), reason text not null, status public.refund_status not null default 'requested', destination text, reference text, created_by uuid not null references auth.users(id), handled_by uuid references auth.users(id), paid_at timestamptz, created_at timestamptz not null default now());
create table public.order_events (id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id), actor uuid references auth.users(id), event_type text not null, reason text, details jsonb not null default '{}', created_at timestamptz not null default now());
create table public.notifications (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id), kind text not null check(kind in ('order','payment','refund','promo')), title text not null, body text not null, target text, read_at timestamptz, created_at timestamptz not null default now());
create table public.app_settings (key text primary key, value jsonb not null, updated_at timestamptz not null default now());

create index orders_customer_created_idx on public.orders(customer_id, created_at desc);
create index orders_status_created_idx on public.orders(status, created_at desc);
create index order_events_order_idx on public.order_events(order_id, created_at);
create index products_category_active_idx on public.products(category_id, active);

create function public.is_admin() returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from public.user_roles where user_id=auth.uid() and role='admin') $$;
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.addresses enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.stock_reservations enable row level security;
alter table public.order_revisions enable row level security;
alter table public.payment_submissions enable row level security;
alter table public.refunds enable row level security;
alter table public.order_events enable row level security;
alter table public.notifications enable row level security;
alter table public.app_settings enable row level security;

create policy "profile own or admin" on public.profiles for select using(id=auth.uid() or public.is_admin());
create policy "profile update own or admin" on public.profiles for update using(id=auth.uid() or public.is_admin()) with check(id=auth.uid() or public.is_admin());
create policy "role admin read" on public.user_roles for select using(user_id=auth.uid() or public.is_admin());
create policy "address own or admin" on public.addresses for all using(user_id=auth.uid() or public.is_admin()) with check(user_id=auth.uid() or public.is_admin());
create policy "visible catalog read" on public.categories for select using(visible or public.is_admin());
create policy "admin category write" on public.categories for all using(public.is_admin()) with check(public.is_admin());
create policy "active catalog read" on public.products for select using((active and exists(select 1 from public.categories c where c.id=category_id and c.visible)) or public.is_admin());
create policy "admin product write" on public.products for all using(public.is_admin()) with check(public.is_admin());
create policy "order own or admin" on public.orders for select using(customer_id=auth.uid() or public.is_admin());
-- Orders are created only through place_order(), which snapshots server prices.
create policy "admin order update" on public.orders for update using(public.is_admin()) with check(public.is_admin());
create policy "order item own or admin" on public.order_items for select using(exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or public.is_admin())));
create policy "admin order item writes" on public.order_items for all using(public.is_admin()) with check(public.is_admin());
create policy "admin stock reservation read" on public.stock_reservations for select using(public.is_admin());
create policy "revision own or admin read" on public.order_revisions for select using(exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or public.is_admin())));
create policy "admin revision create" on public.order_revisions for insert with check(public.is_admin());
-- Revision responses use accept_current_revision() so stale revisions cannot be accepted.
create policy "payment own or admin" on public.payment_submissions for select using(exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or public.is_admin())));
-- Customer payment attempts are added only through submit_deposit().
create policy "admin payment verify" on public.payment_submissions for update using(public.is_admin()) with check(public.is_admin());
create policy "refund own or admin" on public.refunds for select using(exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or public.is_admin())));
create policy "refund customer request" on public.refunds for insert with check(exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid()));
create policy "admin refund update" on public.refunds for update using(public.is_admin()) with check(public.is_admin());
create policy "event own or admin" on public.order_events for select using(exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or public.is_admin())));
create policy "event insert authenticated" on public.order_events for insert with check(exists(select 1 from public.orders o where o.id=order_id and (o.customer_id=auth.uid() or public.is_admin())));
create policy "notification own" on public.notifications for select using(user_id=auth.uid());
create policy "notification update own" on public.notifications for update using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "settings read" on public.app_settings for select using(true);
create policy "settings admin write" on public.app_settings for all using(public.is_admin()) with check(public.is_admin());
insert into public.app_settings(key,value) values ('deposit_threshold_birr','2000'),('deposit_percent','20'),('fixed_deposit_birr','500'),('refund_window_minutes','60') on conflict(key) do nothing;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('product-images','product-images',true,10485760,array['image/jpeg','image/png','image/webp']),('payment-evidence','payment-evidence',false,10485760,array['image/jpeg','image/png','image/webp']) on conflict(id) do nothing;
create policy "public product images read" on storage.objects for select using(bucket_id='product-images');
create policy "admin product images write" on storage.objects for all using(bucket_id='product-images' and public.is_admin()) with check(bucket_id='product-images' and public.is_admin());
create policy "evidence owner/admin read" on storage.objects for select using(bucket_id='payment-evidence' and (public.is_admin() or (storage.foldername(name))[1]=auth.uid()::text));
create policy "evidence owner upload" on storage.objects for insert with check(bucket_id='payment-evidence' and (storage.foldername(name))[1]=auth.uid()::text);

create function public.accept_current_revision(p_order uuid,p_revision integer,p_accept boolean) returns void language plpgsql security definer set search_path=public as $$
declare v_customer uuid; v_current integer;
begin
 select customer_id,current_revision into v_customer,v_current from public.orders where id=p_order for update;
 if v_customer is distinct from auth.uid() then raise exception 'Order unavailable'; end if;
 if p_revision<>v_current then raise exception 'Revision is stale'; end if;
 update public.order_revisions set status=case when p_accept then 'accepted'::public.revision_status else 'declined'::public.revision_status end,decided_at=now() where order_id=p_order and revision_no=p_revision and status='pending';
 if not found then raise exception 'Revision unavailable'; end if;
 insert into public.order_events(order_id,actor,event_type) values(p_order,auth.uid(),case when p_accept then 'revision_accepted' else 'revision_declined' end);
end $$;
revoke all on function public.accept_current_revision(uuid,integer,boolean) from public;
grant execute on function public.accept_current_revision(uuid,integer,boolean) to authenticated;

create function public.place_order(p_city text,p_address text,p_lat double precision,p_lng double precision,p_payment_option text,p_items jsonb) returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_subtotal integer:=0; v_deposit integer:=0; v_threshold integer; v_fixed integer; v_percent integer; v_qty integer; v_product public.products%rowtype; v_item jsonb;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 if p_city is null or btrim(p_city)='' or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'City and cart are required'; end if;
 if p_payment_option not in ('call_confirm','cod_deposit') then raise exception 'Invalid payment option'; end if;
 for v_item in select * from jsonb_array_elements(p_items) loop
  v_qty:=(v_item->>'quantity')::integer;
  if v_qty<1 or v_qty>99 then raise exception 'Invalid quantity'; end if;
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and active for share;
  if not found then raise exception 'Product unavailable'; end if;
  v_subtotal:=v_subtotal+v_product.price_birr*v_qty;
 end loop;
 select (value#>>'{}')::integer into v_threshold from public.app_settings where key='deposit_threshold_birr';
 select (value#>>'{}')::integer into v_fixed from public.app_settings where key='fixed_deposit_birr';
 select (value#>>'{}')::integer into v_percent from public.app_settings where key='deposit_percent';
 if p_payment_option='cod_deposit' then if v_subtotal<v_threshold then v_deposit:=least(v_subtotal,v_fixed); else v_deposit:=least(v_subtotal,((v_subtotal*v_percent+99)/100+9)/10*10); end if; end if;
 insert into public.orders(customer_id,city,address_snapshot,latitude,longitude,location_missing,payment_option,subtotal_birr,total_birr,deposit_required,deposit_amount_birr,payment_state)
 values(auth.uid(),p_city,coalesce(p_address,''),p_lat,p_lng,coalesce(btrim(p_address),'')='',p_payment_option,v_subtotal,v_subtotal,p_payment_option='cod_deposit',v_deposit,case when p_payment_option='cod_deposit' then 'awaiting_payment'::public.payment_status else 'not_required'::public.payment_status end) returning id into v_id;
 for v_item in select * from jsonb_array_elements(p_items) loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and active;
  insert into public.order_items(order_id,product_id,name_snapshot,unit_price_birr,quantity) values(v_id,v_product.id,v_product.name,v_product.price_birr,(v_item->>'quantity')::integer);
 end loop;
 insert into public.order_events(order_id,actor,event_type) values(v_id,auth.uid(),'order_submitted');
 return v_id;
end $$;
revoke all on function public.place_order(text,text,double precision,double precision,text,jsonb) from public;
grant execute on function public.place_order(text,text,double precision,double precision,text,jsonb) to authenticated;

create function public.admin_confirm_order(p_order uuid) returns void language plpgsql security definer set search_path=public as $$
declare o public.orders%rowtype; i record; v_qty integer;
begin
 if not public.is_admin() then raise exception 'Admin only'; end if;
 select * into o from public.orders where id=p_order for update;
 if not found or o.status<>'pending' then raise exception 'Order is not pending'; end if;
 if o.current_revision>0 and not exists(select 1 from public.order_revisions where order_id=p_order and revision_no=o.current_revision and status='accepted') then raise exception 'Current revision requires customer acceptance'; end if;
 for i in select oi.id as item_id,oi.product_id,oi.quantity,p.own_stock_enabled,p.own_stock_qty from public.order_items oi join public.products p on p.id=oi.product_id where oi.order_id=p_order for update of p loop
  if i.own_stock_enabled then
   if i.own_stock_qty<i.quantity then raise exception 'Own stock unavailable for %',i.product_id; end if;
   update public.products set own_stock_qty=own_stock_qty-i.quantity,updated_at=now() where id=i.product_id;
   insert into public.stock_reservations(order_item_id,product_id,quantity) values(i.item_id,i.product_id,i.quantity);
  end if;
 end loop;
 update public.orders set status='confirmed',updated_at=now() where id=p_order;
 insert into public.order_events(order_id,actor,event_type) values(p_order,auth.uid(),'confirmed');
 insert into public.notifications(user_id,kind,title,body,target) values(o.customer_id,'order','Order confirmed','Rafi confirmed your order.',p_order::text);
end $$;
revoke all on function public.admin_confirm_order(uuid) from public;
grant execute on function public.admin_confirm_order(uuid) to authenticated;

create function public.admin_update_order_status(p_order uuid,p_next public.order_status,p_reason text default null) returns void language plpgsql security definer set search_path=public as $$
declare o public.orders%rowtype; v_item record;
begin
 if not public.is_admin() then raise exception 'Admin only'; end if;
 select * into o from public.orders where id=p_order for update;
 if not found then raise exception 'Order unavailable'; end if;
 if not ((o.status='confirmed' and p_next='out_for_delivery') or (o.status='out_for_delivery' and p_next in ('completed','failed_delivery'))) then raise exception 'Invalid order status transition'; end if;
 if p_next='failed_delivery' and coalesce(btrim(p_reason),'')='' then raise exception 'Failed delivery reason required'; end if;
 update public.orders set status=p_next,updated_at=now() where id=p_order;
 if p_next='completed' then update public.stock_reservations set status='consumed',resolved_at=now() where order_item_id in(select id from public.order_items where order_id=p_order) and status='reserved'; end if;
 insert into public.order_events(order_id,actor,event_type,reason) values(p_order,auth.uid(),p_next::text,p_reason);
 insert into public.notifications(user_id,kind,title,body,target) values(o.customer_id,'order','Order update','Your order status is now '||replace(p_next::text,'_',' ')||'.',p_order::text);
end $$;
revoke all on function public.admin_update_order_status(uuid,public.order_status,text) from public;
grant execute on function public.admin_update_order_status(uuid,public.order_status,text) to authenticated;

create function public.admin_propose_revision(p_order uuid,p_reason text,p_items jsonb) returns integer language plpgsql security definer set search_path=public as $$
declare o public.orders%rowtype; v_item jsonb; v_product public.products%rowtype; v_total integer:=0; v_rev integer;
begin
 if not public.is_admin() then raise exception 'Admin only'; end if;
 if coalesce(btrim(p_reason),'')='' or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Reason and revised items required'; end if;
 select * into o from public.orders where id=p_order for update;
 if not found or o.status<>'pending' then raise exception 'Order cannot be revised'; end if;
 for v_item in select * from jsonb_array_elements(p_items) loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and active;
  if not found then raise exception 'Revised product unavailable'; end if;
  if (v_item->>'quantity')::integer<1 or (v_item->>'quantity')::integer>99 then raise exception 'Invalid quantity'; end if;
  v_total:=v_total+v_product.price_birr*(v_item->>'quantity')::integer;
 end loop;
 v_rev:=o.current_revision+1;
 update public.order_revisions set status='superseded' where order_id=p_order and status='pending';
 insert into public.order_revisions(order_id,revision_no,reason,proposed_items,proposed_total_birr,created_by) values(p_order,v_rev,p_reason,p_items,v_total,auth.uid());
 update public.orders set current_revision=v_rev,updated_at=now() where id=p_order;
 insert into public.order_events(order_id,actor,event_type,reason,details) values(p_order,auth.uid(),'revision_proposed',p_reason,jsonb_build_object('revision',v_rev,'total_birr',v_total));
 insert into public.notifications(user_id,kind,title,body,target) values(o.customer_id,'order','Order terms updated','Review and respond to the revised order terms.',p_order::text);
 return v_rev;
end $$;
revoke all on function public.admin_propose_revision(uuid,text,jsonb) from public;
grant execute on function public.admin_propose_revision(uuid,text,jsonb) to authenticated;

create function public.request_customer_refund(p_order uuid,p_reason text) returns uuid language plpgsql security definer set search_path=public as $$
declare o public.orders%rowtype; p public.payment_submissions%rowtype; v_refund uuid;
begin
 select * into o from public.orders where id=p_order and customer_id=auth.uid() for update;
 if not found then raise exception 'Order unavailable'; end if;
 if o.status in ('out_for_delivery','completed','failed_delivery','rejected','cancelled') then raise exception 'Order is no longer cancellable'; end if;
 select * into p from public.payment_submissions where order_id=p_order and state='verified' and transaction_paid_at is not null order by transaction_paid_at desc limit 1;
 if not found then raise exception 'No verified deposit found'; end if;
 if now()>p.transaction_paid_at+make_interval(mins=>coalesce((select (value#>>'{}')::integer from public.app_settings where key='refund_window_minutes'),60)) then raise exception 'Customer refund window expired'; end if;
 if exists(select 1 from public.refunds where order_id=p_order and status in ('requested','approved','paid')) then raise exception 'Refund already recorded'; end if;
 insert into public.refunds(order_id,amount_birr,reason,created_by) values(p_order,p.amount_birr,coalesce(nullif(btrim(p_reason),''),'Customer cancellation'),auth.uid()) returning id into v_refund;
 update public.orders set status='cancelled',updated_at=now() where id=p_order;
 insert into public.order_events(order_id,actor,event_type,reason) values(p_order,auth.uid(),'customer_cancelled_refund_requested',p_reason);
 return v_refund;
end $$;
revoke all on function public.request_customer_refund(uuid,text) from public;
grant execute on function public.request_customer_refund(uuid,text) to authenticated;

create function public.admin_reject_order(p_order uuid,p_reason text) returns void language plpgsql security definer set search_path=public as $$
declare o public.orders%rowtype; p public.payment_submissions%rowtype; v_res public.stock_reservations%rowtype;
begin
 if not public.is_admin() then raise exception 'Admin only'; end if;
 if coalesce(btrim(p_reason),'')='' then raise exception 'Rejection reason required'; end if;
 select * into o from public.orders where id=p_order for update;
 if not found or o.status not in ('pending','confirmed') then raise exception 'Order cannot be rejected'; end if;
 update public.orders set status='rejected',updated_at=now() where id=p_order;
 select * into p from public.payment_submissions where order_id=p_order and state='verified' order by transaction_paid_at desc limit 1;
 if found and not exists(select 1 from public.refunds where order_id=p_order and status in ('requested','approved','paid')) then
  insert into public.refunds(order_id,amount_birr,reason,status,created_by) values(p_order,p.amount_birr,'Order rejected by Rafi: '||p_reason,'approved',auth.uid());
 end if;
 for v_res in select sr.* from public.stock_reservations sr join public.order_items oi on oi.id=sr.order_item_id where oi.order_id=p_order and sr.status='reserved' for update of sr loop
  update public.products set own_stock_qty=own_stock_qty+v_res.quantity,updated_at=now() where id=v_res.product_id;
  update public.stock_reservations set status='released',resolved_at=now() where id=v_res.id and status='reserved';
 end loop;
 insert into public.order_events(order_id,actor,event_type,reason) values(p_order,auth.uid(),'rejected',p_reason);
 insert into public.notifications(user_id,kind,title,body,target) values(o.customer_id,'order','Order rejected','Rafi rejected the order. Contact Rafi about the next steps.',p_order::text);
end $$;
revoke all on function public.admin_reject_order(uuid,text) from public;
grant execute on function public.admin_reject_order(uuid,text) to authenticated;

create function public.submit_deposit(p_order uuid,p_method text,p_reference text,p_evidence_path text default null) returns uuid language plpgsql security definer set search_path=public as $$
declare o public.orders%rowtype; v_id uuid;
begin
 select * into o from public.orders where id=p_order and customer_id=auth.uid() for update;
 if not found or not o.deposit_required then raise exception 'Deposit order unavailable'; end if;
 if o.status not in ('pending','confirmed') or o.payment_state not in ('awaiting_payment','submitted','not_found') then raise exception 'Deposit cannot be submitted'; end if;
 if p_method not in ('telebirr','cbe','other') then raise exception 'Unsupported payment method'; end if;
 if coalesce(nullif(btrim(p_reference),''),p_evidence_path) is null then raise exception 'Reference or evidence is required'; end if;
 if p_evidence_path is not null and split_part(p_evidence_path,'/',1)<>auth.uid()::text then raise exception 'Evidence path must belong to current customer'; end if;
 insert into public.payment_submissions(order_id,amount_birr,method,reference,evidence_path,state) values(p_order,o.deposit_amount_birr,p_method,nullif(btrim(p_reference),''),p_evidence_path,'submitted') returning id into v_id;
 update public.orders set payment_state='submitted',updated_at=now() where id=p_order;
 insert into public.order_events(order_id,actor,event_type) values(p_order,auth.uid(),'deposit_submitted');
 return v_id;
end $$;
revoke all on function public.submit_deposit(uuid,text,text,text) from public;
grant execute on function public.submit_deposit(uuid,text,text,text) to authenticated;

create function public.admin_verify_deposit(p_payment uuid,p_transaction_time timestamptz,p_verified boolean,p_note text default null) returns void language plpgsql security definer set search_path=public as $$
declare p public.payment_submissions%rowtype; o public.orders%rowtype;
begin
 if not public.is_admin() then raise exception 'Admin only'; end if;
 select * into p from public.payment_submissions where id=p_payment for update;
 if not found or p.state not in ('submitted','not_found') then raise exception 'Payment submission unavailable'; end if;
 if p_verified and p_transaction_time is null then raise exception 'Actual transaction time is required'; end if;
 update public.payment_submissions set state=case when p_verified then 'verified'::public.payment_status else 'not_found'::public.payment_status end,transaction_paid_at=case when p_verified then p_transaction_time else null end,verified_at=now(),verified_by=auth.uid() where id=p_payment;
 select * into o from public.orders where id=p.order_id for update;
 update public.orders set payment_state=case when p_verified then 'verified'::public.payment_status else 'not_found'::public.payment_status end,updated_at=now() where id=o.id;
 insert into public.order_events(order_id,actor,event_type,reason) values(o.id,auth.uid(),case when p_verified then 'deposit_verified' else 'deposit_not_found' end,p_note);
 insert into public.notifications(user_id,kind,title,body,target) values(o.customer_id,'payment',case when p_verified then 'Deposit verified' else 'Payment not found' end,case when p_verified then 'Rafi verified your deposit.' else 'Rafi could not verify this payment. Contact Rafi if you need help.' end,o.id::text);
end $$;
revoke all on function public.admin_verify_deposit(uuid,timestamptz,boolean,text) from public;
grant execute on function public.admin_verify_deposit(uuid,timestamptz,boolean,text) to authenticated;

create function public.admin_mark_refund_paid(p_refund uuid,p_destination text,p_reference text) returns void language plpgsql security definer set search_path=public as $$
declare r public.refunds%rowtype;
begin
 if not public.is_admin() then raise exception 'Admin only'; end if;
 if coalesce(btrim(p_destination),'')='' or coalesce(btrim(p_reference),'')='' then raise exception 'Refund destination and transfer reference are required'; end if;
 select * into r from public.refunds where id=p_refund for update;
 if not found or r.status not in ('requested','approved') then raise exception 'Refund is not payable'; end if;
 update public.refunds set status='paid',destination=p_destination,reference=p_reference,handled_by=auth.uid(),paid_at=now() where id=p_refund;
 if coalesce((select sum(amount_birr) from public.refunds where order_id=r.order_id and status='paid'),0)>=coalesce((select sum(amount_birr) from public.payment_submissions where order_id=r.order_id and state='verified'),2147483647) then
  update public.orders set payment_state='refunded',updated_at=now() where id=r.order_id;
 end if;
 insert into public.order_events(order_id,actor,event_type,details) values(r.order_id,auth.uid(),'refund_paid',jsonb_build_object('refund_id',p_refund,'amount_birr',r.amount_birr));
 insert into public.notifications(user_id,kind,title,body,target) select customer_id,'refund','Refund sent','Rafi recorded the refund transfer.',r.order_id::text from public.orders where id=r.order_id;
end $$;
revoke all on function public.admin_mark_refund_paid(uuid,text,text) from public;
grant execute on function public.admin_mark_refund_paid(uuid,text,text) to authenticated;
