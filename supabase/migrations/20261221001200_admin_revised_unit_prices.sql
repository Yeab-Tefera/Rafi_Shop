create or replace function public.admin_propose_revision(
  p_order uuid,p_reason text,p_items jsonb
) returns integer language plpgsql security definer set search_path=public as $$
declare
  o public.orders%rowtype;
  v_item jsonb;
  v_product public.products%rowtype;
  v_qty integer;
  v_price integer;
  v_total integer:=0;
  v_revision integer;
  v_items jsonb:='[]'::jsonb;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  if coalesce(btrim(p_reason),'')='' or jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items)=0 then
    raise exception 'Reason and revised items required';
  end if;
  select * into o from public.orders where id=p_order for update;
  if not found or o.status<>'pending' then raise exception 'Order cannot be revised'; end if;
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_qty:=(v_item->>'quantity')::integer;
    if v_qty is null or v_qty<1 or v_qty>99 then raise exception 'Invalid quantity'; end if;
    select * into v_product from public.products where id=(v_item->>'product_id')::uuid and active;
    if not found then raise exception 'Revised product unavailable'; end if;
    v_price:=coalesce((v_item->>'unit_price_birr')::integer,v_product.price_birr);
    if v_price<0 or v_price>100000000 then raise exception 'Invalid revised price'; end if;
    v_total:=v_total+v_price*v_qty;
    v_items:=v_items||jsonb_build_array(jsonb_build_object('product_id',v_product.id,
      'name',v_product.name,'unit_price_birr',v_price,'quantity',v_qty));
  end loop;
  v_revision:=o.current_revision+1;
  update public.order_revisions set status='superseded' where order_id=p_order and status='pending';
  insert into public.order_revisions(order_id,revision_no,reason,proposed_items,proposed_total_birr,created_by)
    values(p_order,v_revision,btrim(p_reason),v_items,v_total,auth.uid());
  update public.orders set current_revision=v_revision,updated_at=now() where id=p_order;
  insert into public.order_events(order_id,actor,event_type,reason,details)
    values(p_order,auth.uid(),'revision_proposed',btrim(p_reason),jsonb_build_object('revision',v_revision,'total_birr',v_total));
  insert into public.notifications(user_id,kind,title,body,target)
    values(o.customer_id,'order','Order terms updated','Review and respond to the revised order terms.',p_order::text);
  return v_revision;
end $$;
revoke all on function public.admin_propose_revision(uuid,text,jsonb) from public;
grant execute on function public.admin_propose_revision(uuid,text,jsonb) to authenticated;
