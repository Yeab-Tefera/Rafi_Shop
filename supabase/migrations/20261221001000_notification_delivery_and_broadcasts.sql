create table public.push_jobs (
  notification_id uuid primary key references public.notifications(id) on delete cascade,
  attempts integer not null default 0,
  available_at timestamptz not null default now(),
  claimed_at timestamptz,
  delivered_at timestamptz
);
alter table public.push_jobs enable row level security;

create function public.queue_notification_push() returns trigger
language plpgsql security definer set search_path=public as $$
begin
  insert into public.push_jobs(notification_id) values(new.id) on conflict do nothing;
  return new;
end $$;
create trigger queue_notification_push after insert on public.notifications
  for each row execute function public.queue_notification_push();

create function public.claim_push_jobs(p_limit integer default 50)
returns table(id uuid,user_id uuid,kind text,title text,body text,target text)
language plpgsql security definer set search_path=public as $$
begin
  return query with claimed as (
    select j.notification_id from public.push_jobs j
    where j.delivered_at is null and j.available_at<=now()
      and (j.claimed_at is null or j.claimed_at<now()-interval '5 minutes')
    order by j.available_at for update skip locked limit greatest(1,least(p_limit,100))
  ), updated as (
    update public.push_jobs j set claimed_at=now(),attempts=j.attempts+1
    from claimed c where j.notification_id=c.notification_id returning j.notification_id
  ) select n.id,n.user_id,n.kind,n.title,n.body,n.target from public.notifications n
    join updated u on u.notification_id=n.id;
end $$;
revoke all on function public.claim_push_jobs(integer) from public,anon,authenticated;
grant execute on function public.claim_push_jobs(integer) to service_role;

create function public.finish_push_job(p_id uuid,p_success boolean) returns void
language sql security definer set search_path=public as $$
  update public.push_jobs set delivered_at=case when p_success then now() else null end,
    claimed_at=null,available_at=case when p_success then available_at
      else now()+least(attempts,12)*interval '5 minutes' end
  where notification_id=p_id;
$$;
revoke all on function public.finish_push_job(uuid,boolean) from public,anon,authenticated;
grant execute on function public.finish_push_job(uuid,boolean) to service_role;

create table public.notification_broadcasts (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  language text check(language in ('en','am','om')),
  scheduled_at timestamptz not null default now(),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  processed_at timestamptz,
  recipient_count integer not null default 0
);
alter table public.notification_broadcasts enable row level security;
create policy "admin read broadcasts" on public.notification_broadcasts for select
  using(public.is_admin());

create function public.admin_schedule_broadcast(
  p_title text,p_body text,p_language text,p_scheduled_at timestamptz
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if not public.is_admin() then raise exception 'Admin only'; end if;
  if coalesce(btrim(p_title),'')='' or coalesce(btrim(p_body),'')='' then raise exception 'Title and message required'; end if;
  if p_language is not null and p_language not in ('en','am','om') then raise exception 'Unsupported language'; end if;
  insert into public.notification_broadcasts(title,body,language,scheduled_at,created_by)
    values(btrim(p_title),btrim(p_body),p_language,coalesce(p_scheduled_at,now()),auth.uid()) returning id into v_id;
  return v_id;
end $$;
revoke all on function public.admin_schedule_broadcast(text,text,text,timestamptz) from public;
grant execute on function public.admin_schedule_broadcast(text,text,text,timestamptz) to authenticated;

create function public.process_due_broadcasts() returns integer
language plpgsql security definer set search_path=public as $$
declare b public.notification_broadcasts%rowtype; v_count integer; v_total integer:=0; v_hour integer;
begin
  v_hour:=extract(hour from now() at time zone 'Africa/Addis_Ababa');
  if v_hour>=22 or v_hour<7 then return 0; end if;
  for b in select * from public.notification_broadcasts
    where processed_at is null and scheduled_at<=now() order by scheduled_at
    for update skip locked loop
    insert into public.notifications(user_id,kind,title,body,target)
      select p.id,'promo',b.title,b.body,b.id::text from public.profiles p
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
revoke all on function public.process_due_broadcasts() from public,anon,authenticated;
grant execute on function public.process_due_broadcasts() to service_role;
