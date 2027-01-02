alter table public.products add column bulk_prices jsonb not null default '[]'::jsonb
  check (jsonb_typeof(bulk_prices)='array');

create function public.product_unit_price(p_base integer,p_tiers jsonb,p_quantity integer)
returns integer language sql immutable as $$
  select greatest(0,least(p_base,coalesce((
    select case when tier->>'mode'='percent'
      then round(p_base*(1-(tier->>'value')::numeric/100))::integer
      else (tier->>'value')::integer end
    from jsonb_array_elements(p_tiers) tier
    where (tier->>'min_quantity')::integer <= p_quantity
      and (tier->>'min_quantity')::integer >= 2
      and (tier->>'value')::numeric >= 0
    order by (tier->>'min_quantity')::integer desc limit 1
  ),p_base)))
$$;

create or replace function public.place_order(p_city text,p_address text,p_lat double precision,p_lng double precision,p_payment_option text,p_items jsonb)
returns uuid language plpgsql security definer set search_path=public as $$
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
  v_subtotal:=v_subtotal+public.product_unit_price(v_product.price_birr,v_product.bulk_prices,v_qty)*v_qty;
 end loop;
 select (value#>>'{}')::integer into v_threshold from public.app_settings where key='deposit_threshold_birr';
 select (value#>>'{}')::integer into v_fixed from public.app_settings where key='fixed_deposit_birr';
 select (value#>>'{}')::integer into v_percent from public.app_settings where key='deposit_percent';
 if p_payment_option='cod_deposit' then
  if v_subtotal<v_threshold then v_deposit:=least(v_subtotal,v_fixed);
  else v_deposit:=least(v_subtotal,((v_subtotal*v_percent+99)/100+9)/10*10); end if;
 end if;
 insert into public.orders(customer_id,city,address_snapshot,latitude,longitude,location_missing,payment_option,subtotal_birr,total_birr,deposit_required,deposit_amount_birr,payment_state)
 values(auth.uid(),p_city,coalesce(p_address,''),p_lat,p_lng,coalesce(btrim(p_address),'')='',p_payment_option,v_subtotal,v_subtotal,p_payment_option='cod_deposit',v_deposit,case when p_payment_option='cod_deposit' then 'awaiting_payment'::public.payment_status else 'not_required'::public.payment_status end) returning id into v_id;
 for v_item in select * from jsonb_array_elements(p_items) loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid and active;
  v_qty:=(v_item->>'quantity')::integer;
  insert into public.order_items(order_id,product_id,name_snapshot,unit_price_birr,quantity)
  values(v_id,v_product.id,v_product.name,public.product_unit_price(v_product.price_birr,v_product.bulk_prices,v_qty),v_qty);
 end loop;
 insert into public.order_events(order_id,actor,event_type) values(v_id,auth.uid(),'order_submitted');
 return v_id;
end $$;
