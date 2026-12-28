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

## 권한 (공유자 / 관리자 / 놀세이버 로그인)
- 공유자 화면(`index.html`): **아동 정기 일정 새로 등록**(상단 '＋ 새 아동 정기 일정 등록' → `children` insert), **날짜별 변동·당일취소·추가 일정 새로 기록**(어느 날짜든 `schedule_events` insert, `created_by_role='sharer'`; 같은 날짜에 기존 기록·정기 수업이 있어도 새 기록은 항상 새 행으로 추가). 새 기록을 넣으면 40회기 자동 종료일을 맞추기 위해 해당 아동의 `children.end_date`만 update한다.
  - **놀세이버 로그인 (2026-12-28 추가)**: 상단 안내 배너 아래 `👤 놀세이버 로그인 (본인 기록 수정)` 버튼 → 등록된 아동의 `teacher_name` 목록에서 고르거나 직접 입력 → `teacher_pin_is_set(name)`으로 확인해, 처음이면 "처음 로그인하시네요! 본인 확인용 4자리 이상 PIN을 설정해 주세요."와 함께 `teacher_set_pin`으로 최초 설정, 이미 있으면 "본인 PIN을 입력해 주세요." → `teacher_check_pin` 검증 후 로그인.
  - 로그인 상태는 `localStorage`의 `ns_teacher_name`(이름만 저장, **PIN 원문 미저장**)으로 유지되며, 새로고침해도 이어서 수정 가능(`로그아웃` 버튼으로 해제). 상단에 `👤 {이름}님 로그인됨 (본인 기록 수정 가능)` 표시.
  - **권한 규칙**: 로그인 안 한 상태에서는 기존처럼 새 등록만 가능하고 이미 등록된 기록은 읽기 전용(안내 문구 "본인 기록을 수정하려면 위에서 놀세이버 로그인을 해 주세요"). `{이름}`으로 로그인하면 `child.teacher_name === 로그인 이름`인 담당 아동의 기존 날짜별 기록(`extra`·`rescheduled`·`same_day_cancel`, 다른 날짜에서 옮겨 온 보강일 포함)을 열었을 때 **수정 폼 + `수정 저장` + `기록 삭제`**(두 번 누르면 삭제) 가능 — 이미 변경된 일정도 날짜·시간·구분·사유를 다시 변경할 수 있다. 다른 놀세이버 담당 아동의 기록은 읽기 전용("이 기록은 {담당선생님}님 본인 또는 관리자만 수정할 수 있어요"). 아동 정기 일정 수정·삭제는 계속 관리자 화면 전용.
- 관리자 화면(`admin.html`, PIN 잠금): 아동 정기 일정 등록·수정·삭제(정기일정 수정 시 '계약서 변경 필요' 알림), 공유자가 등록한 것을 포함한 날짜별 변동·취소·추가 일정 기록 수정·삭제, 보고누락 판정 수동 조정, 계약서 반영 완료 처리, 기준 설정. **기준 설정 탭 하단 `🔑 놀세이버 PIN 초기화`**(놀세이버 이름 + 관리자 비밀번호 → `admin_check_pin` 확인 후 `admin_reset_teacher_pin`으로 해당 PIN 삭제 → 선생님이 다음 로그인 때 새 PIN 재설정).
- DB(RLS)는 기존 공개 4개 테이블 anon select/insert/update/delete 정책 그대로 — 권한 구분은 화면(PIN 잠금 + 놀세이버 로그인 + 수정·삭제 UI 제한)에서 함. `teacher_pins`는 anon 직접 접근 불가(권한 회수 + RLS 정책 없음), RPC로만 확인·설정.

