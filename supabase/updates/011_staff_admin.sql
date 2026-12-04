-- 11차 업데이트 (2026-12-04): '클럽장', '부클럽장' 닉네임은 가입하면 바로 클럽장 권한
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.
--
-- 닉네임은 한 사람만 쓸 수 있어서(중복 불가) '클럽장'과 '부클럽장'은 먼저 가입한 한 명만 가져갑니다.
-- 그러니 링크를 회원에게 뿌리기 전에 TONY와 운영진이 먼저 가입해 두세요.
-- 사칭 방지: '클럽장'이 들어간 다른 닉네임(예: 클럽장님, 진짜클럽장, 부클럽장2)은 가입이 막혀요.
-- 운영진이 더 있으면 다른 닉네임으로 가입한 뒤 클럽장 관리 화면에서 등급을 '클럽장'으로 바꿔 주세요.

create or replace function public.staff_role_for(nick text) returns text
language sql immutable set search_path = public as $$
  select case when nick in ('클럽장', '부클럽장') then 'admin' else 'member' end
$$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  nick text := trim(new.raw_user_meta_data->>'nickname');
  squeezed text := regexp_replace(coalesce(nick, ''), '[[:space:][:punct:]]', '', 'g');
begin
  if squeezed like '%클럽장%' and nick not in ('클럽장', '부클럽장') then
    raise exception '"클럽장"이 들어간 닉네임은 운영진만 쓸 수 있어요. 다른 닉네임을 골라 주세요';
  end if;
  insert into public.profiles (id, nickname, industry, role)
  values (new.id, nick, coalesce(new.raw_user_meta_data->>'industry',''), public.staff_role_for(nick));
  insert into public.member_private (id, age_group, gender)
  values (new.id, nullif(new.raw_user_meta_data->>'age_group',''), nullif(new.raw_user_meta_data->>'gender',''));
  return new;
end $$;

-- 이미 가입해 있다면 지금 바로 권한 부여
update public.profiles set role = 'admin' where nickname in ('클럽장', '부클럽장') and role <> 'admin';

-- 확인: 클럽장 권한을 가진 계정 목록
select nickname, role, created_at from public.profiles where role = 'admin' order by created_at;
