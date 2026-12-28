# 놀세이버 간편 일정관리 웹 — 세팅 메모

## 라이브 주소 (GitHub Pages, public 저장소 `savewkddkwl/nolsaver`, main / root)
- 공유자 화면: https://savewkddkwl.github.io/nolsaver/
- 관리자 화면: https://savewkddkwl.github.io/nolsaver/admin.html
- (2026-12-28 GitHub 아이디 `syeoni2835` → `savewkddkwl` 변경. 예전 `syeoni2835.github.io/nolsaver/`는 GitHub Pages 리다이렉트가 없어 열리지 않으니 새 주소로 공유)

## Supabase (조직 `nolsaver`, Free 플랜, 리전 Northeast Asia (Seoul) ap-northeast-2)
- 프로젝트: `nolsaver-schedule` (ref `uawnmverfqqwbncuofta`)
- URL: https://uawnmverfqqwbncuofta.supabase.co
- 클라이언트 공개 키(publishable, anon 역할): `sb_publishable_DrPdFtGKJljLc8qphop5bA_FmK-ixDy` — 두 HTML에 포함됨
- DB 비밀번호: vault named secret `SUPABASE_DB_PASSWORD` (값은 저장만, 화면/기록에 노출 안 함)
- secret key / service_role 키는 HTML에 넣지 않음

## 권한 (공유자 / 관리자)
- 공유자 화면(`index.html`): **아동 정기 일정 새로 등록**(상단 '＋ 새 아동 정기 일정 등록' → `children` insert), **날짜별 변동·당일취소 새로 기록**(아직 기록 없는 날짜만 → `schedule_events` insert, `created_by_role='sharer'`). 일정변동·당일취소를 새로 기록하면 40회기 자동 종료일을 맞추기 위해 해당 아동의 `children.end_date`만 update한다. 이미 올라간 정기 일정의 수정·삭제 버튼은 없음. 이미 등록된 변동·취소 기록은 날짜를 누르면 읽기 전용으로만 보이고, 수정·삭제는 관리자 화면 안내.
- 관리자 화면(`admin.html`, PIN 잠금): 아동 정기 일정 등록·수정·삭제(정기일정 수정 시 '계약서 변경 필요' 알림), 공유자가 등록한 것을 포함한 날짜별 변동·취소 기록 수정·삭제, 보고누락 판정 수동 조정, 계약서 반영 완료 처리, 기준 설정.
- DB(RLS)는 기존 공개 4개 테이블 anon select/insert/update/delete 정책 그대로 — 권한 구분은 화면(PIN 잠금 + 공유자 화면의 수정·삭제 UI 제외)에서 함.

## 테이블 / 규칙 (supabase-setup.sql)
- `children`: id, name, teacher_name, weekday(int[], 0=일…6=토), start_time, end_time, note, start_date, end_date, contract_change_needed, prev_schedule_summary, created_at, updated_at
- `schedule_events`: id, child_id, event_date, status('rescheduled'=사전 일정 변동 및 취소 | 'same_day_cancel'=당일 일정 변동 및 취소), reason_owner('nolsaver'|'child'), reason_text, new_date, new_time, new_end_time, reported_at, is_late_report, late_override('ok'|'missed'|null), created_by_role('sharer'|'admin'), created_at, updated_at — (child_id, event_date) 유니크
  - 두 상태 모두 `new_date`(변경 날짜)를 가질 수 있다(보강이 있으면 입력, 그냥 취소면 비움).
  - BEFORE INSERT/UPDATE 트리거가 보고누락 자동 판정: 상태와 무관하게 `new_date`가 있으면 원래 일정·변경 일정 중 더 빠른 날짜의 수업 시작 시각(KST)을, 없으면 원래 일정 시작 시각을 기준으로 `reported_at`이 지나 기록되면 `is_late_report = true`. `late_override='ok'/'missed'`가 있으면 그 값을 우선.
- `alerts`: id, child_id, message, resolved, created_at — 정기일정 수정 시 생성, '계약서 반영 완료'로 resolved
- `settings`: key/value — missed_limit=5, missed_warn=4, nolsaver_limit=null, child_limit=null, memo=''
- `admin_config`: 관리자 PIN SHA-256 해시 전용 비공개 테이블 (anon 접근 불가, RLS 정책 없음)
  - RPC: `admin_pin_is_set()`, `admin_check_pin(p_pin)`, `admin_set_pin(p_old, p_new)` (4자리 이상)