## 테이블 / 규칙 (supabase-setup.sql)
- `children`: id, name, teacher_name, weekday(int[], 0=일…6=토), start_time, end_time, note, start_date, end_date, contract_change_needed, prev_schedule_summary, created_at, updated_at
- `schedule_events`: id, child_id, event_date, status('rescheduled'=사전 일정 변동 및 취소 | 'same_day_cancel'=당일 일정 변동 및 취소 | 'extra'=추가 일정(새 회기)), reason_owner('nolsaver'|'child'), reason_text, new_date, new_time, new_end_time, reported_at, is_late_report, late_override('ok'|'missed'|null), created_by_role('sharer'|'admin'), created_at, updated_at — **같은 날짜에 여러 건 허용**((child_id, event_date) 유니크 제약 `schedule_events_child_date_key` 제거, 2026-12-28; 조회용 인덱스 `idx_schedule_events_child_date`)
  - 변동·취소 두 상태 모두 `new_date`(변경 날짜)를 가질 수 있다(보강이 있으면 입력, 그냥 취소면 비움).
  - `extra`(추가 일정, 2026-12-28 추가): `reason_owner='nolsaver'`, `new_date=null`, `new_time`=시작·`new_end_time`=종료(기본값은 아동 정기 시작·종료 시간), `reason_text`=메모. status CHECK 제약에 `'extra'` 포함.
  - BEFORE INSERT/UPDATE 트리거가 보고누락 자동 판정: 변동·취소(`rescheduled`·`same_day_cancel`)는 `new_date`가 있으면 원래 일정·변경 일정 중 더 빠른 날짜의 수업 시작 시각(KST)을, 없으면 원래 일정 시작 시각을 기준으로 `reported_at`이 지나 기록되면 `is_late_report = true`. **`extra`(추가 일정·새 회기)는 해당 날짜(`event_date`)의 추가 수업 시작 시각(`new_time`, 비어 있으면 정기 `start_time`)을 기준으로 `reported_at`이 지나 기록되면 `is_late_report = true`.** `late_override='ok'/'missed'`가 있으면 그 값을 우선한다.
- `alerts`: id, child_id, message, resolved, created_at — 정기일정 수정 시 생성, '계약서 반영 완료'로 resolved
- `settings`: key/value — missed_limit=5, missed_warn=4, nolsaver_limit=null, child_limit=null, memo=''
- `admin_config`: 관리자 PIN SHA-256 해시 전용 비공개 테이블 (anon 접근 불가, RLS 정책 없음)
  - RPC: `admin_pin_is_set()`, `admin_check_pin(p_pin)`, `admin_set_pin(p_old, p_new)` (4자리 이상)
- `teacher_pins`(2026-12-28 추가): 놀세이버 이름별 PIN SHA-256 해시 전용 비공개 테이블 `teacher_pins(teacher_name text primary key, pin_hash text not null, updated_at)` (anon 권한 회수 + RLS 정책 없음)
  - RPC(모두 security definer, `trim(p_name)` 기준, anon/authenticated execute): `teacher_pin_is_set(p_name)`, `teacher_check_pin(p_name, p_pin)`, `teacher_set_pin(p_name, p_old, p_new)` (p_new 4자리 이상; PIN이 없으면 p_old 무시하고 최초 설정, 있으면 p_old 일치 시에만 변경), `admin_reset_teacher_pin(p_admin_pin, p_name)` (관리자 PIN이 맞으면 해당 놀세이버 PIN 삭제).
- RLS: 공개 4개 테이블에 anon select/insert/update/delete 정책. Realtime publication에 4개 테이블 등록 + replica identity full.
- 앱은 Realtime 구독 + 15초 폴링(화면이 보일 때만) + 저장 직후 재조회로 동기화.

## 사전·당일 일정 변동 및 취소 (2026-12-28 수정)
- 날짜 모달의 구분 선택지 두 가지:
  1. `사전 일정 변동 및 취소` (DB `status = 'rescheduled'`)
  2. `당일 일정 변동 및 취소` (DB `status = 'same_day_cancel'`) — 달력에서 노란 점선 테두리·노란 배지(`당일 변동·취소`)로 구분한다. 당일 취소를 지양하라는 안내 문구·팁은 넣지 않는다(2026-12-28 수연님 요청으로 삭제).
- **두 선택지 모두** `변경할 날짜·시간`(`new_date`, `new_time`, `new_end_time`) 입력칸이 표시되고 입력할 수 있다("변경할 날짜·시간 (보강이 있으면 입력, 그냥 취소면 비워 두세요)"). 당일 선택지라도 보강 일정이 있으면 날짜·시간을 저장한다.
- 화면 표시 문구: 달력 배지 `[교사/아동] 사전 변동·취소` / `[교사/아동] 당일 변동·취소`, 변동 내역·읽기 전용 요약은 `사전 일정 변동 및 취소` / `당일 일정 변동 및 취소`.
- 보고누락 트리거(`schedule_events_before_write`): 상태와 무관하게 `new_date`가 있으면 원래 수업 시작 시각과 변경 수업 시작 시각 중 **더 빠른 쪽**이 보고 마감, `new_date`가 비어 있으면 원래 수업 시작 시각이 마감.

