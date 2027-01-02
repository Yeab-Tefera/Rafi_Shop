create table public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android' check(platform='android'),
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  disabled_at timestamptz
);
create index device_tokens_user_active_idx on public.device_tokens(user_id) where disabled_at is null;
alter table public.device_tokens enable row level security;

create function public.register_device_token(p_token text) returns void
language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if coalesce(btrim(p_token),'')='' or length(p_token)>4096 then raise exception 'Invalid device token'; end if;
  insert into public.device_tokens(user_id,token,last_seen_at,disabled_at)
    values(auth.uid(),btrim(p_token),now(),null)
  on conflict(token) do update set user_id=excluded.user_id,
    last_seen_at=now(),disabled_at=null;
end $$;
revoke all on function public.register_device_token(text) from public;
grant execute on function public.register_device_token(text) to authenticated;

create function public.unregister_device_token(p_token text) returns void
language plpgsql security definer set search_path=public as $$
begin
  update public.device_tokens set disabled_at=now()
    where user_id=auth.uid() and token=p_token;
end $$;
revoke all on function public.unregister_device_token(text) from public;
grant execute on function public.unregister_device_token(text) to authenticated;