- RLS: 공개 4개 테이블에 anon select/insert/update/delete 정책. Realtime publication에 4개 테이블 등록 + replica identity full.
- 앱은 Realtime 구독 + 15초 폴링(화면이 보일 때만) + 저장 직후 재조회로 동기화.

## 사전·당일 일정 변동 및 취소 (2026-12-28 수정)
- 날짜 모달의 구분 선택지 두 가지:
  1. `사전 일정 변동 및 취소` (DB `status = 'rescheduled'`)
  2. `당일 일정 변동 및 취소` (DB `status = 'same_day_cancel'`) — 달력에서 노란 점선 테두리·노란 배지(`당일 변동·취소`)로 구분한다. 당일 취소를 지양하라는 안내 문구·팁은 넣지 않는다(2026-12-28 수연님 요청으로 삭제).
- **두 선택지 모두** `변경할 날짜·시간`(`new_date`, `new_time`, `new_end_time`) 입력칸이 표시되고 입력할 수 있다("변경할 날짜·시간 (보강이 있으면 입력, 그냥 취소면 비워 두세요)"). 당일 선택지라도 보강 일정이 있으면 날짜·시간을 저장한다.
- 화면 표시 문구: 달력 배지 `[교사/아동] 사전 변동·취소` / `[교사/아동] 당일 변동·취소`, 변동 내역·읽기 전용 요약은 `사전 일정 변동 및 취소` / `당일 일정 변동 및 취소`.
- 보고누락 트리거(`schedule_events_before_write`): 상태와 무관하게 `new_date`가 있으면 원래 수업 시작 시각과 변경 수업 시작 시각 중 **더 빠른 쪽**이 보고 마감, `new_date`가 비어 있으면 원래 수업 시작 시각이 마감.

## 전체 현황 표 — 사전/당일 카운트 (2026-12-28 수정)
- **놀세이버별 일정 변동 현황** 열: `놀세이버 | 교사사유 | 사전 | 당일 | 보고누락 | 상태`
  - `교사사유` = `reason_owner='nolsaver'` 전체(`사전 + 당일`), 진한 주황 칩으로 강조
  - `사전` = `reason_owner='nolsaver'` & `status='rescheduled'`, `당일` = `reason_owner='nolsaver'` & `status='same_day_cancel'` (회색 보조 숫자)
  - `보고누락` = 해당 놀세이버 담당 아동에게 기록된 변동·취소 중 `is_late_report=true` 건수(사유 주체 무관, 기존 집계 유지)
- **아동별 일정 변동 현황** 열: `아동 (놀세이버) | 아동사유 | 사전 | 당일 | 상태` (보고누락 열 없음)
  - `아동사유` = `reason_owner='child'` 전체(`사전 + 당일`), 진한 장미색 칩으로 강조
  - `사전`/`당일` = `reason_owner='child'` & `status='rescheduled'/'same_day_cancel'`
  - 상태 배지 판정에는 기존처럼 내부적으로 `late` 값(보고누락 횟수)을 계속 사용하되 표에는 표시하지 않는다.

## 40회기 · 80시간 자동 계산 (2026-12-28 추가 · 사전·당일 규칙 통일)
- 기준: `TARGET_SESSIONS = 40`, `TARGET_HOURS = 80` — `index.html`·`admin.html`의 `nsCalcSchedule` 블록에 같은 로직·같은 상수로 들어 있음(두 파일의 계산 블록은 동일).
- 적용 시작일 + 정기 요일(`weekday[]`) + 시작·종료 시간으로 회기를 만들고 `schedule_events`를 반영한 뒤 날짜순 정렬해서 **40번째 회기의 날짜**를 적용 종료일(예상 종료일)로 계산한다.
  - `rescheduled`(사전) · `same_day_cancel`(당일) **두 상태 모두 같은 규칙**:
    - `new_date`가 있으면 원래 날짜 회기를 `new_date`·`new_time`~`new_end_time` 회기로 옮긴 **1회기**로 계산(시간 미입력 시 정기 시간/정기 시간 길이 유지). 정기 요일이 아닌 날에 기록했어도 `new_date`가 있으면 보강 회기 1회기로 반영.
    - `new_date`가 비어 있으면 그 날 회기를 **취소(0회기·0시간)**로 제외 → 뒤의 회기가 1회씩 밀려 40회기 종료일이 자동으로 뒤로 밀림.
  - 진행 현황 카드의 반영 건수 문구: `사전 변동·취소 N건 · 당일 변동·취소 M건 / 일정 변경 X건 · 취소 Y건` (`nsEventCountText`).
  - 시작일부터 최대 500일(약 2년)까지 탐색하고, 40회기를 다 못 채우면 `incomplete` 경고를 표시한다.
