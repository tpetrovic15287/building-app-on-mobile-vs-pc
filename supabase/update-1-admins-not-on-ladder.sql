-- For a club database made before this change. Paste into the Supabase SQL Editor and press Run. Safe to run again.
begin;
create or replace function private.make_admin(p_email text) returns text language plpgsql set search_path='' as $$
declare u uuid; begin
  select id into u from auth.users where lower(email)=lower(trim(p_email));
  if u is null then raise exception 'No account with that email. Register on the club page first.'; end if;
  update public.profiles set role='admin' where id=u; delete from public.ladder where user_id=u; return 'OK, admin: '||p_email;
end $$;
create or replace function public.set_role(p_user uuid,p_role text) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(3);
  if p_role not in('member','editor','admin') then raise exception 'Nepoznata uloga.'; end if;
  lock table public.profiles in share row exclusive mode;
  update public.profiles set role=p_role where id=p_user;
  -- Admin accounts don't play: they are never on the ladder.
  if p_role='admin' then delete from public.ladder where user_id=p_user; elsif found then perform private.join_ladder(p_user); end if;
  perform private.admins_left(); end $$;
delete from public.ladder where user_id in (select id from public.profiles where role='admin');
commit;
