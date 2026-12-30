-- Club database. Paste all of this into the Supabase SQL Editor of a NEW project and press Run.
-- Browsers can't touch the tables: they can only call the functions at the end,
-- and each of those checks the role of the person who is logged in.
begin;
create schema if not exists private;
revoke all on schema private from public;

create table public.club(id int primary key default 1 check(id=1), name text not null check(length(name) between 1 and 60),
  venue text not null default '' check(length(venue)<=90), contact text not null default '' check(length(contact)<=120), open boolean not null default true);
insert into public.club(name) values('Naš stolnoteniski klub');

create table public.profiles(id uuid primary key references auth.users(id) on delete cascade, name text not null check(length(name) between 1 and 60),
  level text not null default '' check(length(level)<=30), role text not null default 'pending' check(role in('pending','member','editor','admin')),
  paid boolean not null default false, created_at timestamptz not null default now());
create table public.posts(id bigint generated always as identity primary key, title text not null check(length(title) between 1 and 90),
  body text not null check(length(body) between 1 and 5000), published boolean not null default false, members_only boolean not null default true,
  author uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now());
create table public.sessions(id bigint generated always as identity primary key, day int not null check(day between 0 and 6),
  start_time time not null, name text not null check(length(name) between 1 and 60), cap int not null check(cap between 1 and 99));
create table public.bookings(session_id bigint references public.sessions(id) on delete cascade, on_date date, user_id uuid references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(), primary key(session_id,on_date,user_id));
create table public.teams(id bigint generated always as identity primary key, name text not null check(length(name) between 1 and 40), own boolean not null default false);
create table public.matches(id bigint generated always as identity primary key, home bigint not null references public.teams(id) on delete cascade,
  away bigint not null references public.teams(id) on delete cascade, home_score int not null check(home_score between 0 and 99),
  away_score int not null check(away_score between 0 and 99), played date not null, check(home<>away));
create table public.ladder(user_id uuid primary key references public.profiles(id) on delete cascade, pos int not null);
create table public.ladder_results(id bigint generated always as identity primary key, winner uuid references public.profiles(id) on delete set null,
  loser uuid references public.profiles(id) on delete set null, sets text not null check(sets in('3–0','3–1','3–2')),
  reported_by uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now());

do $$ declare t text; begin
  foreach t in array array['club','profiles','posts','sessions','bookings','teams','matches','ladder','ladder_results'] loop
    execute format('alter table public.%I enable row level security',t);
    execute format('revoke all on public.%I from anon, authenticated',t);
  end loop; end $$;

-- 0 guest or waiting for approval, 1 member, 2 editor, 3 admin
create function private.lvl() returns int language sql stable security definer set search_path='' as $$
  select coalesce((select case role when 'member' then 1 when 'editor' then 2 when 'admin' then 3 else 0 end from public.profiles where id=auth.uid()),0) $$;
create function private.need(n int) returns void language plpgsql stable set search_path='' as $$
  begin if private.lvl()<n then raise exception 'Nemate ovlasti za ovu radnju.'; end if; end $$;
create function private.next_date(d int, t time) returns date language sql stable set search_path='' as $$
  select (n::date + case when extract(dow from n)::int=d and n::time>=t then 7 else (d-extract(dow from n)::int+7)%7 end)
  from (select now() at time zone 'Europe/Zagreb' n) x $$;
create function private.admins_left() returns void language plpgsql set search_path='' as $$
  begin if not exists(select 1 from public.profiles where role='admin') then raise exception 'Klub mora imati barem jednog administratora.'; end if; end $$;
create function private.join_ladder(p uuid) returns void language sql set search_path='' as $$
  insert into public.ladder select p,coalesce(max(pos),0)+1 from public.ladder on conflict do nothing $$;

-- Admin accounts don't play: they are never on the ladder and never take a place at a session.
create function private.stop_playing(p uuid) returns void language sql set search_path='' as $$
  delete from public.ladder where user_id=p;
  delete from public.bookings where user_id=p and on_date>=(now() at time zone 'Europe/Zagreb')::date $$;

-- Every new account starts as 'pending'. Only the name and level are taken from the form.
create function private.new_user() returns trigger language plpgsql security definer set search_path='' as $$
begin
  if not (select open from public.club) then raise exception 'closed'; end if;
  insert into public.profiles(id,name,level) values(new.id,
    coalesce(nullif(left(trim(new.raw_user_meta_data->>'name'),60),''),'Novi član'), left(coalesce(new.raw_user_meta_data->>'level',''),30));
  return new;
end $$;
create trigger club_new_user after insert on auth.users for each row execute function private.new_user();