- 적용 시작일이 비어 있는 기존 레코드는 등록일(`created_at`의 KST 날짜) 기준으로 계산하고 화면에 안내한다. 등록·수정 폼은 시작일을 오늘(KST)로 미리 채운다.
- **적용 종료일 입력칸은 자동 계산 값 전용(`readonly`)** — 두 화면의 아동 등록/수정 폼에서 시작일·요일·시간을 바꾸면 바로 다시 계산되어 미리 채워지고, 저장 시 `children.end_date`에도 그 값이 저장된다. 수동 입력은 없다.
- **DB `end_date` 동기화**: 공유자/관리자 화면에서 일정변동·당일취소를 새로 등록·수정·삭제하면 `children.end_date`를 계산된 40회기 종료일로 자동 `update`한다(RLS `children_update_all` 사용, `end_date` 필드만 갱신). 화면 표시(진행·남은 회기/시간·예상 종료일)는 항상 `children`+`schedule_events`에서 실시간 재계산하므로 이 동기화가 실패하거나 늦어도 표시는 정확하다.
- **진행 회기·시간**: KST(UTC+9) 기준 수업 종료 시각이 현재 시각보다 지난 유효 회기(취소 제외, 변동은 변경된 일시 기준)만 카운트한다. `남은 회기 = max(0, 40 − 진행 회기)`, `남은 시간 = max(0, 80시간 − 진행 시간)`. 시간은 정수면 `80시간`, 소수면 `78.5시간` 형식으로 표시.
- **12월 31일 경고**: 계산된 40회기 종료일이 시작 연도의 12월 31일을 넘으면 진행 카드·폼 안내·전체 현황에 `※ 40회기 종료일이 {시작연도}년 12월 31일을 넘어가요` 경고를 표시한다(종료일을 임의로 자르지는 않음).
- **화면 반영**:
  - 달력 탭: 선택 아동의 `40회기 · 80시간 진행 현황` 카드(진행/남은 회기·시간, 진행률 막대, 예상 종료일, `40회기 자동` 배지, 일정변동·취소 반영 건수, 연도 초과 경고) + 달력 날짜 칸의 회차 배지(`12회`)와 이동 표시(`12회 → MM-DD HH:MM`)
  - 전체 현황 탭: `아동별 회기·시간 진행 현황` 표(진행 회기 / 남은 회기 / 진행 시간 / 남은 시간 / 예상 종료일)
  - 관리자 화면: 같은 진행 카드·회차 표시 + 아동 관리 목록의 진행 요약 + 등록/수정 폼의 자동 종료일 미리보기
- 계약 조건(회기·시간 기준)이 바뀌면 `index.html`과 `admin.html` 양쪽의 `TARGET_SESSIONS`·`TARGET_HOURS` 상수를 함께 고친다.

## 남은 수동 단계 (수연님)
1. 관리자 화면(`admin.html`) 첫 접속 → "관리자 비밀번호 최초 설정"에서 PIN(4자리 이상) 직접 설정.
2. 관리자 화면 '아동 관리' 탭 또는 공유자 화면 '＋ 새 아동 정기 일정 등록'에서 아동·놀세이버 정기일정 등록 시작. (이미 올라간 정기 일정·변동 기록의 수정·삭제는 관리자 화면에서)
3. 기준 설정(보고누락 5/주의 4, 놀세이버·아동 사유 파기 기준)은 나중에 정해지면 '기준 설정' 탭에서 입력.