## 추가 일정(새 회기) — 2026-12-28 추가
- `1. 새 일정 추가하기`로 들어오면 구분은 `추가 일정 (새 회기)`로 고정된다(정기 요일이어도 동일).
- `추가 일정 (새 회기)` 선택 시 사유 주체·변경 날짜 입력칸은 숨기고 **시작 시간·종료 시간**(기본값: 아동 정기 `start_time`/`end_time`)과 **메모(선택)**만 표시. 저장 값: `status='extra'`, `reason_owner='nolsaver'`, `new_date=null`, `new_time`=시작, `new_end_time`=종료, `reason_text`=메모. 모달의 보고누락 예고 배너는 다른 구분과 동일하게 **추가 수업 시작 시각(기준 시간) 기준으로 `정상 보고`/`보고누락` 여부를 실시간 표시**한다(기준 시간이 지나 등록하면 보고누락). 힌트 문구: "추가 일정은 40회기 계산에 1회기로 포함되고, 변동(교사·아동 사유) 카운트에는 집계되지 않아요. 수업 시작 시각 이후 등록하면 보고누락으로 집계돼요."
- `nsCalcSchedule`(두 화면 동일 블록): 같은 날짜에 여러 기록이 있을 수 있어 `event_date`별로 **배열**로 모은다. `extra` 이벤트는 각각 `event_date`에 `new_time || child.start_time` ~ `new_end_time || child.end_time`으로 **유효 회기 1회**를 더한다(정기 요일 여부와 무관, 같은 날 정기 수업 2h + 추가 일정 2h = 2회기·4시간, 추가 일정 2건이면 2회기). 날짜순 정렬 후 40회기 계산에 포함되어 추가 일정을 넣으면 **예상 종료일이 1회기 앞당겨짐**. `extraCount`로 따로 세며 교사사유/아동사유/사전/당일/일정 변경/취소 카운트와 상단 통계 카드·전체 현황 표의 **변동 카운트에서는 제외**된다. 단, `extra` 중 `is_late_report=true`인 건은 **보고누락 카운트(상단 통계 카드 `보고누락` + 놀세이버 표 `보고누락` 열 + 상태 배지 판정)**에 포함된다.
- 달력 날짜 칸: 청록/에메랄드 계열 `+추가 HH:MM~HH:MM` 배지(+ 메모), 회차 배지(`N회`), 범례에 `추가 일정` 추가. **`extra` 중 `is_late_report=true`인 건은 다른 구분과 똑같이 빨간 `보고누락` 배지를 표시**한다. 변동 내역 탭: `[추가 일정] YYYY-MM-DD HH:MM~HH:MM (메모)` 형식으로 표시하고 보고누락이면 `보고누락` 칩을 붙인다. 진행 카드 문구에 `추가 일정 N건 포함` 표시.
- 저장·수정·삭제 후 `children.end_date`도 자동 동기화.

## 날짜 클릭 메뉴 — 1. 새 일정 추가하기 / 2. 기존 일정 변경하기 (2026-12-28 추가)
- 달력에서 어떤 날짜를 눌러도(기존 일정·기록 유무와 무관) 모달 맨 위에 두 선택 버튼이 먼저 뜬다:
  1. `1. 새 일정 추가하기` — 항상 `status='extra'` **새 행 INSERT 폼**(시작 시간·종료 시간 기본값=아동 정기 시간, 메모, 실시간 보고누락 예고 배너). 같은 날 정기 수업·다른 기록이 있어도 덮어쓰지 않고 추가된다. 그 날 기존 일정이 있으면 `이 날짜의 기존 일정: HH:MM~HH:MM (N회기)` 안내와 시간 겹침 경고(`evAddNote`)를 표시한다(안내만, 저장은 그대로 가능).
  2. `2. 기존 일정 변경하기` — 그 날짜의 항목 목록(`evPickList`):
     - ① 그 날짜의 **정기 수업**(정기 요일이고 아직 그 `event_date`에 변동·취소 기록이 없는 경우) → 누르면 `사전 일정 변동 및 취소`/`당일 일정 변동 및 취소` **새 등록 폼**(insert)
     - ② 그 날짜의 기존 등록 기록(`event_date === 날짜`인 `rescheduled`·`same_day_cancel`·`extra`)
     - ③ 다른 날짜에서 옮겨 온 보강일(`new_date === 날짜`, `event_date !== 날짜`) → `MM/DD에서 옮겨 온 보강 일정 · HH:MM~HH:MM`로 표시, 눌러서 **다시 변경** 가능
     - 항목이 없으면 `이 날짜에는 변경할 기존 일정이 없어요. 위에서 1. 새 일정 추가하기를 눌러 주세요.` 안내
  - 기존 기록을 누르면: 관리자 화면은 바로 수정 폼 + `수정 저장` + `기록 삭제`. 공유자 화면은 본인 놀세이버 로그인 상태면 수정 폼 + `수정 저장` + `기록 삭제`, 아니면 읽기 전용 요약 + 안내문.
