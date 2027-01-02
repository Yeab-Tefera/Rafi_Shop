create function public.admin_sales_summary(p_from timestamptz,p_to timestamptz)
returns jsonb language plpgsql security definer set search_path=public as $$
declare result jsonb;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  if p_from is null or p_to is null or p_from>=p_to then raise exception 'Invalid report period'; end if;
  select jsonb_build_object(
    'orders',count(*),
    'completed',count(*) filter(where status='completed'),
    'completed_sales_birr',coalesce(sum(total_birr) filter(where status='completed'),0),
    'pending',count(*) filter(where status='pending'),
    'out_for_delivery',count(*) filter(where status='out_for_delivery'),
    'failed_delivery',count(*) filter(where status='failed_delivery'),
    'rejected',count(*) filter(where status='rejected'),
    'cancelled',count(*) filter(where status='cancelled'),
    'confirmed',count(*) filter(where status='confirmed'),
    'average_order_birr',coalesce(round(avg(total_birr)),0),
    'top_items',coalesce((select jsonb_agg(x) from (
      select i.name_snapshot as name,sum(i.quantity) as quantity
      from public.order_items i join public.orders o on o.id=i.order_id
      where o.created_at>=p_from and o.created_at<p_to and o.status='completed'
      group by i.name_snapshot order by sum(i.quantity) desc limit 10
    ) x),'[]'::jsonb),
    'top_customers',coalesce((select jsonb_agg(x) from (
      select p.name,sum(o.total_birr) as total_birr from public.orders o
      join public.profiles p on p.id=o.customer_id
      where o.created_at>=p_from and o.created_at<p_to and o.status='completed'
      group by p.id,p.name order by sum(o.total_birr) desc limit 10
    ) x),'[]'::jsonb),
    'rejection_reasons',coalesce((select jsonb_agg(x) from (
      select e.reason,count(*) as count from public.order_events e
      join public.orders o on o.id=e.order_id
      where e.event_type='rejected' and o.created_at>=p_from and o.created_at<p_to
      group by e.reason order by count(*) desc limit 10
    ) x),'[]'::jsonb),
    'refunds_paid_birr',coalesce((select sum(r.amount_birr) from public.refunds r
      where r.status='paid' and r.paid_at>=p_from and r.paid_at<p_to),0),
    'own_stock_retail_value_birr',coalesce((select sum(p.price_birr*p.own_stock_qty::bigint)
      from public.products p where p.own_stock_enabled),0)
  ) into result from public.orders where created_at>=p_from and created_at<p_to;
  return result;
end $$;
revoke all on function public.admin_sales_summary(timestamptz,timestamptz) from public;
grant execute on function public.admin_sales_summary(timestamptz,timestamptz) to authenticated;
