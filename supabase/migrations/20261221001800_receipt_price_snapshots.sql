alter table public.order_items add column list_price_birr integer;
update public.order_items set list_price_birr=unit_price_birr;

create function public.capture_order_list_price() returns trigger
language plpgsql set search_path=public as $$
declare p public.products%rowtype;
begin
  select * into p from public.products where id=new.product_id;
  if found and public.product_unit_price(p.price_birr,p.bulk_prices,new.quantity)=new.unit_price_birr then
    new.list_price_birr:=p.price_birr;
  else
    new.list_price_birr:=new.unit_price_birr;
  end if;
  return new;
end $$;
create trigger capture_order_list_price before insert on public.order_items
  for each row execute function public.capture_order_list_price();
