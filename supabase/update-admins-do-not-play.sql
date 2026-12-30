-- For a club database made before this change. Paste into the Supabase SQL Editor and press Run. Safe to run again.
begin;
create or replace function private.stop_playing(p uuid) returns void language sql set search_path='' as $$
  delete from public.ladder where user_id=p;
  delete from public.bookings where user_id=p and on_date>=(now() at time zone 'Europe/Zagreb')::date $$;
revoke all on function private.stop_playing(uuid) from public;
create or replace function private.make_admin(p_email text) returns text language plpgsql set search_path='' as $$
declare u uuid; begin
  select id into u from auth.users where lower(email)=lower(trim(p_email));
  if u is null then raise exception 'No account with that email. Register on the club page first.'; end if;
  update public.profiles set role='admin' where id=u; perform private.stop_playing(u); return 'OK, admin: '||p_email;
end $$;
create or replace function public.set_role(p_user uuid,p_role text) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(3);
  if p_role not in('member','editor','admin') then raise exception 'Nepoznata uloga.'; end if;
  lock table public.profiles in share row exclusive mode;
  update public.profiles set role=p_role where id=p_user;
  if p_role='admin' then perform private.stop_playing(p_user); elsif found then perform private.join_ladder(p_user); end if;
  perform private.admins_left(); end $$;
create or replace function public.book(p_session bigint,p_date date,p_on boolean) returns void language plpgsql security definer set search_path='' as $$
declare s public.sessions; begin
  perform private.need(1);
  if private.lvl()=3 and p_on then raise exception 'Administratorski račun ne može rezervirati mjesto.'; end if;
  select * into s from public.sessions where id=p_session for update;
  if not found or p_date is distinct from private.next_date(s.day,s.start_time) then raise exception 'Termin se promijenio. Provjerite novi raspored.'; end if;
  if not p_on then delete from public.bookings where session_id=p_session and on_date=p_date and user_id=auth.uid(); return; end if;
  if exists(select 1 from public.bookings where session_id=p_session and on_date=p_date and user_id=auth.uid()) then return; end if;
  if (select count(*) from public.bookings where session_id=p_session and on_date=p_date)>=s.cap then raise exception 'Termin je popunjen.'; end if;
  insert into public.bookings(session_id,on_date,user_id) values(p_session,p_date,auth.uid()); end $$;
select private.stop_playing(id) from public.profiles where role='admin';
commit;
