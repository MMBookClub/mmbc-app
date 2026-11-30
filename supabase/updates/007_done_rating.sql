-- 7차 업데이트 (2026-11-30): 완료된 모임 + 책 별점
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.

-- 1) 책 별점 (0~10점, 별 5개 = 10점). 참여자·모임장이 각자 하나씩, 언제든 수정 가능
create table if not exists public.book_ratings (
  gathering_id uuid not null references public.gatherings(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  score smallint not null check (score between 0 and 10),
  updated_at timestamptz not null default now(),
  primary key (gathering_id, user_id)
);
alter table public.book_ratings enable row level security;
drop policy if exists "ratings own read" on public.book_ratings;
create policy "ratings own read" on public.book_ratings for select to authenticated using (user_id = auth.uid());

create or replace function public.rate_book(g uuid, p_score int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception '로그인이 필요합니다'; end if;
  if p_score is null or p_score < 0 or p_score > 10 then raise exception '별점은 0~10점이에요'; end if;
  if not public.is_member_of(g) and not public.is_leader_of(g) then raise exception '이 모임 참여자만 별점을 줄 수 있어요'; end if;
  insert into book_ratings (gathering_id, user_id, score) values (g, auth.uid(), p_score)
  on conflict (gathering_id, user_id) do update set score = excluded.score, updated_at = now();
end $$;
grant execute on function public.rate_book(uuid, int) to authenticated;

-- 2) 완료된 모임: 회원이면 누구나 생각할거리와 댓글을 볼 수 있어요 (댓글 쓰기는 진행 중인 모임 참여자만)
drop policy if exists "posts read closed" on public.posts;
create policy "posts read closed" on public.posts for select to authenticated
  using (exists (select 1 from public.gatherings g where g.id = gathering_id and g.status = 'closed'));
drop policy if exists "comments write" on public.comments;
create policy "comments write" on public.comments for insert to authenticated
  with check (user_id = auth.uid() and exists (select 1 from public.posts p join public.gatherings g on g.id = p.gathering_id
    where p.id = post_id and g.status <> 'closed' and (public.is_member_of(g.id) or public.is_leader_of(g.id) or public.is_admin())));

-- 3) 모임 목록에 내 별점과 (종료된 모임만) 평균 별점 추가
drop function if exists public.list_gatherings();
create or replace function public.list_gatherings()
returns table (id uuid, kind text, category text, title text, inviter text, description text,
  leader_id uuid, leader_nickname text, capacity int, location text, s1_at timestamptz, s2_at timestamptz,
  bank text, account_no text, account_holder text, deposit int, book_cost int, status text, created_at timestamptz,
  confirmed_count bigint, pending_count bigint, my_status text, cover_url text,
  my_rating int, avg_rating numeric, rating_count bigint)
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
    case when g.status = 'closed' then (select count(*) from book_ratings r where r.gathering_id = g.id) end
  from gatherings g left join profiles p on p.id = g.leader_id
  cross join lateral (select auth.uid() is not null and (g.leader_id = auth.uid() or public.is_admin()
      or exists (select 1 from participations x where x.gathering_id = g.id and x.user_id = auth.uid() and x.status <> 'rejected')) as v) ok
  order by g.s1_at asc
$$;
grant execute on function public.list_gatherings() to anon, authenticated;
