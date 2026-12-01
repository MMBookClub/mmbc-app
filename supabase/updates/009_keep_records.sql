-- 9차 업데이트 (2026-12-01): 탈퇴해도 생각할거리 답글과 책 별점은 모임 기록으로 남김 ('탈퇴회원'으로 표시)
-- Supabase > SQL Editor > + (새 쿼리) 에 이 내용만 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.

-- 1) 답글: 작성자 칸만 비우고 글은 남김
alter table public.comments alter column user_id drop not null;
alter table public.comments drop constraint if exists comments_user_id_fkey;
alter table public.comments add constraint comments_user_id_fkey foreign key (user_id) references public.profiles(id) on delete set null;

-- 2) 별점: 작성자 칸만 비우고 점수는 평균에 남김
alter table public.book_ratings add column if not exists id uuid not null default gen_random_uuid();
alter table public.book_ratings drop constraint if exists book_ratings_pkey;
alter table public.book_ratings add constraint book_ratings_pkey primary key (id);
alter table public.book_ratings alter column user_id drop not null;
alter table public.book_ratings drop constraint if exists book_ratings_one_per_user;
alter table public.book_ratings add constraint book_ratings_one_per_user unique (gathering_id, user_id);
alter table public.book_ratings drop constraint if exists book_ratings_user_id_fkey;
alter table public.book_ratings add constraint book_ratings_user_id_fkey foreign key (user_id) references public.profiles(id) on delete set null;
