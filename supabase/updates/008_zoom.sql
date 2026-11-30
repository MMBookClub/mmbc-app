-- 8차 업데이트 (2026-11-30): 줌 온라인 모임
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.

-- 1) 온라인 여부와 줌 링크
alter table public.gatherings add column if not exists online boolean not null default false;
alter table public.gatherings add column if not exists zoom_url text;
-- 온라인 여부는 누구나 볼 수 있고, 줌 링크는 계좌처럼 참여자에게만 (아래 목록 함수로만 전달)
grant select (online) on public.gatherings to authenticated;

-- 2) 모임이 종료되면 계좌와 함께 줌 링크도 지웁니다
create or replace function public.clear_account_on_close() returns trigger
language plpgsql as $$
begin
  if new.status = 'closed' then new.bank := null; new.account_no := null; new.account_holder := null; new.zoom_url := null; end if;
  return new;
end $$;
update public.gatherings set zoom_url = null where status = 'closed';

-- 3) 모임 목록에 온라인 여부와 (참여자에게만) 줌 링크 추가
drop function if exists public.list_gatherings();
create or replace function public.list_gatherings()
returns table (id uuid, kind text, category text, title text, inviter text, description text,
  leader_id uuid, leader_nickname text, capacity int, location text, s1_at timestamptz, s2_at timestamptz,
  bank text, account_no text, account_holder text, deposit int, book_cost int, status text, created_at timestamptz,
  confirmed_count bigint, pending_count bigint, my_status text, cover_url text,
  my_rating int, avg_rating numeric, rating_count bigint, online boolean, zoom_url text)
language sql stable security definer set search_path = public as $$
  select g.id, g.kind, g.category, g.title, g.inviter, g.description, g.leader_id, coalesce(p.nickname, '탈퇴회원'), g.capacity, g.location,
    g.s1_at, g.s2_at,
    case when ok.v then g.bank end, case when ok.v then g.account_no end, case when ok.v then g.account_holder end,
    g.deposit, g.book_cost, g.status, g.created_at,
    (select count(*) from participations x where x.gathering_id = g.id and x.status = 'confirmed'),
    (select count(*) from participations x where x.gathering_id = g.id and x.status = 'pending'),
    (select x.status from participations x where x.gathering_id = g.id and x.user_id = auth.uid()),
    g.cover_url,
    (select r.score::int from book_ratings r where r.gathering_id = g.id and r.user_id = auth.uid()),
    case when g.status = 'closed' then (select round(avg(r.score), 1) from book_ratings r where r.gathering_id = g.id) end,
    case when g.status = 'closed' then (select count(*) from book_ratings r where r.gathering_id = g.id) end,
    g.online, case when ok.v then g.zoom_url end
  from gatherings g left join profiles p on p.id = g.leader_id
  cross join lateral (select auth.uid() is not null and (g.leader_id = auth.uid() or public.is_admin()
      or exists (select 1 from participations x where x.gathering_id = g.id and x.user_id = auth.uid() and x.status <> 'rejected')) as v) ok
  order by g.s1_at asc
$$;
grant execute on function public.list_gatherings() to anon, authenticated;
