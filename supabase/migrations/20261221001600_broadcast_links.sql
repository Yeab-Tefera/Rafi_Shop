alter table public.notification_broadcasts add column target text;
alter table public.notifications add column broadcast_id uuid references public.notification_broadcasts(id);

create function public.admin_schedule_linked_broadcast(
  p_title text,p_body text,p_language text,p_scheduled_at timestamptz,p_target text
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if p_target is not null and p_target !~ '^(offers|product:[0-9a-f-]{36}|category:[0-9a-f-]{36})$' then
    raise exception 'Invalid notification destination';
  end if;
  v_id:=public.admin_schedule_broadcast(p_title,p_body,p_language,p_scheduled_at);
  update public.notification_broadcasts set target=p_target where id=v_id;
  return v_id;
end $$;
revoke all on function public.admin_schedule_linked_broadcast(text,text,text,timestamptz,text) from public;
grant execute on function public.admin_schedule_linked_broadcast(text,text,text,timestamptz,text) to authenticated;

create or replace function public.process_due_broadcasts() returns integer
language plpgsql security definer set search_path=public as $$
declare b public.notification_broadcasts%rowtype; v_count integer; v_total integer:=0; v_hour integer;
begin
  v_hour:=extract(hour from now() at time zone 'Africa/Addis_Ababa');
  if v_hour>=22 or v_hour<7 then return 0; end if;
  for b in select * from public.notification_broadcasts
    where processed_at is null and scheduled_at<=now() order by scheduled_at
    for update skip locked loop
    insert into public.notifications(user_id,kind,title,body,target,broadcast_id)
      select p.id,'promo',b.title,b.body,b.target,b.id from public.profiles p
      where p.promo_opt_in and (b.language is null or p.language=b.language)
        and (select count(*) from public.notifications n where n.user_id=p.id and n.kind='promo'
          and (n.created_at at time zone 'Africa/Addis_Ababa')::date=
              (now() at time zone 'Africa/Addis_Ababa')::date)<3;
    get diagnostics v_count=row_count;
    update public.notification_broadcasts set processed_at=now(),recipient_count=v_count where id=b.id;
    v_total:=v_total+v_count;
  end loop;
  return v_total;
end $$;

create function public.admin_broadcast_stats()
returns table(id uuid,title text,scheduled_at timestamptz,processed_at timestamptz,recipient_count integer,open_count bigint)
language plpgsql security definer set search_path=public as $$
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  return query select b.id,b.title,b.scheduled_at,b.processed_at,b.recipient_count,
    (select count(*) from public.notifications n where n.broadcast_id=b.id and n.read_at is not null)
    from public.notification_broadcasts b order by b.created_at desc;
end $$;
revoke all on function public.admin_broadcast_stats() from public;
grant execute on function public.admin_broadcast_stats() to authenticated;