-- Run by hand in the SQL Editor, once, for the first admin.
create function private.make_admin(p_email text) returns text language plpgsql set search_path='' as $$
declare u uuid; begin
  select id into u from auth.users where lower(email)=lower(trim(p_email));
  if u is null then raise exception 'No account with that email. Register on the club page first.'; end if;
  update public.profiles set role='admin' where id=u; perform private.stop_playing(u); return 'OK, admin: '||p_email;
end $$;
revoke all on all functions in schema private from public;

-- Everything the page shows, already cut down to what this person may see.
create function public.club_data() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare l int:=private.lvl(); u uuid:=auth.uid(); r jsonb; begin
  select jsonb_build_object('club',name,'venue',venue,'contact',contact,'open',open) into r from public.club;
  r:=r||jsonb_build_object(
  'me',(select jsonb_build_object('id',id,'name',name,'role',role,'paid',paid) from public.profiles where id=u),
  'posts',coalesce((select jsonb_agg(jsonb_build_object('id',p.id::text,'t',p.title,'x',case when p.members_only and l<1 then null else p.body end,'pub',p.published,'mem',p.members_only,
     'by',case when l>0 then coalesce(a.name,'Bivši član') end,'at',p.created_at) order by p.created_at desc,p.id desc) from public.posts p left join public.profiles a on a.id=p.author where p.published or l>1),'[]'),
  'sess',coalesce((select jsonb_agg(jsonb_build_object('id',s.id::text,'day',s.day,'time',to_char(s.start_time,'HH24:MI'),'name',s.name,'cap',s.cap,'date',s.d,'taken',b.n,'mine',b.mine,
     'names',case when l>0 then b.names end) order by (s.day+6)%7,s.start_time,s.id)
     from (select *,private.next_date(day,start_time) d from public.sessions) s
     cross join lateral (select count(*) n,coalesce(bool_or(k.user_id=u),false) mine,coalesce(jsonb_agg(q.name order by k.created_at),'[]') names
       from public.bookings k join public.profiles q on q.id=k.user_id where k.session_id=s.id and k.on_date=s.d) b),'[]'),
  'teams',coalesce((select jsonb_agg(jsonb_build_object('id',id::text,'name',name,'own',own) order by id) from public.teams),'[]'),
  'match',coalesce((select jsonb_agg(jsonb_build_object('id',id::text,'h',home::text,'a',away::text,'hs',home_score,'as',away_score,'d',played) order by played desc,id desc) from public.matches),'[]'));
  if l>0 then r:=r||jsonb_build_object(
    'people',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name,'role',role)||case when l>2 then jsonb_build_object('paid',paid) else '{}' end order by name) from public.profiles where role<>'pending'),'[]'),
    'ladder',coalesce((select jsonb_agg(user_id order by pos) from public.ladder),'[]'),
    'res',coalesce((select jsonb_agg(jsonb_build_object('w',coalesce(w.name,'Bivši član'),'l',coalesce(x.name,'Bivši član'),'s',q.sets) order by q.id desc)
      from (select * from public.ladder_results order by id desc limit 8) q left join public.profiles w on w.id=q.winner left join public.profiles x on x.id=q.loser),'[]')); end if;
  if l>2 then r:=r||jsonb_build_object('req',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'name',p.name,'level',p.level,'email',a.email) order by p.created_at)
    from public.profiles p join auth.users a on a.id=p.id where p.role='pending'),'[]')); end if;
  return r;
end $$;

create function public.save_post(p_id bigint,p_title text,p_body text,p_published boolean,p_members_only boolean) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(2);
  if p_id is null then insert into public.posts(title,body,published,members_only,author) values(trim(p_title),trim(p_body),p_published,p_members_only,auth.uid());
  else update public.posts set title=trim(p_title),body=trim(p_body),published=p_published,members_only=p_members_only where id=p_id; end if; end $$;

create function public.save_session(p_id bigint,p_day int,p_time time,p_name text,p_cap int) returns void language plpgsql security definer set search_path='' as $$
declare s public.sessions; d date; begin
  perform private.need(2);
  if p_id is null then insert into public.sessions(day,start_time,name,cap) values(p_day,p_time,trim(p_name),p_cap); return; end if;
  select * into s from public.sessions where id=p_id for update;
  if not found then raise exception 'Termin više ne postoji.'; end if;
  d:=private.next_date(s.day,s.start_time);
  if (s.day,s.start_time)<>(p_day,p_time) then delete from public.bookings where session_id=p_id and on_date=d;
  elsif p_cap<(select count(*) from public.bookings where session_id=p_id and on_date=d) then raise exception 'Već je prijavljeno više članova od tog broja mjesta.'; end if;
  update public.sessions set day=p_day,start_time=p_time,name=trim(p_name),cap=p_cap where id=p_id; end $$;

