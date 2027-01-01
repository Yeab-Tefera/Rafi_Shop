create table public.phone_verification_challenges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null unique,
  telegram_chat_id bigint,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.phone_verification_challenges enable row level security;

create function public.create_phone_verification_challenge() returns text
language plpgsql security definer set search_path=public as $$
declare v_token text;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  update public.phone_verification_challenges set expires_at=now()
    where user_id=auth.uid() and consumed_at is null and expires_at>now();
  v_token:=encode(gen_random_bytes(24),'hex');
  insert into public.phone_verification_challenges(user_id,token,expires_at)
    values(auth.uid(),v_token,now()+interval '15 minutes');
  return v_token;
end $$;
revoke all on function public.create_phone_verification_challenge() from public;
grant execute on function public.create_phone_verification_challenge() to authenticated;
