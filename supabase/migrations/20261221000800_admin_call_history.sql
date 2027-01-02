create function public.admin_record_customer_call(
  p_order uuid,
  p_outcome text,
  p_notes text default null
) returns void language plpgsql security definer set search_path=public as $$
declare v_customer uuid;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  if p_outcome not in ('answered','no_answer','busy','callback_requested') then
    raise exception 'Unsupported call outcome';
  end if;
  select customer_id into v_customer from public.orders where id=p_order for update;
  if not found then raise exception 'Order unavailable'; end if;
  insert into public.order_events(order_id,actor,event_type,reason,details)
    values(p_order,auth.uid(),'customer_call',nullif(btrim(p_notes),''),
      jsonb_build_object('outcome',p_outcome,'customer_id',v_customer));
end $$;
revoke all on function public.admin_record_customer_call(uuid,text,text) from public;
grant execute on function public.admin_record_customer_call(uuid,text,text) to authenticated;
