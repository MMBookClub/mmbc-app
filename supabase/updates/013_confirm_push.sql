-- 013: 모임장이 참여를 "확정"하면 그 회원에게 푸시 알림 (참여 확정 여부를 헷갈리지 않도록)
-- Supabase SQL Editor 새 탭에 이 파일 전체를 붙여넣고 Run 하세요. 여러 번 실행해도 괜찮아요.

create or replace function public.notify_app() returns trigger
language plpgsql security definer set search_path = public as $$
declare payload jsonb;
begin
  if tg_table_name = 'gatherings' and tg_op = 'INSERT' then
    payload := jsonb_build_object('kind', 'new_gathering', 'id', new.id);
  elsif tg_table_name = 'leader_applications' and new.status = 'approved' and old.status is distinct from 'approved' then
    payload := jsonb_build_object('kind', 'leader_approved', 'id', new.id);
  elsif tg_table_name = 'participations' and new.status = 'confirmed' and old.status is distinct from 'confirmed' then
    payload := jsonb_build_object('kind', 'participation_confirmed', 'id', new.id);
  end if;
  if payload is not null then
    perform net.http_post(url := 'https://mmbc-app.vercel.app/api/notify', body := payload,
                          headers := '{"Content-Type": "application/json"}'::jsonb);
  end if;
  return new;
end $$;

drop trigger if exists participations_notify on public.participations;
create trigger participations_notify after update of status on public.participations
  for each row execute function public.notify_app();
