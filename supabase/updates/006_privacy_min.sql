-- 6차 업데이트 (2026-11-30): 개인정보 최소화
-- 성함·나이 대신 연령대, 탈퇴하기, 모임장 계좌는 그 모임 참여자에게만 + 모임 종료 시 자동 삭제
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.

-- 1) 연령대로 바꾸고, 이미 저장된 성함·나이는 지웁니다
alter table public.member_private add column if not exists age_group text;
alter table public.member_private add column if not exists gender text;
update public.member_private set age_group = coalesce(age_group,
  case when age is null then null when age >= 60 then '60대 이상'
       else (age / 10 * 10)::text || '대 ' || case when age % 10 <= 3 then '초반' when age % 10 <= 6 then '중반' else '후반' end end);
update public.member_private set name = null, age = null;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, nickname, industry)
  values (new.id, trim(new.raw_user_meta_data->>'nickname'), coalesce(new.raw_user_meta_data->>'industry',''));
  insert into public.member_private (id, age_group, gender)
  values (new.id, nullif(new.raw_user_meta_data->>'age_group',''), nullif(new.raw_user_meta_data->>'gender',''));
  return new;
end $$;

drop function if exists public.list_members();
create or replace function public.list_members() returns table
  (id uuid, nickname text, industry text, role text, created_at timestamptz, age_group text, gender text)
language sql stable security definer set search_path = public as $$
  select p.id, p.nickname, p.industry, p.role, p.created_at, m.age_group, m.gender
  from profiles p left join member_private m on m.id = p.id
  where public.is_admin() order by p.created_at desc
$$;

-- 2) 탈퇴: 탈퇴한 모임장의 지난 모임 기록은 남기되 모임장 칸만 비웁니다
alter table public.gatherings alter column leader_id drop not null;
alter table public.gatherings drop constraint if exists gatherings_leader_id_fkey;
alter table public.gatherings add constraint gatherings_leader_id_fkey foreign key (leader_id) references public.profiles(id) on delete set null;
alter table public.posts alter column author_id drop not null;
alter table public.posts drop constraint if exists posts_author_id_fkey;
alter table public.posts add constraint posts_author_id_fkey foreign key (author_id) references public.profiles(id) on delete set null;

create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception '로그인이 필요합니다'; end if;
  if exists (select 1 from gatherings where leader_id = auth.uid() and status <> 'closed') then
    raise exception '진행 중인 내 모임을 먼저 종료해 주세요'; end if;
  delete from auth.users where id = auth.uid();
end $$;

-- 3) 모임장 계좌: 일반 조회에서 숨기고, 그 모임 참여자·모임장·클럽장에게만 보여줍니다
revoke select on public.gatherings from anon, authenticated;
grant select (id, kind, category, title, inviter, description, leader_id, capacity, location, s1_at, s2_at,
  deposit, book_cost, cover_url, status, created_at) on public.gatherings to authenticated;

drop function if exists public.list_gatherings();
create or replace function public.list_gatherings()
returns table (id uuid, kind text, category text, title text, inviter text, description text,
  leader_id uuid, leader_nickname text, capacity int, location text, s1_at timestamptz, s2_at timestamptz,
  bank text, account_no text, account_holder text, deposit int, book_cost int, status text, created_at timestamptz,
  confirmed_count bigint, pending_count bigint, my_status text, cover_url text)
language sql stable security definer set search_path = public as $$
  select g.id, g.kind, g.category, g.title, g.inviter, g.description, g.leader_id, coalesce(p.nickname, '탈퇴회원'), g.capacity, g.location,
    g.s1_at, g.s2_at,
    case when ok.v then g.bank end, case when ok.v then g.account_no end, case when ok.v then g.account_holder end,
    g.deposit, g.book_cost, g.status, g.created_at,
    (select count(*) from participations x where x.gathering_id = g.id and x.status = 'confirmed'),
    (select count(*) from participations x where x.gathering_id = g.id and x.status = 'pending'),
    (select x.status from participations x where x.gathering_id = g.id and x.user_id = auth.uid()),
    g.cover_url
  from gatherings g left join profiles p on p.id = g.leader_id
  cross join lateral (select auth.uid() is not null and (g.leader_id = auth.uid() or public.is_admin()
      or exists (select 1 from participations x where x.gathering_id = g.id and x.user_id = auth.uid() and x.status <> 'rejected')) as v) ok
  order by g.s1_at asc
$$;
grant execute on function public.list_gatherings() to anon, authenticated;

-- 모임이 종료되면 계좌 정보를 자동으로 지웁니다
create or replace function public.clear_account_on_close() returns trigger
language plpgsql as $$
begin
  if new.status = 'closed' then new.bank := null; new.account_no := null; new.account_holder := null; end if;
  return new;
end $$;
drop trigger if exists gatherings_clear_account on public.gatherings;
create trigger gatherings_clear_account before update on public.gatherings for each row execute function public.clear_account_on_close();
update public.gatherings set bank = null, account_no = null, account_holder = null where status = 'closed';
