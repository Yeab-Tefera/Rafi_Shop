create or replace function public.request_customer_refund(
  p_order uuid,
  p_reason text
) returns uuid language plpgsql security definer set search_path=public as $$
declare
  o public.orders%rowtype;
  v_refund uuid;
  v_amount integer;
  v_last_paid_at timestamptz;
  v_window integer;
begin
  select * into o from public.orders where id=p_order and customer_id=auth.uid() for update;
  if not found then raise exception 'Order unavailable'; end if;
  if o.status in ('out_for_delivery','completed','failed_delivery','rejected','cancelled') then
    raise exception 'Order is no longer cancellable';
  end if;
  select coalesce(sum(amount_birr),0)::integer,max(transaction_paid_at)
    into v_amount,v_last_paid_at from public.payment_submissions
    where order_id=p_order and state='verified' and transaction_paid_at is not null;
  if v_amount=0 or v_last_paid_at is null then raise exception 'No verified deposit found'; end if;
  select coalesce((value#>>'{}')::integer,60) into v_window
    from public.app_settings where key='refund_window_minutes';
  if v_window is null then v_window:=60; end if;
  if now()>v_last_paid_at+make_interval(mins=>v_window) then raise exception 'Customer refund window expired'; end if;
  if exists(select 1 from public.refunds where order_id=p_order and status in ('requested','approved','paid')) then
    raise exception 'Refund already recorded';
  end if;
  insert into public.refunds(order_id,amount_birr,reason,created_by)
    values(p_order,v_amount,coalesce(nullif(btrim(p_reason),''),'Customer cancellation'),auth.uid())
    returning id into v_refund;
  update public.orders set status='cancelled',updated_at=now() where id=p_order;
  insert into public.order_events(order_id,actor,event_type,reason,details)
    values(p_order,auth.uid(),'customer_cancelled_refund_requested',p_reason,
      jsonb_build_object('refund_amount_birr',v_amount,'latest_deposit_paid_at',v_last_paid_at));
  return v_refund;
end $$;
revoke all on function public.request_customer_refund(uuid,text) from public;
grant execute on function public.request_customer_refund(uuid,text) to authenticated;

create or replace function public.admin_reject_order(p_order uuid,p_reason text)
returns void language plpgsql security definer set search_path=public as $$
declare
  o public.orders%rowtype;
  v_res public.stock_reservations%rowtype;
  v_verified_total integer;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  if coalesce(btrim(p_reason),'')='' then raise exception 'Rejection reason required'; end if;
  select * into o from public.orders where id=p_order for update;
  if not found or o.status not in ('pending','confirmed') then raise exception 'Order cannot be rejected'; end if;
  update public.orders set status='rejected',updated_at=now() where id=p_order;
  select coalesce(sum(amount_birr),0)::integer into v_verified_total
    from public.payment_submissions where order_id=p_order and state='verified';
  if v_verified_total>0 and not exists(select 1 from public.refunds
      where order_id=p_order and status in ('requested','approved','paid')) then
    insert into public.refunds(order_id,amount_birr,reason,status,created_by)
      values(p_order,v_verified_total,'Order rejected by Rafi: '||btrim(p_reason),'approved',auth.uid());
  end if;
  for v_res in select sr.* from public.stock_reservations sr
      join public.order_items oi on oi.id=sr.order_item_id
      where oi.order_id=p_order and sr.status='reserved' for update of sr loop
    update public.products set own_stock_qty=own_stock_qty+v_res.quantity,updated_at=now()
      where id=v_res.product_id;
    update public.stock_reservations set status='released',resolved_at=now()
      where id=v_res.id and status='reserved';
  end loop;
  insert into public.order_events(order_id,actor,event_type,reason)
    values(p_order,auth.uid(),'rejected',btrim(p_reason));
  insert into public.notifications(user_id,kind,title,body,target)
    values(o.customer_id,'order','Order rejected',
      'Rafi rejected the order. Contact Rafi about the next steps.',p_order::text);
end $$;
revoke all on function public.admin_reject_order(uuid,text) from public;
grant execute on function public.admin_reject_order(uuid,text) to authenticated;
