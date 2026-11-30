-- 5차 업데이트 (2026-11-30): 회원가입 성별 추가, 모임장도 우수참여자 후보
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.

alter table public.member_private add column if not exists gender text;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, nickname, industry)
  values (new.id, trim(new.raw_user_meta_data->>'nickname'), coalesce(new.raw_user_meta_data->>'industry',''));
  insert into public.member_private (id, name, age, gender)
  values (new.id, nullif(new.raw_user_meta_data->>'name',''), nullif(new.raw_user_meta_data->>'age','')::int,
          nullif(new.raw_user_meta_data->>'gender',''));
  return new;
end $$;

drop function if exists public.list_members();
create or replace function public.list_members() returns table
  (id uuid, nickname text, industry text, role text, created_at timestamptz, name text, age int, gender text)
language sql stable security definer set search_path = public as $$
  select p.id, p.nickname, p.industry, p.role, p.created_at, m.name, m.age, m.gender
  from profiles p left join member_private m on m.id = p.id
  where public.is_admin() order by p.created_at desc
$$;

create or replace function public.cast_vote(g uuid, candidate uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member_of(g) and not public.is_leader_of(g) then
    raise exception '세션 참여자만 투표할 수 있습니다'; end if;
  if exists (select 1 from gatherings where id = g and status = 'closed') then
    raise exception '종료된 모임입니다'; end if;
  if not exists (select 1 from participations where gathering_id = g and user_id = candidate and status <> 'rejected')
     and not exists (select 1 from gatherings where id = g and leader_id = candidate) then
    raise exception '후보가 아닙니다'; end if;
  if candidate = auth.uid() then raise exception '자기 자신에게는 투표할 수 없습니다'; end if;
  insert into votes (gathering_id, voter_id, candidate_id) values (g, auth.uid(), candidate)
    on conflict (gathering_id, voter_id) do update set candidate_id = excluded.candidate_id, created_at = now();
end $$;
