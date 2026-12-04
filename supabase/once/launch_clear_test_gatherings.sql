-- 회원 오픈 전 1회용 (2026-12-04): 테스트로 만든 모임 전부 삭제
-- ⚠️ 오픈 전에 딱 한 번만 실행하세요. 회원이 모임을 만든 뒤에 실행하면 진짜 모임까지 지워져요.
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요.
--
-- 지워지는 것: 모든 모임과 그 모임에 딸린 참여 신청·출석/보증금 기록·생각할거리·답글·투표·책 별점
-- 남는 것: 회원 계정, 모임장 신청 기록, 알림 구독

begin;
delete from public.gatherings;   -- 참여, 생각할거리, 답글, 투표, 별점은 함께 자동 삭제(on delete cascade)
delete from public.push_log;     -- 테스트 모임에 대해 이미 보낸 알림 기록
commit;

-- 확인: 아래 숫자가 모두 0 이면 끝
select (select count(*) from public.gatherings) as 모임,
       (select count(*) from public.participations) as 참여,
       (select count(*) from public.posts) as 생각할거리,
       (select count(*) from public.comments) as 답글,
       (select count(*) from public.votes) as 투표,
       (select count(*) from public.book_ratings) as 별점;