- 수정·삭제는 항상 `schedule_events.id` 기준(`update(...).eq("id", ...)`, `delete().eq("id", ...)`). `child_id + event_date`로 덮어쓰던 `23505` 폴백/안내는 제거했다.
- 달력 칸은 같은 날짜의 여러 기록·회기를 모두 배지로 표시한다(예: `1회 2회` + `17:30~19:30` + `+추가 19:30~21:30`).

## 전체 현황 표 — 사전/당일 카운트 (2026-12-28 수정)
- **놀세이버별 일정 변동 현황** 열: `놀세이버 | 교사사유 | 사전 | 당일 | 보고누락 | 상태`
  - `교사사유` = `reason_owner='nolsaver'` 전체(`사전 + 당일`), 진한 주황 칩으로 강조
  - `사전` = `reason_owner='nolsaver'` & `status='rescheduled'`, `당일` = `reason_owner='nolsaver'` & `status='same_day_cancel'` (회색 보조 숫자)
  - `보고누락` = 해당 놀세이버 담당 아동에게 기록된 변동·취소 + 추가 일정(`extra`) 중 `is_late_report=true` 건수(사유 주체 무관, 2026-12-28 추가 일정 보고누락 포함으로 확장)
- **아동별 일정 변동 현황** 열: `아동 (놀세이버) | 아동사유 | 사전 | 당일 | 상태` (보고누락 열 없음)
  - `아동사유` = `reason_owner='child'` 전체(`사전 + 당일`), 진한 장미색 칩으로 강조
  - `사전`/`당일` = `reason_owner='child'` & `status='rescheduled'/'same_day_cancel'`
  - 상태 배지 판정에는 기존처럼 내부적으로 `late` 값(보고누락 횟수, 추가 일정 포함)을 계속 사용하되 표에는 표시하지 않는다.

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
- **12월 31일 경고 (2026-12-28 수정)**: 기준은 시작 연도가 아니라 **고정 `2027-12-31`** — `nsCalcSchedule` 블록 상단의 `LIMIT_YEAR = 2027`, `YEAR_END_LIMIT = "2027-12-31"` 상수로 정한다. 계산된 40회기 종료일이 `2027-12-31`을 넘을 때만(`endDate > YEAR_END_LIMIT`) 진행 카드·폼 안내에 `※ 40회기 종료일이 2027년 12월 31일을 넘어가요`, 전체 현황 표에 `⚠ 2027년 12/31 초과` 경고를 표시한다(종료일을 임의로 자르지는 않음). `2027-12-31`과 같으면 경고 없음.
- **화면 반영**:
  - 달력 탭: 선택 아동의 `40회기 · 80시간 진행 현황` 카드(진행/남은 회기·시간, 진행률 막대, 예상 종료일, `40회기 자동` 배지, 일정변동·취소 반영 건수, 연도 초과 경고) + 달력 날짜 칸의 회차 배지(`12회`)와 이동 표시(`12회 → MM-DD HH:MM`)
  - 전체 현황 탭: `아동별 회기·시간 진행 현황` 표(진행 회기 / 남은 회기 / 진행 시간 / 남은 시간 / 예상 종료일)
  - 관리자 화면: 같은 진행 카드·회차 표시 + 아동 관리 목록의 진행 요약 + 등록/수정 폼의 자동 종료일 미리보기
- 계약 조건(회기·시간 기준)이 바뀌면 `index.html`과 `admin.html` 양쪽의 `TARGET_SESSIONS`·`TARGET_HOURS` 상수를, 종료일 상한이 바뀌면 같은 블록의 `LIMIT_YEAR`·`YEAR_END_LIMIT` 상수를 함께 고친다.

## 남은 수동 단계 (수연님)
1. 관리자 화면(`admin.html`) 첫 접속 → "관리자 비밀번호 최초 설정"에서 PIN(4자리 이상) 직접 설정. (이미 PIN이 설정되어 있으면 입력만)
2. 관리자 화면 '아동 관리' 탭 또는 공유자 화면 '＋ 새 아동 정기 일정 등록'에서 아동·놀세이버 정기일정 등록 시작.
3. 놀세이버들은 공유자 화면 상단 `👤 놀세이버 로그인 (본인 기록 수정)`에서 이름 + 본인 4자리 이상 PIN을 처음 한 번 설정하면, 이후 본인 담당 아동의 기록을 직접 수정·삭제할 수 있다. PIN을 잊으면 관리자 화면 '기준 설정' 탭의 `놀세이버 PIN 초기화`로 풀어 준다.
4. 기준 설정(보고누락 5/주의 4, 놀세이버·아동 사유 파기 기준)은 나중에 정해지면 '기준 설정' 탭에서 입력.
