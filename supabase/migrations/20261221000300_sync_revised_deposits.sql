create function public.sync_order_deposit(p_order uuid) returns void
language plpgsql security definer set search_path=public as $$
declare
  o public.orders%rowtype;
  v_threshold integer;
  v_fixed integer;
  v_percent integer;
  v_required integer;
  v_verified integer;
  v_state public.payment_status;
begin
  select * into o from public.orders where id=p_order for update;
  if not found then raise exception 'Order unavailable'; end if;
  if o.payment_option<>'cod_deposit' then
    update public.orders set deposit_required=false,deposit_amount_birr=0,
      payment_state='not_required',updated_at=now() where id=p_order;
    return;
  end if;
  select (value#>>'{}')::integer into v_threshold from public.app_settings where key='deposit_threshold_birr';
  select (value#>>'{}')::integer into v_fixed from public.app_settings where key='fixed_deposit_birr';
  select (value#>>'{}')::integer into v_percent from public.app_settings where key='deposit_percent';
  if v_threshold is null or v_fixed is null or v_percent is null then raise exception 'Deposit settings are incomplete'; end if;
  if o.total_birr<v_threshold then
    v_required:=least(o.total_birr,v_fixed);
  else
    v_required:=least(o.total_birr,((o.total_birr*v_percent+99)/100+9)/10*10);
  end if;
  select coalesce(sum(amount_birr),0)::integer into v_verified
    from public.payment_submissions where order_id=p_order and state='verified';
  if v_verified>=v_required then
    v_state:='verified';
  elsif exists(select 1 from public.payment_submissions where order_id=p_order and state='submitted') then
    v_state:='submitted';
  elsif exists(select 1 from public.payment_submissions where order_id=p_order and state='not_found') then
    v_state:='not_found';
  else
    v_state:='awaiting_payment';
  end if;
  update public.orders set deposit_required=true,deposit_amount_birr=v_required,
    payment_state=v_state,updated_at=now() where id=p_order;
end $$;
revoke all on function public.sync_order_deposit(uuid) from public;

create or replace function public.accept_current_revision(
  p_order uuid,
  p_revision integer,
  p_accept boolean
) returns void language plpgsql security definer set search_path=public as $$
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
    select coalesce(jsonb_agg(jsonb_build_object('product_id',product_id,
      'name',name_snapshot,'unit_price_birr',unit_price_birr,'quantity',quantity) order by id),'[]'::jsonb)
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
    perform public.sync_order_deposit(p_order);
  end if;
  update public.order_revisions set status=case when p_accept then
    'accepted'::public.revision_status else 'declined'::public.revision_status end,
    decided_at=now() where id=r.id;
  insert into public.order_events(order_id,actor,event_type,reason,details)
    values(p_order,auth.uid(),case when p_accept then 'revision_accepted' else 'revision_declined' end,
      r.reason,jsonb_build_object('revision',p_revision,'accepted_total_birr',
        case when p_accept then r.proposed_total_birr else null end));
end $$;
revoke all on function public.accept_current_revision(uuid,integer,boolean) from public;
grant execute on function public.accept_current_revision(uuid,integer,boolean) to authenticated;

create or replace function public.submit_deposit(
  p_order uuid,
  p_method text,
  p_reference text,
  p_evidence_path text default null
) returns uuid language plpgsql security definer set search_path=public as $$
declare
  o public.orders%rowtype;
  v_id uuid;
  v_verified integer;
  v_remaining integer;
begin
  select * into o from public.orders where id=p_order and customer_id=auth.uid() for update;
  if not found or not o.deposit_required then raise exception 'Deposit order unavailable'; end if;
  if o.status not in ('pending','confirmed') or o.payment_state not in ('awaiting_payment','not_found') then
    raise exception 'Deposit cannot be submitted';
  end if;
  if p_method not in ('telebirr','cbe','other') then raise exception 'Unsupported payment method'; end if;
  if coalesce(nullif(btrim(p_reference),''),p_evidence_path) is null then raise exception 'Reference or evidence is required'; end if;
  if p_evidence_path is not null and split_part(p_evidence_path,'/',1)<>auth.uid()::text then
    raise exception 'Evidence path must belong to current customer';
  end if;
  select coalesce(sum(amount_birr),0)::integer into v_verified
    from public.payment_submissions where order_id=p_order and state='verified';
  v_remaining:=greatest(o.deposit_amount_birr-v_verified,0);
  if v_remaining=0 then raise exception 'Required deposit is already verified'; end if;
  insert into public.payment_submissions(order_id,amount_birr,method,reference,evidence_path,state)
    values(p_order,v_remaining,p_method,nullif(btrim(p_reference),''),p_evidence_path,'submitted') returning id into v_id;
  update public.orders set payment_state='submitted',updated_at=now() where id=p_order;
  insert into public.order_events(order_id,actor,event_type,details)
    values(p_order,auth.uid(),'deposit_submitted',jsonb_build_object('amount_birr',v_remaining));
  return v_id;
end $$;
revoke all on function public.submit_deposit(uuid,text,text,text) from public;
grant execute on function public.submit_deposit(uuid,text,text,text) to authenticated;

create or replace function public.admin_verify_deposit(
  p_payment uuid,
  p_transaction_time timestamptz,
  p_verified boolean,
  p_note text default null
) returns void language plpgsql security definer set search_path=public as $$
declare
  p public.payment_submissions%rowtype;
  o public.orders%rowtype;
  v_verified integer;
  v_state public.payment_status;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  select * into p from public.payment_submissions where id=p_payment for update;
  if not found or p.state not in ('submitted','not_found') then raise exception 'Payment submission unavailable'; end if;
  if p_verified and p_transaction_time is null then raise exception 'Actual transaction time is required'; end if;
  update public.payment_submissions set
    state=case when p_verified then 'verified'::public.payment_status else 'not_found'::public.payment_status end,
    transaction_paid_at=case when p_verified then p_transaction_time else null end,
    verified_at=now(),verified_by=auth.uid() where id=p_payment;
  select * into o from public.orders where id=p.order_id for update;
  select coalesce(sum(amount_birr),0)::integer into v_verified
    from public.payment_submissions where order_id=o.id and state='verified';
  if v_verified>=o.deposit_amount_birr then
    v_state:='verified';
  elsif exists(select 1 from public.payment_submissions where order_id=o.id and state='submitted') then
    v_state:='submitted';
  elsif exists(select 1 from public.payment_submissions where order_id=o.id and state='not_found') then
    v_state:='not_found';
  else
    v_state:='awaiting_payment';
  end if;
  update public.orders set payment_state=v_state,updated_at=now() where id=o.id;
  insert into public.order_events(order_id,actor,event_type,reason,details)
    values(o.id,auth.uid(),case when p_verified then 'deposit_verified' else 'deposit_not_found' end,
      p_note,jsonb_build_object('payment_id',p_payment,'amount_birr',p.amount_birr,
        'transaction_paid_at',case when p_verified then p_transaction_time else null end,
        'payment_state',v_state));
  insert into public.notifications(user_id,kind,title,body,target)
    values(o.customer_id,'payment',case when p_verified then 'Deposit verified' else 'Payment not found' end,
      case when v_state='verified' then 'Rafi verified your full required deposit.'
        when p_verified then 'Rafi verified this payment. A remaining deposit balance may still be due.'
        else 'Rafi could not verify this payment. You can submit corrected details.' end,o.id::text);
end $$;
revoke all on function public.admin_verify_deposit(uuid,timestamptz,boolean,text) from public;
grant execute on function public.admin_verify_deposit(uuid,timestamptz,boolean,text) to authenticated;