create function public.save_team(p_id bigint,p_name text,p_own boolean) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(2);
  if p_id is null then insert into public.teams(name,own) values(trim(p_name),p_own); else update public.teams set name=trim(p_name),own=p_own where id=p_id; end if; end $$;

create function public.save_match(p_id bigint,p_home bigint,p_away bigint,p_home_score int,p_away_score int,p_played date) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(2);
  if p_home=p_away then raise exception 'Odaberite dvije različite ekipe.'; end if;
  if p_id is null then insert into public.matches(home,away,home_score,away_score,played) values(p_home,p_away,p_home_score,p_away_score,p_played);
  else update public.matches set home=p_home,away=p_away,home_score=p_home_score,away_score=p_away_score,played=p_played where id=p_id; end if; end $$;

create function public.delete_item(p_kind text,p_id bigint) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(2);
  case p_kind when 'post' then delete from public.posts where id=p_id; when 'sess' then delete from public.sessions where id=p_id;
    when 'team' then delete from public.teams where id=p_id; when 'match' then delete from public.matches where id=p_id;
    else raise exception 'Nepoznata vrsta.'; end case; end $$;

create function public.book(p_session bigint,p_date date,p_on boolean) returns void language plpgsql security definer set search_path='' as $$
declare s public.sessions; begin
  perform private.need(1);
  if private.lvl()=3 and p_on then raise exception 'Administratorski račun ne može rezervirati mjesto.'; end if;
  select * into s from public.sessions where id=p_session for update;
  if not found or p_date is distinct from private.next_date(s.day,s.start_time) then raise exception 'Termin se promijenio. Provjerite novi raspored.'; end if;
  if not p_on then delete from public.bookings where session_id=p_session and on_date=p_date and user_id=auth.uid(); return; end if;
  if exists(select 1 from public.bookings where session_id=p_session and on_date=p_date and user_id=auth.uid()) then return; end if;
  if (select count(*) from public.bookings where session_id=p_session and on_date=p_date)>=s.cap then raise exception 'Termin je popunjen.'; end if;
  insert into public.bookings(session_id,on_date,user_id) values(p_session,p_date,auth.uid()); end $$;

create function public.report_result(p_opponent uuid,p_won boolean,p_sets text) returns void language plpgsql security definer set search_path='' as $$
declare w uuid; l uuid; wp int; lp int; begin
  perform private.need(1);
  if p_won then w:=auth.uid(); l:=p_opponent; else w:=p_opponent; l:=auth.uid(); end if;
  lock table public.ladder in share row exclusive mode;
  select pos into wp from public.ladder where user_id=w; select pos into lp from public.ladder where user_id=l;
  if w=l or wp is null or lp is null then raise exception 'Odaberite protivnika s ljestvice.'; end if;
  insert into public.ladder_results(winner,loser,sets,reported_by) values(w,l,p_sets,auth.uid());
  if wp>lp then update public.ladder set pos=pos+1 where pos>=lp and pos<wp; update public.ladder set pos=lp where user_id=w; end if; end $$;

create function public.set_role(p_user uuid,p_role text) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(3);
  if p_role not in('member','editor','admin') then raise exception 'Nepoznata uloga.'; end if;
  lock table public.profiles in share row exclusive mode;
  update public.profiles set role=p_role where id=p_user;
  if p_role='admin' then perform private.stop_playing(p_user); elsif found then perform private.join_ladder(p_user); end if;
  perform private.admins_left(); end $$;

create function public.set_paid(p_user uuid,p_paid boolean) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(3); update public.profiles set paid=p_paid where id=p_user; end $$;

-- Admins can remove anyone; everyone can delete their own account.
create function public.remove_account(p_user uuid) returns void language plpgsql security definer set search_path='' as $$ declare was text; begin
  if auth.uid() is null or p_user is distinct from auth.uid() then perform private.need(3); end if;
  lock table public.profiles in share row exclusive mode;
  select role into was from public.profiles where id=p_user;
  delete from auth.users where id=p_user;
  if was='admin' then perform private.admins_left(); end if; end $$;

create function public.save_club(p_name text,p_venue text,p_contact text,p_open boolean) returns void language plpgsql security definer set search_path='' as $$ begin
  perform private.need(3); update public.club set name=trim(p_name),venue=trim(p_venue),contact=trim(p_contact),open=p_open where id=1; end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in
    ('club_data','save_post','save_session','save_team','save_match','delete_item','book','report_result','set_role','set_paid','remove_account','save_club') loop
    execute format('revoke all on function %s from public, anon, authenticated',f);
    execute format('grant execute on function %s to authenticated',f);
  end loop; end $$;
grant execute on function public.club_data() to anon;
commit;
