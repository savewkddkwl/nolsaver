-- ============================================================
-- 놀세이버 간편 일정관리 — Supabase 세팅 SQL (한 번에 실행)
-- 프로젝트: nolsaver-schedule (uawnmverfqqwbncuofta, ap-northeast-2 서울)
-- ============================================================

-- 1. 아동(정기일정) ------------------------------------------
create table if not exists public.children (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  teacher_name text not null,
  weekday integer[] not null default '{}',   -- 0=일, 1=월 ... 6=토 (여러 요일 가능)
  start_time text not null default '17:30',
  end_time text not null default '19:30',
  note text not null default '',
  start_date date,
  end_date date,
  contract_change_needed boolean not null default false,
  prev_schedule_summary text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2. 날짜별 변동/취소/추가 일정 기록 ----------------------------
-- status: 'rescheduled' = 사전 일정 변동 및 취소, 'same_day_cancel' = 당일 일정 변동 및 취소,
--         'extra' = 추가 일정 (새 회기) — 변동 카운트(교사사유·아동사유·사전·당일)에서는 제외, 보고누락 판정에는 포함
create table if not exists public.schedule_events (
  id uuid primary key default gen_random_uuid(),
  child_id uuid not null references public.children(id) on delete cascade,
  event_date date not null,
  status text not null check (status in ('rescheduled', 'same_day_cancel', 'extra')),
  reason_owner text not null check (reason_owner in ('nolsaver', 'child')),
  reason_text text not null default '',
  new_date date,
  new_time text,
  new_end_time text,
  reported_at timestamptz not null default now(),
  is_late_report boolean not null default false,
  late_override text check (late_override in ('ok', 'missed')),
  created_by_role text not null default 'sharer' check (created_by_role in ('sharer', 'admin')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 같은 날짜에 여러 일정(정기 수업 + 추가 일정 = 2회기, 추가 일정 2건 등)을 기록할 수 있도록
-- (child_id, event_date) 유니크 제약을 두지 않는다. 기존 DB에 남아 있으면 제거하고 조회용 인덱스만 둔다.
alter table public.schedule_events drop constraint if exists schedule_events_child_date_key;
create index if not exists idx_schedule_events_child_date on public.schedule_events(child_id, event_date);

-- 기존 DB용 마이그레이션: status CHECK 제약에 'extra' 추가 (여러 번 실행해도 안전)
alter table public.schedule_events drop constraint if exists schedule_events_status_check;
alter table public.schedule_events add constraint schedule_events_status_check
  check (status in ('rescheduled', 'same_day_cancel', 'extra'));

-- 보고누락 자동 판정 트리거
-- 규칙: 상태(rescheduled=사전 일정 변동 및 취소 / same_day_cancel=당일 일정 변동 및 취소 / extra=추가 일정·새 회기)와 무관하게
--       변동·취소는 new_date가 있으면 원래 일정과 변경 일정 중 '더 빠른 날짜'의 수업 시작 시간 이전에 보고해야 하며,
--       그 시각이 지난 뒤에 기록하면 보고누락(is_late_report = true).
--       new_date가 비어 있으면(그냥 취소) 원래 일정의 수업 시작 시간이 기준.
--       'extra'(추가 일정·새 회기)는 해당 날짜(event_date)의 추가 수업 시작 시각(new_time, 없으면 정기 start_time)이 기준이며,
--       그 시각이 지난 뒤에 기록하면 보고누락(is_late_report = true).
--       late_override = 'ok' → 정상 보고 처리, 'missed' → 보고누락 처리 (관리자 수동 조정)
create or replace function public.schedule_events_before_write()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_child public.children;
  v_orig_ts timestamptz;
  v_new_ts timestamptz;
  v_deadline timestamptz;
  v_new_start text;
  v_start text;
begin
  select * into v_child from public.children where id = new.child_id;
  if not found then
    raise exception 'child not found';
  end if;

  v_start := coalesce(nullif(v_child.start_time, ''), '00:00');
  v_orig_ts := ((new.event_date + v_start::time)::timestamp at time zone 'Asia/Seoul');

  if new.status = 'extra' then
    v_new_start := coalesce(nullif(new.new_time, ''), v_start);
    v_deadline := ((new.event_date + v_new_start::time)::timestamp at time zone 'Asia/Seoul');
  elsif new.new_date is not null then
    v_new_start := coalesce(nullif(new.new_time, ''), v_start);
    v_new_ts := ((new.new_date + v_new_start::time)::timestamp at time zone 'Asia/Seoul');
    v_deadline := least(v_orig_ts, v_new_ts);
  else
    v_deadline := v_orig_ts;
  end if;

  if new.late_override = 'missed' then
    new.is_late_report := true;
  elsif new.late_override = 'ok' then
    new.is_late_report := false;
  else
    new.is_late_report := coalesce(new.reported_at, now()) > v_deadline;
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_schedule_events_before_write on public.schedule_events;
create trigger trg_schedule_events_before_write
  before insert or update on public.schedule_events
  for each row execute function public.schedule_events_before_write();

-- 3. 알림 ------------------------------------------------------
create table if not exists public.alerts (
  id uuid primary key default gen_random_uuid(),
  child_id uuid references public.children(id) on delete cascade,
  message text not null,
  resolved boolean not null default false,
  created_at timestamptz not null default now()
);

-- 4. 설정 ------------------------------------------------------
create table if not exists public.settings (
  key text primary key,
  value text,
  updated_at timestamptz not null default now()
);

insert into public.settings (key, value) values
  ('missed_limit', '5'),
  ('missed_warn', '4'),
  ('nolsaver_limit', null),
  ('child_limit', null),
  ('memo', '')
on conflict (key) do nothing;

-- 5. 관리자 PIN (비공개 테이블 + RPC) ---------------------------
-- PIN 원문/해시는 anon에게 공개되지 않음. RPC로만 확인/설정.
create table if not exists public.admin_config (
  id integer primary key default 1 check (id = 1),
  pin_hash text,
  updated_at timestamptz not null default now()
);
insert into public.admin_config (id, pin_hash) values (1, null)
on conflict (id) do nothing;

create or replace function public.admin_pin_is_set()
returns boolean
language sql
security definer
set search_path = public
as $$
  select coalesce((select pin_hash is not null from public.admin_config where id = 1), false);
$$;

create or replace function public.admin_check_pin(p_pin text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  h text;
begin
  select pin_hash into h from public.admin_config where id = 1;
  if h is null then
    return false;
  end if;
  return h = encode(sha256(convert_to(coalesce(p_pin, ''), 'UTF8')), 'hex');
end;
$$;

create or replace function public.admin_set_pin(p_old text, p_new text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  h text;
begin
  if length(coalesce(p_new, '')) < 4 then
    return false;
  end if;
  select pin_hash into h from public.admin_config where id = 1;
  if h is not null and h <> encode(sha256(convert_to(coalesce(p_old, ''), 'UTF8')), 'hex') then
    return false;
  end if;
  update public.admin_config
     set pin_hash = encode(sha256(convert_to(p_new, 'UTF8')), 'hex'), updated_at = now()
   where id = 1;
  return true;
end;
$$;

-- 5-1. 놀세이버 PIN (비공개 테이블 + RPC) -----------------------
-- 놀세이버(놀이 교사) 이름별 PIN 해시만 보관. anon에게 테이블/해시는 공개되지 않고 RPC로만 확인/설정.
create table if not exists public.teacher_pins (
  teacher_name text primary key,
  pin_hash text not null,
  updated_at timestamptz not null default now()
);

create or replace function public.teacher_pin_is_set(p_name text)
returns boolean
language sql
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.teacher_pins
     where teacher_name = trim(coalesce(p_name, '')) and pin_hash is not null
  );
$$;

create or replace function public.teacher_check_pin(p_name text, p_pin text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  h text;
begin
  select pin_hash into h from public.teacher_pins
   where teacher_name = trim(coalesce(p_name, ''));
  if h is null then
    return false;
  end if;
  return h = encode(sha256(convert_to(coalesce(p_pin, ''), 'UTF8')), 'hex');
end;
$$;

-- 기존 PIN이 없을 때는 p_old를 무시하고 최초 설정, 이미 있으면 p_old가 일치할 때만 변경
create or replace function public.teacher_set_pin(p_name text, p_old text, p_new text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  h text;
begin
  if v_name = '' or length(coalesce(p_new, '')) < 4 then
    return false;
  end if;
  select pin_hash into h from public.teacher_pins where teacher_name = v_name;
  if h is not null and h <> encode(sha256(convert_to(coalesce(p_old, ''), 'UTF8')), 'hex') then
    return false;
  end if;
  insert into public.teacher_pins (teacher_name, pin_hash, updated_at)
  values (v_name, encode(sha256(convert_to(p_new, 'UTF8')), 'hex'), now())
  on conflict (teacher_name) do update
    set pin_hash = excluded.pin_hash, updated_at = now();
  return true;
end;
$$;

-- 관리자 PIN이 맞으면 해당 놀세이버 PIN을 삭제해 다시 설정할 수 있게 한다.
create or replace function public.admin_reset_teacher_pin(p_admin_pin text, p_name text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
begin
  if v_name = '' then
    return false;
  end if;
  if not public.admin_check_pin(p_admin_pin) then
    return false;
  end if;
  delete from public.teacher_pins where teacher_name = v_name;
  return true;
end;
$$;

-- 6. 권한 / RLS ------------------------------------------------
grant usage on schema public to anon, authenticated;

grant select, insert, update, delete on public.children, public.schedule_events, public.alerts, public.settings to anon, authenticated;
revoke all on public.admin_config from anon, authenticated;
revoke all on public.teacher_pins from anon, authenticated;

grant execute on function public.admin_pin_is_set() to anon, authenticated;
grant execute on function public.admin_check_pin(text) to anon, authenticated;
grant execute on function public.admin_set_pin(text, text) to anon, authenticated;
revoke all on function public.teacher_pin_is_set(text) from public;
revoke all on function public.teacher_check_pin(text, text) from public;
revoke all on function public.teacher_set_pin(text, text, text) from public;
revoke all on function public.admin_reset_teacher_pin(text, text) from public;
grant execute on function public.teacher_pin_is_set(text) to anon, authenticated;
grant execute on function public.teacher_check_pin(text, text) to anon, authenticated;
grant execute on function public.teacher_set_pin(text, text, text) to anon, authenticated;
grant execute on function public.admin_reset_teacher_pin(text, text) to anon, authenticated;

alter table public.children enable row level security;
alter table public.schedule_events enable row level security;
alter table public.alerts enable row level security;
alter table public.settings enable row level security;
alter table public.admin_config enable row level security;
alter table public.teacher_pins enable row level security;

-- 링크만 알면 누구나 접속하는 화면: 공개 4개 테이블은 anon 읽기/쓰기 허용
-- (관리자 전용 기능은 admin.html 화면의 PIN 잠금으로 가려짐)
drop policy if exists "children_select_all" on public.children;
create policy "children_select_all" on public.children for select to anon, authenticated using (true);
drop policy if exists "children_insert_all" on public.children;
create policy "children_insert_all" on public.children for insert to anon, authenticated with check (true);
drop policy if exists "children_update_all" on public.children;
create policy "children_update_all" on public.children for update to anon, authenticated using (true) with check (true);
drop policy if exists "children_delete_all" on public.children;
create policy "children_delete_all" on public.children for delete to anon, authenticated using (true);

drop policy if exists "events_select_all" on public.schedule_events;
create policy "events_select_all" on public.schedule_events for select to anon, authenticated using (true);
drop policy if exists "events_insert_all" on public.schedule_events;
create policy "events_insert_all" on public.schedule_events for insert to anon, authenticated with check (true);
drop policy if exists "events_update_all" on public.schedule_events;
create policy "events_update_all" on public.schedule_events for update to anon, authenticated using (true) with check (true);
drop policy if exists "events_delete_all" on public.schedule_events;
create policy "events_delete_all" on public.schedule_events for delete to anon, authenticated using (true);

drop policy if exists "alerts_select_all" on public.alerts;
create policy "alerts_select_all" on public.alerts for select to anon, authenticated using (true);
drop policy if exists "alerts_insert_all" on public.alerts;
create policy "alerts_insert_all" on public.alerts for insert to anon, authenticated with check (true);
drop policy if exists "alerts_update_all" on public.alerts;
create policy "alerts_update_all" on public.alerts for update to anon, authenticated using (true) with check (true);
drop policy if exists "alerts_delete_all" on public.alerts;
create policy "alerts_delete_all" on public.alerts for delete to anon, authenticated using (true);

drop policy if exists "settings_select_all" on public.settings;
create policy "settings_select_all" on public.settings for select to anon, authenticated using (true);
drop policy if exists "settings_insert_all" on public.settings;
create policy "settings_insert_all" on public.settings for insert to anon, authenticated with check (true);
drop policy if exists "settings_update_all" on public.settings;
create policy "settings_update_all" on public.settings for update to anon, authenticated using (true) with check (true);
drop policy if exists "settings_delete_all" on public.settings;
create policy "settings_delete_all" on public.settings for delete to anon, authenticated using (true);

-- 7. Realtime (다기기 실시간 반영) --------------------------------
do $$
declare
  t text;
begin
  foreach t in array array['children', 'schedule_events', 'alerts', 'settings']
  loop
    if not exists (
      select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
    execute format('alter table public.%I replica identity full', t);
  end loop;
end $$;
