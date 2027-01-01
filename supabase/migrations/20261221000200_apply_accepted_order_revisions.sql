alter table public.order_revisions
  add column previous_items jsonb,
  add column previous_total_birr integer;

create or replace function public.admin_propose_revision(
  p_order uuid,
  p_reason text,
  p_items jsonb
) returns integer
language plpgsql security definer set search_path=public as $$
declare
  o public.orders%rowtype;
  v_item jsonb;
  v_product public.products%rowtype;
  v_qty integer;
  v_total integer := 0;
  v_revision integer;
  v_items jsonb := '[]'::jsonb;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  if coalesce(btrim(p_reason),'')='' or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then
    raise exception 'Reason and revised items required';
  end if;
  select * into o from public.orders where id=p_order for update;
  if not found or o.status<>'pending' then raise exception 'Order cannot be revised'; end if;
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_qty := (v_item->>'quantity')::integer;
    if v_qty<1 or v_qty>99 then raise exception 'Invalid quantity'; end if;
    select * into v_product from public.products where id=(v_item->>'product_id')::uuid and active;
    if not found then raise exception 'Revised product unavailable'; end if;
    v_total := v_total + v_product.price_birr*v_qty;
    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'product_id',v_product.id,'name',v_product.name,
      'unit_price_birr',v_product.price_birr,'quantity',v_qty));
  end loop;
  v_revision := o.current_revision+1;
  update public.order_revisions set status='superseded'
    where order_id=p_order and status='pending';
  insert into public.order_revisions(order_id,revision_no,reason,proposed_items,
    proposed_total_birr,created_by)
    values(p_order,v_revision,btrim(p_reason),v_items,v_total,auth.uid());
  update public.orders set current_revision=v_revision,updated_at=now() where id=p_order;
  insert into public.order_events(order_id,actor,event_type,reason,details)
    values(p_order,auth.uid(),'revision_proposed',btrim(p_reason),
      jsonb_build_object('revision',v_revision,'total_birr',v_total));
  insert into public.notifications(user_id,kind,title,body,target)
    values(o.customer_id,'order','Order terms updated',
      'Review and respond to the revised order terms.',p_order::text);
  return v_revision;
end $$;
revoke all on function public.admin_propose_revision(uuid,text,jsonb) from public;
grant execute on function public.admin_propose_revision(uuid,text,jsonb) to authenticated;

create or replace function public.accept_current_revision(
  p_order uuid,
  p_revision integer,
  p_accept boolean
) returns void
language plpgsql security definer set search_path=public as $$
declare
  o public.orders%rowtype;
  r public.order_revisions%rowtype;
  v_previous_items jsonb;
  v_item jsonb;
begin
  select * into o from public.orders where id=p_order for update;
  if not found or o.customer_id is distinct from auth.uid() then raise exception 'Order unavailable'; end if;
  if o.status<>'pending' or p_revision<>o.current_revision then raise exception 'Revision is stale'; end if;
  select * into r from public.order_revisions
    where order_id=p_order and revision_no=p_revision and status='pending' for update;
  if not found then raise exception 'Revision unavailable'; end if;

  if p_accept then
    select coalesce(jsonb_agg(jsonb_build_object(
      'product_id',product_id,'name',name_snapshot,
      'unit_price_birr',unit_price_birr,'quantity',quantity) order by id),'[]'::jsonb)
      into v_previous_items from public.order_items where order_id=p_order;
    update public.order_revisions set previous_items=v_previous_items,
      previous_total_birr=o.total_birr where id=r.id;
    delete from public.order_items where order_id=p_order;
    for v_item in select value from jsonb_array_elements(r.proposed_items) loop
      insert into public.order_items(order_id,product_id,name_snapshot,unit_price_birr,quantity)
      values(p_order,(v_item->>'product_id')::uuid,v_item->>'name',
        (v_item->>'unit_price_birr')::integer,(v_item->>'quantity')::integer);
    end loop;
    update public.orders set subtotal_birr=r.proposed_total_birr,
      total_birr=r.proposed_total_birr,updated_at=now() where id=p_order;
  end if;

  update public.order_revisions set status=case when p_accept
      then 'accepted'::public.revision_status else 'declined'::public.revision_status end,
    decided_at=now() where id=r.id;
  insert into public.order_events(order_id,actor,event_type,reason,details)
    values(p_order,auth.uid(),case when p_accept then 'revision_accepted' else 'revision_declined' end,
      r.reason,jsonb_build_object('revision',p_revision,'accepted_total_birr',
        case when p_accept then r.proposed_total_birr else null end));
end $$;
revoke all on function public.accept_current_revision(uuid,integer,boolean) from public;
grant execute on function public.accept_current_revision(uuid,integer,boolean) to authenticated;
