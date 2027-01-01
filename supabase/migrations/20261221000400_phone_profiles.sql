create function public.handle_new_phone_user() returns trigger
language plpgsql security definer set search_path=public as $$
begin
  if new.phone is null or btrim(new.phone)='' then return new; end if;
  insert into public.profiles(id,name,phone,language,phone_verified)
  values(new.id,
    coalesce(nullif(btrim(new.raw_user_meta_data->>'name'),''),'Customer'),
    new.phone,
    case when new.raw_user_meta_data->>'language' in ('en','am','om')
      then new.raw_user_meta_data->>'language' else 'en' end,
    false)
  on conflict (id) do update set
    name=excluded.name,language=excluded.language;
  return new;
end $$;

create trigger on_auth_phone_user_created
  after insert on auth.users
  for each row execute function public.handle_new_phone_user();

revoke update on public.profiles from authenticated;
grant update(name,language,promo_opt_in) on public.profiles to authenticated;

create function public.update_my_profile(
  p_name text,
  p_language text,
  p_promo_opt_in boolean
) returns void language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if coalesce(btrim(p_name),'')='' then raise exception 'Name is required'; end if;
  if p_language not in ('en','am','om') then raise exception 'Unsupported language'; end if;
  update public.profiles set name=btrim(p_name),language=p_language,
    promo_opt_in=p_promo_opt_in where id=auth.uid();
  if not found then raise exception 'Profile unavailable'; end if;
end $$;
revoke all on function public.update_my_profile(text,text,boolean) from public;
grant execute on function public.update_my_profile(text,text,boolean) to authenticated;
