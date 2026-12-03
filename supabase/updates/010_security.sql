-- 10차 업데이트 (2026-12-03): 보안 점검 후 잠금 강화
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.
-- 앱 화면이나 기능은 그대로이고, 앱을 거치지 않고 데이터베이스를 직접 건드리는 시도만 막습니다.

-- 1) 참여 기록: 모임장은 신청 상태와 출석/지각/생각할거리 체크만 바꿀 수 있음
--    (참여 기록을 다른 모임이나 다른 회원으로 옮기는 것 차단)
revoke update on public.participations from anon, authenticated;
grant update (status, s1_absent, s1_late, s1_hw, s2_absent, s2_late, s2_hw) on public.participations to authenticated;

-- 2) 모임: 모임장이 모임장 칸, 모임 종류(정규/특별), 만든 시각은 바꿀 수 없음
revoke update on public.gatherings from anon, authenticated;
grant update (category, title, inviter, description, capacity, location, s1_at, s2_at, bank, account_no, account_holder,
  deposit, book_cost, cover_url, status, online, zoom_url) on public.gatherings to authenticated;

-- 3) 줌 링크는 https://...zoom.us/... 형식만 저장 (악성 링크로 회원을 속이는 것 차단)
alter table public.gatherings drop constraint if exists gatherings_zoom_url_check;
alter table public.gatherings add constraint gatherings_zoom_url_check
  check (zoom_url is null or zoom_url ~* '^https://([a-z0-9-]+\.)*zoom\.(us|com)/[^[:space:]]+$') not valid;

-- 책 사진 주소는 우리 Supabase 저장소 주소만
alter table public.gatherings drop constraint if exists gatherings_cover_url_check;
alter table public.gatherings add constraint gatherings_cover_url_check
  check (cover_url is null or cover_url like 'https://mszhfnjrzljaqzotjeag.supabase.co/storage/v1/object/public/covers/%') not valid;

-- 4) 글자 수 상한 (아주 긴 글로 화면이나 저장 용량을 망가뜨리는 것 차단). 기존 글은 검사하지 않음
alter table public.profiles drop constraint if exists profiles_industry_len;
alter table public.profiles add constraint profiles_industry_len check (char_length(industry) <= 50) not valid;
alter table public.gatherings drop constraint if exists gatherings_text_len;
alter table public.gatherings add constraint gatherings_text_len check (
  char_length(title) <= 100 and char_length(category) <= 30 and char_length(location) <= 200
  and coalesce(char_length(description), 0) <= 3000 and coalesce(char_length(inviter), 0) <= 50) not valid;
alter table public.posts drop constraint if exists posts_text_len;
alter table public.posts add constraint posts_text_len check (char_length(title) <= 200 and char_length(body) <= 5000) not valid;
alter table public.comments drop constraint if exists comments_body_len;
alter table public.comments add constraint comments_body_len check (char_length(body) <= 3000) not valid;
alter table public.leader_applications drop constraint if exists apps_text_len;
alter table public.leader_applications add constraint apps_text_len check (
  char_length(reason) <= 2000 and char_length(bank) <= 30 and char_length(account_no) <= 40 and char_length(account_holder) <= 30) not valid;

-- 5) 책 사진 저장소: 사진 파일(jpg/png/webp)만, 2MB 이하
update storage.buckets set file_size_limit = 2097152, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
  where id = 'covers';

-- 6) 로그인하지 않은 사람은 로그인이 필요한 기능 함수를 부를 수 없음 (모임 목록만 공개)
revoke execute on function public.join_gathering(uuid) from public, anon;
revoke execute on function public.apply_leader(text, text, text, text) from public, anon;
revoke execute on function public.decide_application(uuid, boolean) from public, anon;
revoke execute on function public.set_role(uuid, text) from public, anon;
revoke execute on function public.list_members() from public, anon;
revoke execute on function public.cast_vote(uuid, uuid) from public, anon;
revoke execute on function public.vote_results(uuid) from public, anon;
revoke execute on function public.save_push_subscription(text, text, text) from public, anon;
revoke execute on function public.delete_push_subscription(text) from public, anon;
revoke execute on function public.delete_my_account() from public, anon;
revoke execute on function public.rate_book(uuid, int) from public, anon;
grant execute on function public.join_gathering(uuid), public.apply_leader(text, text, text, text),
  public.decide_application(uuid, boolean), public.set_role(uuid, text), public.list_members(),
  public.cast_vote(uuid, uuid), public.vote_results(uuid), public.save_push_subscription(text, text, text),
  public.delete_push_subscription(text), public.delete_my_account(), public.rate_book(uuid, int) to authenticated;
