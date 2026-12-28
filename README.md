# 놀세이버 간편 일정관리 웹 — 세팅 메모

## 라이브 주소 (GitHub Pages, public 저장소 `syeoni2835/nolsaver`, main / root)
- 공유자 화면: https://syeoni2835.github.io/nolsaver/
- 관리자 화면: https://syeoni2835.github.io/nolsaver/admin.html

## Supabase (조직 `nolsaver`, Free 플랜, 리전 Northeast Asia (Seoul) ap-northeast-2)
- 프로젝트: `nolsaver-schedule` (ref `uawnmverfqqwbncuofta`)
- URL: https://uawnmverfqqwbncuofta.supabase.co
- 클라이언트 공개 키(publishable, anon 역할): `sb_publishable_DrPdFtGKJljLc8qphop5bA_FmK-ixDy` — 두 HTML에 포함됨
- DB 비밀번호: vault named secret `SUPABASE_DB_PASSWORD` (값은 저장만, 화면/기록에 노출 안 함)
- secret key / service_role 키는 HTML에 넣지 않음

## 권한 (공유자 / 관리자)
- 공유자 화면(`index.html`): **아동 정기 일정 새로 등록**(상단 '＋ 새 아동 정기 일정 등록' → `children` insert), **날짜별 변동·당일취소 새로 기록**(아직 기록 없는 날짜만 → `schedule_events` insert, `created_by_role='sharer'`). 이미 올라간 정기 일정의 수정·삭제 버튼은 없음. 이미 등록된 변동·취소 기록은 날짜를 누르면 읽기 전용으로만 보이고, 수정·삭제는 관리자 화면 안내.
- 관리자 화면(`admin.html`, PIN 잠금): 아동 정기 일정 등록·수정·삭제(정기일정 수정 시 '계약서 변경 필요' 알림), 공유자가 등록한 것을 포함한 날짜별 변동·취소 기록 수정·삭제, 보고누락 판정 수동 조정, 계약서 반영 완료 처리, 기준 설정.
- DB(RLS)는 기존 공개 4개 테이블 anon select/insert/update/delete 정책 그대로 — 권한 구분은 화면(PIN 잠금 + 공유자 화면의 수정·삭제 UI 제외)에서 함.

## 테이블 / 규칙 (supabase-setup.sql)
- `children`: id, name, teacher_name, weekday(int[], 0=일…6=토), start_time, end_time, note, start_date, end_date, contract_change_needed, prev_schedule_summary, created_at, updated_at
- `schedule_events`: id, child_id, event_date, status('rescheduled'|'same_day_cancel'), reason_owner('nolsaver'|'child'), reason_text, new_date, new_time, new_end_time, reported_at, is_late_report, late_override('ok'|'missed'|null), created_by_role('sharer'|'admin'), created_at, updated_at — (child_id, event_date) 유니크
  - BEFORE INSERT/UPDATE 트리거가 보고누락 자동 판정: 원래 일정·변경 일정 중 더 빠른 날짜의 수업 시작 시각(KST)을 지나 `reported_at`이 기록되면 `is_late_report = true`. `late_override='ok'/'missed'`가 있으면 그 값을 우선.
- `alerts`: id, child_id, message, resolved, created_at — 정기일정 수정 시 생성, '계약서 반영 완료'로 resolved
- `settings`: key/value — missed_limit=5, missed_warn=4, nolsaver_limit=null, child_limit=null, memo=''
- `admin_config`: 관리자 PIN SHA-256 해시 전용 비공개 테이블 (anon 접근 불가, RLS 정책 없음)
  - RPC: `admin_pin_is_set()`, `admin_check_pin(p_pin)`, `admin_set_pin(p_old, p_new)` (4자리 이상)
- RLS: 공개 4개 테이블에 anon select/insert/update/delete 정책. Realtime publication에 4개 테이블 등록 + replica identity full.
- 앱은 Realtime 구독 + 15초 폴링(화면이 보일 때만) + 저장 직후 재조회로 동기화.

## 남은 수동 단계 (수연님)
1. 관리자 화면(`admin.html`) 첫 접속 → "관리자 비밀번호 최초 설정"에서 PIN(4자리 이상) 직접 설정.
2. 관리자 화면 '아동 관리' 탭 또는 공유자 화면 '＋ 새 아동 정기 일정 등록'에서 아동·놀세이버 정기일정 등록 시작. (이미 올라간 정기 일정·변동 기록의 수정·삭제는 관리자 화면에서)
3. 기준 설정(보고누락 5/주의 4, 놀세이버·아동 사유 파기 기준)은 나중에 정해지면 '기준 설정' 탭에서 입력.
