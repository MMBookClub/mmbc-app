-- 12차 업데이트 (2026-12-06): 회원가입 시 '근무 지역' 필수 (모임 장소 정하는 용도)
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.
-- 꼭 새 버전 사이트가 배포된 뒤에 실행해 주세요. (먼저 실행하면 옛 화면에서는 가입이 막혀요)
--
-- 개인정보 최소화: 회사명·주소가 아니라 '여의도', '공덕·마포' 같은 동네 단위만 받아요.
-- 연령대·성별처럼 클럽장만 볼 수 있고, 탈퇴하면 함께 지워져요.
-- 이미 가입한 회원은 강제하지 않아요. 내 닉네임 메뉴에서 원하면 직접 입력할 수 있어요.

alter table public.member_private add column if not exists work_area text;
alter table public.member_private drop constraint if exists member_private_work_area_len;
alter table public.member_private add constraint member_private_work_area_len
  check (work_area is null or char_length(work_area) between 1 and 20);

-- 가입: 근무 지역이 비어 있으면 가입을 막습니다 (011의 운영진 닉네임 규칙은 그대로 유지)
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  nick text := trim(new.raw_user_meta_data->>'nickname');
  squeezed text := regexp_replace(coalesce(nick, ''), '[[:space:][:punct:]]', '', 'g');
  area text := nullif(trim(coalesce(new.raw_user_meta_data->>'work_area', '')), '');
begin
  if squeezed like '%클럽장%' and nick not in ('클럽장', '부클럽장') then
    raise exception '"클럽장"이 들어간 닉네임은 운영진만 쓸 수 있어요. 다른 닉네임을 골라 주세요';
  end if;
  if area is null then
    raise exception '근무 지역을 선택해 주세요. 입력 칸이 안 보이면 화면을 새로고침해 주세요';
  end if;
  insert into public.profiles (id, nickname, industry, role)
  values (new.id, nick, coalesce(new.raw_user_meta_data->>'industry',''), public.staff_role_for(nick));
  insert into public.member_private (id, age_group, gender, work_area)
  values (new.id, nullif(new.raw_user_meta_data->>'age_group',''), nullif(new.raw_user_meta_data->>'gender',''), left(area, 20));
  return new;
end $$;

-- 기존 회원이 스스로 근무 지역을 넣거나 바꾸기 (빈 값이면 지움)
create or replace function public.set_my_work_area(area text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception '로그인이 필요합니다'; end if;
  insert into member_private (id, work_area) values (auth.uid(), left(nullif(trim(area), ''), 20))
  on conflict (id) do update set work_area = excluded.work_area;
end $$;
revoke execute on function public.set_my_work_area(text) from public, anon;
grant execute on function public.set_my_work_area(text) to authenticated;

-- 내 근무 지역 보기 (본인 것만)
create or replace function public.my_work_area() returns text
language sql stable security definer set search_path = public as $$
  select work_area from member_private where id = auth.uid()
$$;
revoke execute on function public.my_work_area() from public, anon;
grant execute on function public.my_work_area() to authenticated;

-- 클럽장 회원 목록에 근무 지역 추가
drop function if exists public.list_members();
create or replace function public.list_members() returns table
  (id uuid, nickname text, industry text, role text, created_at timestamptz, age_group text, gender text, work_area text)
language sql stable security definer set search_path = public as $$
  select p.id, p.nickname, p.industry, p.role, p.created_at, m.age_group, m.gender, m.work_area
  from profiles p left join member_private m on m.id = p.id
  where public.is_admin() order by p.created_at desc
$$;
revoke execute on function public.list_members() from public, anon;
grant execute on function public.list_members() to authenticated;

-- 확인: 근무 지역별 회원 수
select coalesce(m.work_area, '(미입력)') as 근무지역, count(*) as 회원수
from public.profiles p left join public.member_private m on m.id = p.id
group by 1 order by 2 desc;
