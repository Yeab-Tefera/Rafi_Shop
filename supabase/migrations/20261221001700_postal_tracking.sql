alter table public.orders add column postal_tracking_no text;

create function public.admin_record_postal_tracking(p_order uuid,p_tracking text)
returns void language plpgsql security definer set search_path=public as $$
declare o public.orders%rowtype;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  select * into o from public.orders where id=p_order for update;
  if not found then raise exception 'Order unavailable'; end if;
  if lower(btrim(o.city))='addis ababa' then raise exception 'Postal tracking is for other cities'; end if;
  if coalesce(btrim(p_tracking),'')='' then raise exception 'Tracking number required'; end if;
  update public.orders set postal_tracking_no=btrim(p_tracking),updated_at=now() where id=p_order;
  insert into public.order_events(order_id,actor,event_type,details)
    values(p_order,auth.uid(),'postal_tracking_recorded',jsonb_build_object('tracking',btrim(p_tracking)));
  insert into public.notifications(user_id,kind,title,body,target)
    values(o.customer_id,'order','Postal tracking updated','Your postal tracking number is '||btrim(p_tracking)||'.',p_order::text);
end $$;
revoke all on function public.admin_record_postal_tracking(uuid,text) from public;
grant execute on function public.admin_record_postal_tracking(uuid,text) to authenticated;
