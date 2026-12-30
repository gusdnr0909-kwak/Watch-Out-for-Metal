class_name DB
extends RefCounted
## 게임 데이터. 아이템, 이식물, 과거력, 브리핑, 매뉴얼, 엔딩 문구.
## (확정)/(제안) 구분은 최종 기획서를 따릅니다. 의료 정보는 교육용 단순화입니다.

# ------------------------------------------------------------------ 근무표

## 달력 (2026-12-20 사용자 확정 "주5일 근무 4주 근무로 만들자. 날짜를 그럼 2월로… 28일에 끝내려면").
## 2027년 2월: 1일이 월요일이고 28일까지라 딱 4주. N일차 = 2월 N일. 토·일(6·7, 13·14, 20·21, 27·28일)은 쉬고 근무는 20일.
## 26일차(금)가 마지막 근무이자 엔딩.
## (그 전: 2026-12-14 주 6일·근무 18일·20일차 엔딩, 2026-12-11 주말 이틀 휴무·근무 23일·31일차 엔딩)
const WEEKDAYS := ["월", "화", "수", "목", "금", "토", "일"]
const LAST_DAY := 26
const WORKDAYS := 20
## 근무표 판 번호: 저장 파일의 판 번호가 이보다 낮으면 옛 일정(31일·18일)의 저장이라 1일차부터 다시 시작
const SCHEDULE_VER := 3

static func weekday(day: int) -> String:
	return WEEKDAYS[posmod(day - 1, 7)]

## 쉬는 날인지 (토·일)
static func is_weekend(day: int) -> bool:
	return posmod(day - 1, 7) >= 5

## 그날이 쉬는 날이면 다음 근무일 (근무일이면 그대로)
static func workday_on_or_after(day: int) -> int:
	while is_weekend(day):
		day += 1
	return day

static func workdays_until(day: int) -> int:
	var n := 0
	for d in range(1, day + 1):
		if not is_weekend(d):
			n += 1
	return n

## 근무일 순번(D1, D2 …) → 달력 일차
static func day_of_workday(wd: int) -> int:
	var day := 0
	var n := 0
	while n < wd:
		day += 1
		if not is_weekend(day):
			n += 1
	return day

## 게임 속 오늘 날짜 (시술 후 대기 기간 계산용). 1일차 = 2027-02-01 (월)
const START_DATE := "2027-02-01"
static func date_of(day: int, back_days := 0) -> String:
	var t := Time.get_unix_time_from_datetime_string(START_DATE + "T12:00:00") + (maxi(day, 1) - 1 - back_days) * 86400
	return Time.get_date_string_from_unix_time(t)

## 화면에 같이 보여 주는 달력 날짜 "2027.02.17" (숫자뿐이라 번역이 필요 없음)
static func date_dots(day: int) -> String:
	return date_of(day).replace("-", ".")


## 강화일 (2026-12-20 주 5일·근무 20일 배치안, D = 근무일 순번): D1·2·3·4·5·7·9·11·15·18·19 → 2월 1·2·3·4·5·9·11·15·19·24·25일.
## 순서는 18일 때 그대로이고 D6(8일)·D14(18일)는 새 기믹 없는 복습 날. 그 사이 날짜 이벤트:
## 17일(D13) 딸려 오는 장비(EQUIP_DAY) · 22일(D16) 장비 점검 날(MAINT_DAY) · 23일(D17)부터 30초 퇴장(IMPATIENT_FROM_DAY)
## (그 전 2026-12-14 근무 18일: D1·2·3·4·5·7·9·11·13·16·17 → 달력 1·2·3·4·5·8·10·12·15·18·19일)
## 단계: 0 보이는 금속·환복·돋보기 / 1 숨은 금속·틀니 / 2 문진표·패치·문신 / 3 이식물 카드+이관 / 4 전기 이식기기+장비회사 콜
##      5 파편·금속 직업+엑스레이 / 6 조영제·eGFR·임신·폐소공포 / 7 위조·불일치 카드 / 8 장비 세기(1.5T/3T)·시술 후 대기 기간·과잉 거절 함정
##      9 종합 시험 / 10 원장 등장(VIP 함정·갑질 쪽지). D20(26일차)이 마지막 근무.
## (그 전: 2026-12-11 근무일 D1·3·5·7·9·11·13·16·19, 처음 3,5,7,11,15,19,23,27일차)
const STAGE_WORKDAYS := [1, 2, 3, 4, 5, 7, 9, 11, 15, 18, 19]
const STAGE_DAYS := [1, 2, 3, 4, 5, 9, 11, 15, 19, 24, 25]
const FAKE_STAGE := 7       # 위조·불일치 이식물 카드
const TESLA_STAGE := 8      # 오늘 장비 세기(1.5T/3T)와 카드 조건, 시술 후 대기 기간, 과잉 거절 함정
const EXAM_STAGE := 9       # 종합 시험: 여러 판단이 한 환자에 겹침
const BOSS_STAGE := 10      # 원장 등장
const MAX_STAGE := 10       # 방사선사 모드는 처음부터 이 단계


## 등장 캐릭터 (2026-12-10 사용자): 출근 모드는 날이 갈수록 얼굴이 늘어남. 방사선사 모드는 전부(일반 100명 + 특수 101번~).
## 특수 캐릭터는 덱 한 바퀴마다 SPECIAL_RATE 확률로만 섞임 (아래 SPECIAL_CAST).
## 순서는 CAST_ORDER 앞에서부터 (성별·나이대가 고르게 섞이도록 Claude 가 정한 순서, 사용자 확인 전).
## 2026-12-14 사용자 확정(근무 18일): 근무일(D) 기준으로 매일 늘어남. D1 15명 → D17 85명 전원, D18 은 85명.
## (그 전: 2026-12-11 근무 23일, D19 에 85명)
## 2026-12-15: 100번 곽영욱(일반 캐릭터, 두 모드 다)을 19번째에 넣어 D2 부터 나오게 하고, 그 뒤 인원은 1명씩 늘려
## 원래 캐릭터들이 나오는 날은 그대로 둠 (끝 85 → 86명, Claude 판단)
## 2026-12-20 사용자 "100번까지 그냥 등장하게 하자. 방사선사모드에서 그 특수캐릭터(101~115)만": 방사선사 전용 14명 구분을 없앰.
## 1~100번은 출근 모드에도 전부 나오고(D1 15명 → D19 100명, D20 은 100명), 방사선사 모드 전용은 특수 캐릭터(101번~)뿐. 날마다 느는 수는 Claude 판단.
const CAST_BY_WORKDAY := [15, 19, 24, 29, 34, 38, 43, 48, 53, 57, 62, 67, 72, 76, 81, 86, 91, 95, 100, 100]
## 캐릭터 번호 순서. 앞 100명이 일반 캐릭터(출근 모드는 날마다 앞에서부터 CAST_BY_WORKDAY 명), 그 뒤 19명이 특수 캐릭터(방사선사 모드에서만).
## 87~100번째 14명은 2026-12-10 사용자가 방사선사 전용으로 지정했다가 2026-12-20 에 풀림: 출근 모드에서는 마지막 주(D17~)에 합류.
## 앞 85명 순서는 Claude 가 성별·나이대를 고르게 섞은 것. 이상한 캐릭터(예외 4번)는 따로.
const CAST_ORDER := ["01", "02", "05", "14", "32", "80", "85", "88", "78", "47", "20", "53", "34", "48", "27", "57", "58", "68", "100", "87", "73", "25", "77", "91", "26", "99", "30", "31", "74", "06", "95", "33", "41", "69", "22", "44", "72", "19", "98", "51", "04", "13", "15", "16", "50", "56", "89", "96", "70", "08", "39", "52", "71", "83", "18", "21", "43", "10", "36", "12", "59", "67", "76", "40", "75", "23", "03", "54", "11", "38", "07", "09", "45", "46", "35", "65", "29", "79", "42", "84", "17", "24", "55", "93", "60", "28", "61", "62", "63", "64", "37", "49", "66", "81", "82", "86", "90", "92", "94", "97", "101", "102", "103", "104", "105", "106", "107", "108", "109", "110", "111", "112", "113", "114", "115", "116", "117", "118", "119"]


## 잠깐 등장을 막아 둔 캐릭터 번호 (2026-12-13 사용자: "95번 잠깐 등장 막아줘").
## 여기 있는 번호는 두 모드 어디에도 안 나오고 도감 칸·칭호 조건에서도 빠짐. 그림·대사는 그대로 있으니 목록에서 지우면 바로 다시 나옴.
const BLOCKED_CAST := ["95"]

static func is_blocked(char_tag: String) -> bool:
	return char_tag.get_slice("_", 0) in BLOCKED_CAST


## ---------------------------------------------------------------- 특수 캐릭터 (2026-12-12 사용자)
## "101번부터 생산되는 캐릭터들은 방사선사 모드에서만 나오되, 확률을 다른 캐릭터들보다 더 적게" → 사용자 선택 "3분의 1".
## 일반 캐릭터는 덱 한 바퀴(약 100명)에 꼭 1번, 특수 캐릭터는 한 바퀴마다 3분의 1 확률로 1번 (각자 환자 약 300명에 1번).
const SPECIAL_CAST := ["101", "102", "103", "104", "105", "106", "107", "108", "109", "110", "111", "112", "113", "114", "115", "116", "117", "118", "119"]
const SPECIAL_RATE := 1.0 / 3.0
## ---------------------------------------------------------------- 120번 업보 (2026-12-21 사용자)
## "이 캐릭터는... 일반적으로는 등장하지 않고, 사람을 죽인 징계가 9번일 때만 등장할 수 있도록 조치해줘. 얘는 붉은색 말풍선으로 무서운 말을 하고,
##  촬영을 눌러서 죽여야 해. 당연히 패널티 징계 없고, 이 녀석이 등장하면 음악만 없어져."
## "징계 9번 쌓였을 때, 다른 캐릭터들보다 확률이 많이 높아지는 거야. 무조건 나오는 게 아니라." / "얘는 방사선사가 아니라 출근 모드에서 나오게 해야할 듯?"
## → CAST_ORDER·SPECIAL_CAST 어디에도 없음(평소 뽑기·방사선사 모드 덱에 안 섞임). 출근 모드에서 징계가 KARMA_AT 번 쌓여 있는 동안만(2026-12-30 부터는 그중 마지막 주에만)
##   환자마다 KARMA_CHANCE 확률로 덱을 건너뛰고 들어옴 (Game._draw_karma).
## "환자마다 30%로 나오고, 다시는 그 출근 모드에서는 나오지 말아야 해." (같은 날 사용자) → 한 번 나오면 그 판에서는 다시 안 나옴 (Game.s.karma_seen).
##   도감에는 특수 캐릭터와 같은 줄(is_special)로 오름. 근무표·매뉴얼에는 쓰지 않음(이스터에그).
## Claude 가 정한 것(사용자 확인 전): 이름 업보·직업 "수금원", 징계는 화면에 보이는 징계 수(퇴장 징계 포함) 기준,
##   처치하면 수당은 평소 한 명분(콤보도 이어짐), 몸을 눌러도 패널티 없이 무서운 말만, 오래 붙잡아도 안 나감, 이관하면 평소처럼 불필요 이관.
## "그 괴물 있잖아? 걔는 출근 모드 기준 마지막 주 동안만 등장할 수 있음." (2026-12-30 사용자) → 근무 4주차(D16~D20 = 22~26일차)에만 나옴 (KARMA_FROM_WORKDAY).
##   그 전에 징계가 9번이 되어도 안 나오고, 4주차가 시작될 때 아직 9번이면 그때부터 나올 수 있음.
##   징계 9번 조건을 같이 두는 것은 Claude 해석(사용자 확인 전): "등장할 수 있음"을 기존 조건 위에 기간 제한을 더하는 말로 읽음.
const KARMA_CAST := ["120"]
const KARMA_AT := 9
const KARMA_CHANCE := 0.3
const KARMA_FROM_WORKDAY := 16

## 120번 업보가 나올 수 있는 날인지 (출근 모드의 마지막 주)
static func karma_week(day: int) -> bool:
	return workdays_until(maxi(day, 1)) >= KARMA_FROM_WORKDAY
const KARMA_WHY := "업보 처치"
const KARMA_BUBBLE := "#8f1414"          # 붉은 말풍선 바탕
const KARMA_BUBBLE_EDGE := "#2b0505"
const KARMA_BUBBLE_INK := "#fff1ec"
const KARMA_VOICE := [0.42, 0.5]         # 아주 낮은 목소리
## "120번은 피 사방으로 터지게끔" (2026-12-21 사용자): 처치하면 검사실에 피가 사방으로 뿜어지고 화면에도 튐 (scan_sequence._blood_burst). 색·양은 Claude 판단
const KARMA_BLOOD := ["#b3121a", "#d42a2a", "#ef6b5f", "#5e060b"]      # 몸 · 밝은 곳 · 반짝임 · 테두리(검붉은색)
const KARMA_SPLAT_N := [9, 13]           # 화면에 튀는 덩이 수 (첫 폭발. 잇따르는 폭발은 그 절반)
const KARMA_HISTORY := ["접수 기록 없음 (대기 번호표도 없음)", "본원 MRI실 방문 이력 9회 (매번 다른 이름으로 접수됨)", "보호자 연락처 칸: 담당 방사선사의 사번이 적혀 있음",
	"동의서 서명 칸: 손톱자국", "문진표 답변: 전부 '너'", "의뢰과: 적혀 있지 않음", "주소 칸: '여기'"]


static func is_karma(char_tag: String) -> bool:
	return char_tag.get_slice("_", 0) in KARMA_CAST

## 예외 캐릭터: 일반·특수 번호와 따로 세는 번호 (2026-12-15 사용자 "기존 100번(이상한캐릭터)은 예외캐릭터 4번으로").
## 이상한 캐릭터의 그림은 assets/characters_special/예외04_이상한캐릭터_33. 100번은 이제 일반 캐릭터 곽영욱.
## 2026-12-15 사용자 "곽예진 원장 곽소년 순서" → 1 곽키키(크레딧 이름, 곽예진) · 2 원장 · 3 곽소년 · 4 이상한 캐릭터.
## 1~3번은 환자가 아니라 도감 칸만 있음. 그림은 크레딧·원장 그림(assets/credits), face = 도감 얼굴 칸으로 자를 자리.
## 도감에 오르는 때(Claude 판단): 1·3 크레딧 화면을 처음 볼 때, 2 원장이 처음 말 걸 때(출근 모드 마지막 주), 3 은 애인 전화를 끊을 때도.
const EXCEPTION_NO := {"ex_kiki": 1, "ex_director": 2, "ex_sonyeon": 3, "weird": 4}
## 도감에서 이상한 캐릭터의 번호 자리에 쓰는 글 (2026-12-18 사용자: "no.???로 항상 맨 끝에")
const WEIRD_DEX_NO := "No.???"
const EXCEPTION_PEOPLE := {
	"ex_kiki": {"name": "곽키키", "front": "res://assets/credits/yejin_front.png", "face": Rect2(28, 32, 180, 180)},
	"ex_director": {"name": "원장", "front": "res://assets/credits/director_front.png", "face": Rect2(46, 0, 150, 150)},
	"ex_sonyeon": {"name": "곽소년", "front": "res://assets/credits/hyunwook_front.png", "face": Rect2(38, 4, 160, 160)},
}
## 기믹 표. sex_label = 차트 성별 칸 글자 ("101번 수인은 남성이 아니라 수컷이야")
##  fairy = 아주 작고(차트 키 30cm 안팎) 날개로 떠 있음 / robot = 치울 물건 없음·촬영 불가·누르면 나사가 튀어나옴
##  twin = 샴쌍둥이(둘째 몸의 자리는 이름 뒤에 _b): 발찌·목걸이가 여러 개 / hair = 긴 수염·머리카락에 금속 링이 숨어 있음
##  bone = 해골(106번): 갈비뼈 안에 물건을 넣고 다님, 나이 불명 / redeye = 감은 눈 속 빨간 컬러 렌즈(107번) / bighead = 머리가 머리 코일에 안 들어감(108번)
##  (106~108번 기믹은 2026-12-12 사용자 "각각 어울리는 기믹 추가해서 넣어줘" → 내용은 Claude 가 정함)
##  fur = 목 아래가 온통 털(109번): 패치를 털 위에 붙이고 와서 떼면 왁싱이 됨 / fussy = 공들인 치장을 한 번은 못 뗀다고 버팀(110번)
##  (109·110번 기믹은 2026-12-13 사용자 "이 녀석들도 반영해줘~" → 내용은 Claude 가 정함)
##  invisible = 투명인간(111번): 몸이 안 보이고 옷과 물건만 떠 있음 / zipper = 사람 거죽을 쓴 외계인(112번): 등에 지퍼
##  (111·112번은 2026-12-13 사용자가 기믹을 직접 정함. 아래 ALIEN_* 설명 참고)
##  piggyback = 형이 동생을 업고 옷 한 벌을 입어 키 2m 남자 한 명인 척하는 형제(113번, 2026-12-14). 신체 그림(돋보기 속)에서만 형제가 드러남.
##  따로 움직이는 장치는 없고 차트 키(약 2m)·전용 대사로만 드러냄. 자리 보정은 assets/characters/113_*/landmarks_override.json
##  shift = 다른 환자로 변신해서 오는 여우 수인(114번, 2026-12-14 사용자). 아래 FOX_* 설명 참고
##  poly = 다른 게임 세계에서 잘못 넘어온 로우 폴리곤 주민(115번 집주인, 2026-12-14 사용자 "이녀석만 3d로 처리해줘").
##  혼자만 진짜 3D 모델이라 돌릴 때 옆모습을 거쳐 부드럽게 돎 (scripts/work/poly_figure.gd, tools/make_landlord.py). 옆모습에 세워 둘 수는 없음.
##  ninja = 환복시키면 연기와 함께 통나무와 바꿔치기하는 닌자(116번) / snake = 허리 아래가 뱀 꼬리(117번): 꼬리에 금 띠
##  slime = 온몸이 점액(118번): 몸속에 물건이 떠 있고, 누를 때마다 화면에 점액이 튐 (2026-12-21 사용자). 아래 NINJA_* · SNAKE_* · SLIME_* 설명 참고
##  deaf = 못 알아듣는 할아버지(119번): 환복이 3~7번째 시도에야 되고, 돌리기는 절반은 못 알아들음 (2026-12-21 사용자). 아래 DEAF_* 설명 참고
##  karma = 출근 모드에서 징계가 9번 쌓였을 때만 찾아오는 괴물(120번 업보): 촬영으로 처치, 패널티·징계 없음 (2026-12-21 사용자). 위 KARMA_* 설명 참고
const SPECIAL := {
	"101": {"sex_label": "수컷"},
	"102": {"fairy": true},
	"103": {"robot": true, "sex_label": "로봇"},
	"104": {"twin": true},
	"105": {"hair": true},
	"106": {"bone": true, "age_label": "불명"},
	"107": {"redeye": true},
	"108": {"bighead": true},
	"109": {"fur": true},
	"110": {"fussy": true},
	"111": {"invisible": true},
	"112": {"zipper": true},
	"113": {"piggyback": true},
	"114": {"shift": true, "sex_label": "암컷"},
	"115": {"poly": true},
	"116": {"ninja": true},
	"117": {"snake": true, "sex_label": "암컷"},
	"118": {"slime": true},
	"119": {"deaf": true},
	"120": {"karma": true, "sex_label": "괴물", "age_label": "불명"},
}


static func special(char_tag: String) -> Dictionary:
	return SPECIAL.get(char_tag.get_slice("_", 0), {})


static func is_special(char_tag: String) -> bool:
	var no := char_tag.get_slice("_", 0)
	return no in SPECIAL_CAST or no in KARMA_CAST


## 114번: 아직 다른 환자로 변신해 있는 중인지
static func disguised(p: Dictionary) -> bool:
	return str(p.get("disguise", "")) != "" and not p.get("revealed", false)


## 지금 겉으로 보이는 캐릭터의 태그 (114번이 변신해 있는 동안은 흉내 낸 환자, 그 밖에는 본인)
static func look_tag(p: Dictionary) -> String:
	return str(p["disguise"]) if disguised(p) else str(p.get("char", ""))


## 차트 성별 칸
static func sex_label(p: Dictionary) -> String:
	var sp := special(look_tag(p))
	if sp.has("sex_label"):
		return str(sp["sex_label"])
	return "여" if p.get("sex", "F") == "F" else "남"


## 차트 나이 칸 (106번 해골은 "불명")
static func age_label(p: Dictionary) -> String:
	var sp := special(look_tag(p))
	if sp.has("age_label"):
		return str(sp["age_label"])
	return str(p["age"]) if p.get("age", 0) else "??"


## 103번 로봇 (2026-12-12 사용자): 환복해도 촬영 불가(온몸이 금속) → 진료과로 이관이 정답. 촬영하면 폭발하지만 패널티·징계 없음, 게임도 안 멈춤.
## 환복한 뒤에는 어디를 눌러도 나사 같은 조각만 끝없이 튀어나옴 (잘못된 터치로 안 침). 문장·조각 종류는 Claude.
const ROBOT_WHY := "온몸이 금속 (로봇)"
const ROBOT_HISTORY := ["%d년 출고 (제조번호 GC-%04d)", "전신 강철 합금 외장", "양팔 스프링 관절 교체 이력", "가슴 냉각 팬 정기 점검",
	"펌웨어 최신판 설치 완료", "출고 검사서: 자석에 붙는 재질", "리튬 이온 배터리 팩 내장", "머리 안테나 2개 (탈착 불가)"]
const ROBOT_TOUCH_LINES := ["삐빅. 나사 풀림.", "부품 이탈 감지.", "조립은 다시 해 주세요.", "그건 중요한 나사입니다.", "나사 재고: 충분.",
	"간지럽습니다. 삐빅.", "분해는 정비소에서.", "보증 기간이 끝나 갑니다.", "나사가 또. 삐빅."]
const ROBOT_BITS := 6                   # assets/items/robot/bit_0..5.png (tools/make_robot_bits.py)

## 104번 샴쌍둥이: 두 사람 몫이라 물건이 많고, 발찌는 네 발목 어디든·같은 종류도 여러 개, 목걸이는 목마다 (개수는 Claude)
const TWIN_ITEMS := [4, 8]
const TWIN_BOOST := ["anklet", "anklet_charm", "anklet_double", "necklace", "cross", "choker"]
const TWIN_BOOST_N := 4

## 105번: 바닥까지 닿는 수염·머리카락 속 금속 장식 (Claude 가 정한 기믹, 사용자 "알아서 센스있게").
## 수염 링은 앞에서만, 헤어 커프는 앞·뒤 머리카락 곳곳(뒤쪽 것은 돌려 봐야 보임). 올 때마다 HAIR_ITEMS_N 개.
const HAIR_ITEMS := {
	"beard_": {"id": "beardring", "name": "금속 수염 링", "layer": "outer", "destroy": "projectile", "action": "remove"},
	"lock_": {"id": "haircuff", "name": "금속 헤어 커프", "layer": "outer", "destroy": "projectile", "action": "remove"},
}
const HAIR_ITEMS_N := [2, 4]

## 106번 해골 (2026-12-12, 기믹은 Claude): 주머니가 없어서 소지품을 갈비뼈 안에 넣고 다님. 검사복을 입히면 가려져 돋보기로만 보임.
## 자리 이름 ribcoin_N / ribkey_N / ribphone_N (landmarks_override.json 에 손으로 찍음). 올 때마다 BONE_ITEMS_N 개.
## 살이 없어 피어싱·패치·문신은 안 붙고, 이식물·질환 이력도 없음. 뇌·심장·복부 같은 검사 대신 뼈·관절 검사만 받음.
const BONE_ITEMS := {
	"ribcoin_": {"id": "ribcoin", "name": "갈비뼈 사이 동전", "layer": "under", "destroy": "projectile", "action": "remove"},
	"ribkey_": {"id": "ribkey", "name": "갈비뼈에 건 열쇠", "layer": "under", "destroy": "projectile", "action": "remove"},
	"ribphone_": {"id": "ribphone", "name": "갈비뼈 안 휴대폰", "layer": "under", "destroy": "explode", "action": "remove"},
}
const BONE_ITEMS_N := [1, 3]
const BONE_EXAMS := ["neck", "spine", "knee", "arm", "thigh", "hand", "foot"]
const BONE_HISTORY := ["전신 X선: 금속 이식물 없음", "골밀도 검사: 매우 양호", "체지방률 0%", "칼슘 보충제 매일 복용", "혈압·맥박: 측정 불가",
	"채혈 실패 (혈관을 찾지 못함)", "식사 기록 없음 (본인 진술: 입맛이 없음)", "피부 질환 없음", "수술 이력 조회 불가 (생년월일 불명)", "주의: 개를 무서워함"]

## 107번 (2026-12-12, 기믹은 Claude): 일상복·검사복에서는 눈을 감고 있고, 돋보기로 얼굴을 비추면 빨간 눈과 눈이 마주침.
## 빨간 컬러 렌즈를 끼고 옴 → 돋보기 속에서 눈을 눌러 뺌. 색소에 산화철을 쓰는 미용 렌즈는 MRI 전에 빼도록 안내함
## (근거: 서클렌즈 증례 보고, BMC Med Imaging 2013;13:11). 빼도 눈은 여전히 빨강.
const COLORLENS := {"id": "colorlens", "name": "빨간 컬러 렌즈", "stage": 0, "layer": "under", "anchors": ["clens"],
	"destroy": "burn", "action": "remove"}
const REDEYE_SEEN_LINES := ["…보셨어요?", "눈, 마주쳤네요.", "…못 본 걸로 해 주세요.", "그래서 감고 있던 건데요."]
const REDEYE_AFTER_LINES := ["렌즈는 뺐는데… 색은 원래 이래요.", "빼도 빨갛죠? 저도 알아요.", "눈물은 분장이 아니에요. 아마도."]

## 108번 (2026-12-12, 기믹은 Claude): 머리가 키의 절반이라 머리 코일에 들어가지 않음 → 뇌 검사면 진료과로 이관, 다른 부위면 촬영.
## 과거력에 머리 둘레가 적혀 있고, 장비회사에 전화하면 코일이 맞는지 알려 줌(전화는 필수가 아님).
## 뇌 검사인데 촬영하면 몸은 안 부서지고 촬영 실패 + 징계 (destroy "medical").
const BIGHEAD_WHY := "머리가 머리 코일에 안 들어감"
const BIGHEAD_LINE := "머리 둘레 %dcm (기성 모자·헬멧 착용 불가)"
const BIGHEAD_HEAD_CHANCE := 0.5

## 109번 (2026-12-13, 기믹은 Claude): 쇄골 아래가 발끝까지 털. 패치를 털 위에 그대로 붙이고 옴(팔뚝·발등·발뒤꿈치).
## 자리 이름 furnic_N / furfen_N / furmag_N (landmarks_override.json 에 손으로 찍음). 깨끗한 날만 빼고 올 때마다 FUR_ITEMS_N 개.
## 떼면 털이 같이 뽑혀 비명 + 털 뭉치가 날리고 그 자리만 맨살이 남음(그림은 tools/accessories.py 가 구운 *_after.png).
## 패널티는 없음(떼야 하는 물건을 뗀 것). 털 때문에 문신·배꼽 피어싱은 안 나옴. 패치 종류·위험은 원래 있던 것 그대로.
const FUR_ITEMS := {
	"furnic_": {"id": "nicotine", "name": "니코틴 패치", "layer": "outer", "destroy": "burn", "action": "peel"},
	"furfen_": {"id": "fentanyl", "name": "진통제(펜타닐) 패치", "layer": "outer", "destroy": "burn", "action": "peel"},
	"furmag_": {"id": "magtherapy", "name": "자석 치료 패치", "layer": "outer", "destroy": "burn", "action": "peel"},
}
const FUR_ITEMS_N := [1, 3]
const FUR_HISTORY := ["피부과: 레이저 제모 상담 3회 (견적 듣고 포기)", "신발 미착용 (본인 진술: 필요 없음)", "패치 부착 부위 제모 권유받음 (거부)",
	"여름철 땀띠로 내원 이력", "체온 측정: 겨드랑이 불가, 이마로 측정", "주의: 드라이어 사용 시 대기 시간 김"]
const WAX_LINES := ["아야야야! 털! 털이 같이!", "으악! 왁싱은 신청 안 했는데요!", "아악! …거기만 시원해졌네요.", "끄악! 한 번에요, 한 번에!",
	"아아악! 이십 년 기른 건데!", "악! 거기 다시 나려면 석 달이에요!"]
const FUR_COLORS := ["#8a3d1c", "#a8532a", "#6b2c14", "#c06a38"]

## 110번 (2026-12-13, 기믹은 Claude): 머리부터 발끝까지 공들여 꾸미고 옴. 깨끗한 날만 빼고 언제나 자석 속눈썹(+마그네틱 네일)을 하고 있고,
## 처음 누르면 한 번은 못 뗀다고 버팀(물건은 그대로, 패널티 없음) → 한 번 더 누르면 뗌. 놀림거리가 아니라 자기 치장에 자부심이 있는 사람으로 씀.
const FUSSY_IDS := ["maglash", "magnail"]
const FUSSY_LINES := {
	"maglash": ["속눈썹은 안 돼요. 붙이는 데 한 시간이에요.", "이건 제 얼굴의 절반인데요?", "속눈썹만은 봐주시면 안 돼요?"],
	"magnail": ["네일은 어제 새로 한 거예요.", "손톱은 안 돼요. 열 개가 한 세트라고요.", "이거 떼면 손이 허전하단 말이에요."],
}
const FUSSY_GIVE_LINES := ["…알았어요. 떼세요. 살살요.", "흥. 맨얼굴도 예쁘거든요.", "잃어버리면 안 돼요. 한정판이에요.", "다시 붙이는 건 제가 할게요."]
const BIGHEAD_VENDOR_LINES := {
	"no": ["그 머리 둘레면 저희 머리 코일엔 안 들어갑니다. 주문 제작도 안 돼요.", "머리 코일 안지름이 한참 모자랍니다. 억지로 끼우지 마세요.",
		"그 크기는 규격 밖이에요. 진료과와 다른 방법을 찾으셔야 합니다."],
	"ok": ["오늘은 머리 검사가 아니잖아요? 머리 코일은 안 쓰셔도 됩니다.", "머리만 아니면 코일은 맞습니다. 찍으셔도 돼요.",
		"그 부위 코일은 표준 규격으로 충분합니다. 머리가 문제지, 다른 덴 괜찮아요."],
}


## 116번 닌자 (2026-12-21 사용자 "얘네 작업해. 기믹은 봐도 알겠지?" → 그림: 일상복만 닌자, 검사복·신체 그림은 통나무):
## 환복시키면 연기가 펑 터지며 통나무와 바꿔치기함(변신술). 통나무가 검사복을 입고 서 있고, 통나무에는 수리검·쿠나이가 박혀 있음.
## 박힌 것을 다 뽑으면 그대로 촬영(나무는 금속이 아님), 남기면 보통 금속처럼 날아감. 촬영·이관·퇴장으로 나갈 때는 연기와 함께 닌자가 돌아와 걸어 나감.
## 자리 이름 shuri_N / kunai_N (landmarks_override.json 에 손으로 찍음). 깨끗한 날만 빼고 올 때마다 NINJA_ITEMS_N 개. 사람 몸에 다는 물건·틀니는 없음.
## 차트의 이식물·질환 이력은 닌자 본인 것이라 그대로 따짐. 내용·이름·문장은 Claude (사용자 확인 전).
const NINJA_ITEMS := {
	"shuri_": {"id": "shuriken", "name": "통나무에 박힌 수리검", "layer": "under", "destroy": "projectile", "action": "remove"},
	"kunai_": {"id": "kunai", "name": "통나무에 박힌 쿠나이", "layer": "under", "destroy": "projectile", "action": "remove"},
}
const NINJA_ITEMS_N := [1, 3]
const NINJA_HISTORY := ["보호자 진술: 방금까지 옆에 있었음", "대기실 CCTV: 본인 확인 불가 (천장 쪽에 그림자)", "직업 칸을 세 번 고쳐 씀 (회사원 → 무직 → 사범)",
	"채혈 중 연기와 함께 사라짐 (통나무에서 채혈 실패)", "소지품 검사 거부 (본인 진술: 아무것도 없소)", "접수 서명 대신 붓글씨"]
const NINJA_POOF_LINES := ["변신술!", "닌자는 옷을 갈아입지 않는다.", "훗, 그건 통나무다.", "검사는 그 통나무가 받는다.", "(천장에서) 나는 여기 있다."]
const NINJA_BACK_LINES := ["수고했다. 통나무는 가져가마.", "(펑) 다녀왔다.", "훌륭한 솜씨였다. 통나무가 그러더군."]

## 117번 뱀 하반신 (같은 날, 그림: 허리 아래가 뱀 꼬리, 바닥에 사리고 있음):
## 다리가 없어 발찌·종아리 문신·다리 쪽 이식물이 없고, 대신 꼬리를 감은 금 띠("금속 꼬리 링")를 차고 옴.
## 자리 이름 tail_N: 1 = 허리 아래 몸통(검사복 속, 돋보기), 2 = 바닥에 사린 고리, 3 = 꼬리 끝(검사복 밖). 깨끗한 날만 빼고 SNAKE_ITEMS_N 개.
## 무릎·골반·발목 검사로 뽑히면 "꼬리" 검사로 바뀜. 성별 칸 "암컷"(101·114번에 맞춤).
const SNAKE_ITEMS := {
	"tail_": {"id": "tailring", "name": "금속 꼬리 링", "layer": "outer", "destroy": "projectile", "action": "remove"},
}
const SNAKE_ITEMS_N := [1, 3]
const SNAKE_EXAM := ["꼬리", "knee"]
const SNAKE_NO_ANCHORS := ["knee", "thigh", "foot"]          # 다리가 없어 이 부위의 검사·이식물은 안 나옴
const SNAKE_NO_WORDS := ["무릎", "발목", "다리"]             # 무해한 과거력(미끼)에서도 다리 이야기는 뺌
const SNAKE_HISTORY := ["꼬리 포함 길이 %dcm (남는 부분은 말아서 촬영)", "최근 식사: 3주 전 (통째로 삼킴)", "체온 %d.%d℃ (실온과 같음, 본인은 정상이라고 함)",
	"탈피 주기 2개월 (최근 탈피: 지난주)", "신발 치수: 해당 없음", "혀를 날름거리는 습관 (본인 진술: 냄새 맡는 중)", "겨울철 내원 시 졸음 호소"]

## 119번 못 알아듣는 할아버지 (2026-12-21 사용자: "이 할배는 못알아듣는 기믹. 평균 적으로 3~7번 사이 난수로 갈아입히려고 해도, 붉게 움찔거리면서
## 못알아듣는 대사를 치면서 잘 안갈아입혀지고, 정면 후면 회전은 한번 시도에는 50% 확률로 붉게 움찔거리고 또 못알아들어. (정면 후면 회전은 두번 이상
## 시도하면 무조건 되긴 함) 그래서 기믹적으로는 유저가 막 검사복 입히려다가 패널티 입히게하려는 목적"):
## 환복(더블클릭)은 DEAF_CHANGE_N 사이에서 뽑은 번째 시도에야 됨. 그 전 시도는 붉게 움찔 + 엉뚱하게 알아들은 대사. 못 알아들은 시도 자체는 패널티가 없지만,
## 급해서 마구 누르면 홀수 번째 한 번 누름·환복된 뒤의 누름이 평소 규칙대로 잘못된 터치가 됨(이게 함정). 돌리기(A/D·끌기)는 DEAF_TURN_MISS 확률로
## 못 알아듣고, 못 알아들은 바로 다음 시도는 무조건 됨. 도감 상세 보기에서는 기믹 없이 그냥 돌고 갈아입음. 대사·차트 문장은 Claude (사용자 확인 전).
const DEAF_CHANGE_N := [3, 7]
const DEAF_TURN_MISS := 0.5
const DEAF_REFUSE_SEC := 0.7           # 붉게 움찔거리는 길이 (예외 캐릭터의 1.3초보다 짧게)
const DEAF_CHANGE_LINES := ["뭐? 감자를 갈아 먹으라고?", "검사? 나 검사 아니여, 농사꾼이여.", "옷? 옻닭은 못 먹어. 옻 올라.", "갈아입어? 강아지는 집에 두고 왔지.",
	"벗으라고? 버스는 아까 타고 왔어.", "가운? 가을은 벌써 지났는디.", "환복? 한복은 명절에나 입지.", "뭐라고? 크게 좀 말해 봐!", "응? 밥은 먹고 왔어.",
	"갈아? 칼은 안 갈아도 잘 들어.", "검사복? 복은 받을 만큼 받았지.", "뭐? 오시오? 벌써 왔잖여."]
const DEAF_TURN_LINES := ["돌? 돌은 작년에 빼냈어. 쓸개에서.", "뒤로? 뒤뜰엔 고추 심었지.", "돌아서라고? 도라지는 기침에 좋아.", "뭐? 돈 달라고? 돈 없어!",
	"등? 등산은 무릎 땜에 끊었어.", "뒤돌아? 뒤주는 안방에 있지.", "돌라고? 돌잔치는 손주가 했지.", "뭐라고? 이쪽 귀에다 말해 봐.", "뒤? 뒷집 영감은 이사 갔어."]
const DEAF_HISTORY := ["보호자 메모: 크게, 천천히, 세 번 말할 것", "문진은 필담으로 진행 (필담도 가끔 못 알아봄)", "청력 검사 결과지: '네?' 로 가득함",
	"본인 진술: 귀는 멀쩡함. 요즘 사람들이 웅얼거림", "접수에 40분 소요 (이름을 세 번 다르게 대답함)"]

## 118번 슬라임 (같은 날, 그림: 온몸이 살구색 점액, 방울이 뚝뚝 떨어짐):
## 사용자 2026-12-21 "118번은 클릭할때마다 화면에 점액질이 튀게 하자" → 몸을 누를 때마다(환복·물건 떼기·잘못된 터치 가리지 않고) 화면에 점액이 튀어
## 붙었다가 흘러내리며 사라짐 (scripts/work/slime_splat.gd). 패널티 규칙은 그대로.
## Claude 가 더한 것(사용자 확인 전): 몸속에 삼킨 동전·열쇠·옷핀이 방울에 싸여 떠 있음(그림 속 물방울과 닮아 잘 봐야 함).
## 자리 이름 slcoin_N / slkey_N / slpin_N, 깨끗한 날만 빼고 SLIME_ITEMS_N 개. 귀가 없고 젖은 몸이라 귀 물건·패치·문신은 안 나오고,
## 뼈도 장기도 없어 이식물·질환 이력도 없음(106번 해골과 같은 처리). 촬영 사고가 나면 살구색 점액이 튐.
const SLIME_ITEMS := {
	"slcoin_": {"id": "slimecoin", "name": "점액 속 동전", "layer": "under", "destroy": "projectile", "action": "remove"},
	"slkey_": {"id": "slimekey", "name": "점액 속 열쇠", "layer": "under", "destroy": "projectile", "action": "remove"},
	"slpin_": {"id": "slimepin", "name": "점액 속 옷핀", "layer": "under", "destroy": "projectile", "action": "remove"},
}
const SLIME_ITEMS_N := [1, 3]
const SLIME_HISTORY := ["체수분률 97%", "채혈 불가 (전신이 균일한 점액)", "대기실 의자 교체 이력 3회", "악수 자제 권고 (상대방 보호 목적)",
	"체중: 잴 때마다 다름 (흘린 만큼 줄어듦)", "피부과 소견: 매우 촉촉함", "분실물 문의 다수 (본인 몸속에서 발견)"]
const SLIME_COLORS := ["#f8b18b", "#fbc4a2", "#ffe3d0", "#e98f6c"]      # 그림의 살구색 점액 (밝은 곳·어두운 곳)
const SLIME_SPLAT_N := [4, 6]           # 한 번 누를 때 화면에 붙는 덩이 수
const SLIME_SPLAT_SEC := 4.2            # 붙은 덩이가 흘러내리다 사라질 때까지
const SLIME_SPLAT_MAX := 70             # 화면에 남을 수 있는 덩이 수 (넘치면 오래된 것부터 지움)


## 111번 투명인간 (2026-12-13 사용자): "투명인간이라 엔진때문에 악세러리가 안들어갈거야. 얘만 예외로 악세서리가 있을법한 위치 공중에 떠있게"
## → 체형이 비슷한 캐릭터의 몸을 기준으로 물건을 구워(tools/phantom.py) 옷 밖 물건은 허공에, 검사복 속 물건은 돋보기 속 허공에 떠 보임.
## 이름·직업·과거력 문장은 Claude.
const INVISIBLE_HISTORY := ["증명사진 촬영 5회 실패 (사진관 소견: 기계는 정상)", "체온 측정: 비접촉식 불가, 접촉식 36.5℃", "보호자 진술: 어디 있는지 모르겠음",
	"대기실 호명 3회 (계속 앞에 서 있었다고 함)", "채혈: 혈관을 눈으로 찾지 못해 손끝으로 찾음", "피부과: 특이 소견 없음 (소견을 볼 수 없음)"]

## 112번 사람 거죽을 쓴 외계인 (2026-12-13 사용자가 정한 규칙):
##  - 거죽을 쓴 채(지퍼가 있는 사람 모습) 촬영하면 무조건 터지고, 조금 밝은 보랏빛 액체가 뿜어져 나옴
##  - 뒷모습 + 돋보기로 등의 지퍼를 끌어내림. 끝까지 내리거나, 절반 넘게 내리고 놓으면 저절로 끝까지 내려감
##    → 몸짓 연출 뒤 외계인으로 바뀌고, 벗은 거죽은 바닥에 있다가 3초에 걸쳐 사라짐. 지퍼 근처는 몇 번을 눌러도 패널티 없음
##  - 한 번도 거죽을 벗긴 적이 없으면 언제나 사람 모습으로만 옴. 한 번 벗긴 뒤로는 ALIEN_AGAIN_CHANCE 확률로 처음부터 외계인 모습으로도 옴
##  - 외계인의 이름은 읽을 수 없는 글자
## Claude 가 정한 것: 터지면 보통 사고처럼 패널티·징계(사용자가 면제한 것은 지퍼 근처 터치뿐), 거죽에 붙어 있던 물건은 거죽과 함께 벗겨짐,
##  외계인 모습에는 치울 물건이 없음(차트의 이식물·질환 이력은 그대로 따짐), 차트 힌트·대사 문장.
const ALIEN_NAME := "▞▙▚▜▟"
const ALIEN_AGAIN_CHANCE := 0.5
const ALIEN_WHY := "사람 거죽을 쓴 채 촬영"
const ALIEN_FADE_HOLD := 2.0          # 벗은 거죽이 바닥에 그대로 있는 시간 (초)
const ALIEN_FADE_SEC := 3.0           # 그 뒤 사라지는 데 걸리는 시간 (2026-12-13 사용자: 3초)
const ALIEN_HINTS := ["피부 탄력 검사: 나이에 비해 지나치게 양호", "등 가려움 호소 (본인이 긁지 못하게 함)", "체온 31.2℃ (재측정 권유, 거부)",
	"건강검진: 등 쪽 청진 거부", "주민등록 주소: 판독 불가", "때밀이 금지 (본인 요청)"]
const ALIEN_HISTORY := ["▚▟ 행성 정기 검진 대상", "산소 호흡 적응 훈련 수료", "지구 체류 허가 (갱신 필요)", "더듬이 접이 수술 이력 없음"]
const ZIP_TOUCH_LINES := ["등은 안 보셔도 됩니다.", "거긴… 점이에요. 길쭉한 점.", "어어, 그거 장식이에요.", "간지럽습니다. 정말로요.", "잠깐만요, 그건 내리는 게 아니라…"]
const ALIEN_REVEAL_LINES := ["…들켰네요. 촬영은 그대로 부탁드립니다.", "휴, 그거 입으면 덥거든요.", "지구 옷은 지퍼가 등에 있어서 불편해요.", "비밀로 해 주세요. 체류 심사 중이라."]
const ALIEN_ENTER_LINES := ["오늘은 편하게 왔습니다.", "저번엔 실례가 많았습니다.", "▚▟▙. 아, 안녕하세요.", "거죽은 세탁 맡겼어요."]
const ALIEN_COLORS := ["#c9a3ee", "#b48be6", "#e3ccff", "#9f74d6"]      # 조금 밝은 보랏빛 액체 (2026-12-13 사용자)


## 114번 일미호, 변신하는 여우 수인 (2026-12-14 사용자가 정한 규칙):
##  "1~99까지의 캐릭터로 변신해있다가, 누르면 연기가 펑 터지고, '사실 나였어, 자기' 같은 멘트를 치면서 일상복차림의 114번이 나오는거야.
##   그 이후는 차이 없이 똑같음." + "얘는 유혹적인 대사로 꾸려줘"
## Claude 가 정한 것 (사용자 확인 전):
##  - 흉내 낼 환자는 그 모드에 나올 수 있는 일반 환자(1~99번) 가운데 무작위. 변신해 있는 동안은 그 환자의 일상복 그림·키·목소리·말투로 들어오고,
##    차트의 이름·성별·나이·생년월일·키·몸무게·직업도 그 환자 것. 검사·과거력 같은 나머지 칸은 처음부터 본인 것(유심히 보면 어긋남)
##  - 변신해 있는 동안은 몸 어디를 눌러도 연기가 터짐. 이 터치는 잘못된 터치로 안 침. 본인 몸의 물건은 변신이 풀린 뒤에야 보임
##  - 변신이 풀리면 차트의 인적 사항이 본인 것으로 바뀌고, 그때 도감에 등록됨. 그 뒤는 여느 환자와 같음(환복 → 물건 → 촬영·이관)
##  - 변신한 채 촬영하면 일상복 그대로 촬영한 것과 같고(전신 파괴), 변신한 채 이관하면 본인 차트 기준으로 판정
##  - 이름·직업·차트 단서·들어올 때 가끔 새는 말버릇(FOX_SLIP), 성별 칸 "암컷"(101번 수인이 "수컷"인 것에 맞춤)
const FOX_KEYS := ["name", "sex", "age", "birth", "height", "weight", "voice", "job"]     # 변신해 있는 동안 흉내 낸 환자 것으로 바뀌는 칸
const FOX_REVEAL_LINES := ["사실 나였어, 자기.", "짠. 사실 나였어, 자기.", "후후, 사실 나였어, 자기.", "속았지? 나야, 자기.", "자기 놀란 얼굴, 그거 보러 왔어."]
const FOX_SLIP_CHANCE := 0.3
const FOX_SLIP_LINES := ["안녕하세요, 자기… 아니, 선생님.", "오늘도 멋지… 크흠. 안녕하세요.", "보고 싶었… 아니, 처음 뵙겠습니다.", "검사받으러 왔어, 자… 왔습니다."]
const FOX_HINTS := ["접수 직원 진술: 대기실에서 꼬리를 본 것 같다고 함", "신분증 사진 대조: 볼 때마다 얼굴이 다름 (매번 통과)", "보호자 연락처 칸: '자기'라고만 적음",
	"대기실 CCTV: 들어온 사람과 앉아 있는 사람이 다름", "꼬리 관련 문의 사절 (본인 요청)", "접수 서명 필체가 방문 때마다 다름"]
const POOF_COLORS := ["#f6f3ec", "#dfe4e6", "#c4ccd0", "#f7d3b5"]      # 연기: 흰빛·옅은 회색 + 여우 털빛이 살짝


static func cast_size(day: int, radio := false) -> int:
	if radio:
		return CAST_ORDER.size()
	var wd := clampi(workdays_until(maxi(day, 1)), 1, CAST_BY_WORKDAY.size())
	return int(CAST_BY_WORKDAY[wd - 1])


## 출근 모드: 이미 나온 얼굴의 뽑힐 가중치 (2026-12-11 사용자: 엔딩에 가까울수록 예전 얼굴은 낮은 빈도).
## 처음 보는 얼굴 = 1. 본 얼굴 = D1 1.0 → 마지막 근무일 OLD_FACE_END 로 줄고, 나온 횟수마다 1/(1 + 0.3×횟수) 를 더 곱함 (Claude 판단)
## 2026-12-21 사용자 "출근모드 4주차 부터는 … 확률을 동일하게": 4주차(22일차~)에는 그날 나오는 캐릭터 모두 같은 확률 (가중치 1).
## 연속 방지와 하루 최대 2번(SAME_FACE_PER_DAY)은 그대로.
const OLD_FACE_END := 0.25
const EVEN_FACE_FROM_DAY := 22
const OLD_FACE_PER_SEEN := 0.3
## 같은 환자는 하루 최대 이 횟수 (사용자 승인 2026-12-11). 인원보다 환자가 훨씬 많아 뽑을 사람이 없으면 그때만 풂
const SAME_FACE_PER_DAY := 2

static func old_face_weight(day: int, seen_times: int) -> float:
	if seen_times <= 0 or day >= EVEN_FACE_FROM_DAY:
		return 1.0
	var t := clampf(float(workdays_until(maxi(day, 1)) - 1) / float(WORKDAYS - 1), 0.0, 1.0)
	return lerpf(1.0, OLD_FACE_END, t) / (1.0 + OLD_FACE_PER_SEEN * seen_times)


static func stage_of(day: int) -> int:
	var s := 0
	for i in STAGE_DAYS.size():
		if day >= STAGE_DAYS[i]:
			s = i
	return s


## 라운드 시간(초) (2026-12-10 사용자: "6일차까지는 3분, 그 다음 5분, 그 다음 7분").
## 정정 (같은 날 사용자 "3분~4분~5분"): 1~6일 3분, 7~13일 4분, 14일~ 5분. 경계(7·14일차)는 등장 인원 단계에 맞춘 값 (사용자 확인 전).
## 주말 도입(2026-12-11)으로 경계를 월요일(8·15일차)로: 첫 주 3분, 둘째 주 4분, 셋째 주부터 5분.
## 2026-12-14 사용자 확정(근무 18일): 근무일 D1~4 3분, D5~9 4분, D10~18 5분 → 달력 1·5·11일차부터
## 2026-12-17 사용자 "15일부터 6분으로": 15일차(셋째 주 월요일 = 근무일 D13)부터 6분. 5분은 11~14일차(D10~12)
## 방사선사 모드 하루 근무 시간(초): 2026-12-15 사용자 "방사선사 모드는 5분으로" (전 7분 = 420초)
## → 2026-12-17 사용자 "방사선사 모드도 6분 기본으로" (360초)
## 2026-12-20 근무 20일 배치안: D1~4 3분 / D5~9 4분 / D10~14 5분 / D15~ 6분 → 달력 1·5·12·19일차부터
const RADIO_ROUND_SEC := 360.0
const ROUND_STEPS := [[1, 180.0], [5, 240.0], [12, 300.0], [19, 360.0]]
static func round_seconds(day: int) -> float:
	var sec := 180.0
	for st in ROUND_STEPS:
		if day >= int(st[0]):
			sec = float(st[1])
	return sec


## 환자당 수당 B (확정): 9,000원에서 시작해 마지막 단계에 19,800원.
## 단계가 8 → 10개로 늘어(2026-12-14) 강화일마다 +1,350원 → +1,080원 (끝 금액 19,800원은 그대로. Claude 판단, 사용자 확인 전)
const PAY_START := 9000
const PAY_STEP := 1080
static func pay_per_patient(day: int) -> int:
	return PAY_START + PAY_STEP * stage_of(day)


## 출근 모드 숙소 임대료: 일급을 받자마자 빠짐 (쉬는 주말은 없음). 근무일 순번 기준으로 일정하게 오름, 100원 단위.
## 2026-12-10 처음(사용자): 5만 → 10일차 10만 → 30일차 15만. 같은 날 사용자 "금액으로만 조절해봐" → 3만 → 8만 → 12만 (Claude 판단).
## 2026-12-14 근무 18일로 줄며 근무일 기준으로: D1 RENT_FIRST → D7 RENT_MID → D18 RENT_LAST (값은 밸런스 시뮬로 맞춤, 사용자 확인 전)
const RENT_FIRST := 30000
const RENT_MID := 80000
## 2026-12-20 근무 20일(주 5일): 일한 시간이 12% 늘어 벌이가 커진 만큼 마지막 날 12만 → 15만 (합계 약 150만 → 191만).
## 시뮬(tools/balance_sim.py): 숙련 승진 43%·번듯 40%, 상급 럭셔리 94%, 고수 내 집 93%. 엔딩 금액은 그대로 (Claude 판단, 사용자 확인 전)
const RENT_LAST := 150000
const RENT_MID_D := 7

static func rent(day: int) -> int:
	var d := clampi(workdays_until(maxi(day, 1)), 1, WORKDAYS)
	var w: float
	if d <= RENT_MID_D:
		w = RENT_FIRST + (d - 1) * float(RENT_MID - RENT_FIRST) / float(RENT_MID_D - 1)
	else:
		w = RENT_MID + (d - RENT_MID_D) * float(RENT_LAST - RENT_MID) / float(WORKDAYS - RENT_MID_D)
	return int(round(w / 100.0)) * 100


## 마지막 날 엔딩 금액 기준 (패널티 조건은 그대로). 처음: 내 집·럭셔리 500만, 승진 350만, 번듯한 직장인·엄마 150만.
## 2026-12-10 밸런스 시뮬 뒤 1,200만 / 800만 / 500만 으로 올림 (Claude 판단, 사용자 "금액으로만 조절해봐")
## 2026-12-11 주말(근무 23일)과 라운드 3·4·5분이 들어가 벌이가 줄어 600만 / 450만 / 250만 으로 다시 맞춤
## (Claude 판단, 사용자 확인 전. 시뮬 /mnt/project-files/build/balance_sim/sim5.py·t7.py: 고수 내 집, 상급 승진, 숙련 엄마가 대부분)
## 2026-12-13 재시뮬(물건 2~5개·콤보·근무일 강화일로 벌이가 20~50% 늘어 승진 엔딩이 비고 번듯한 직장인이 1%):
## 사용자 결정 카드 "금액+수습 3일+패널티 15회" → 700만 / 500만 / 300만, 승진·번듯한 직장인의 패널티 상한 10 → 15회,
## 처음 3근무일은 수습 기간이라 잔고가 마이너스여도 조기 해고하지 않음. 시뮬: tools/balance_sim.py
## 2026-12-13 밤 사용자: "내 집 마련은 패널티 0회에 500만원으로 처리하자. 나머지는 그대로"
## → 내 집 마련 = END_HOME(500만) 이상 + 패널티 0회. 럭셔리는 그대로 END_LUXURY(700만) 이상(패널티 1회 이상일 때만 남음)
## 2026-12-15 근무 18일 개편(촬영 중에도 시계가 흐름): 벌이가 예전의 약 60% (시뮬 중앙값 고수 467만·상급 372만·숙련 259만)
## → 같은 비율로 내림: 내 집 300만(패널티 0회) / 럭셔리 420만 / 승진 300만 / 번듯한 직장인·엄마 180만 (Claude 판단, 사용자 확인 전)
## 2026-12-15 사용자 확정: 럭셔리 420만 → 400만 (나머지 금액은 그대로)
## 시뮬 결과: 고수 내 집 100%, 상급 승진 96%, 숙련 번듯 88%, 보통 해고 57%·조기 해고 22%·감옥 20%, 초보 조기 해고(중앙 4일차)
const END_HOME := 3000000
const END_LUXURY := 4000000
const END_PROMO := 3000000
const END_DECENT := 1800000
const END_PEN_CAP := 15
const TRAINEE_DAYS := 3

## 수습 기간(처음 TRAINEE_DAYS 근무일)인지: 이 날들은 출근할 때 누적 소득이 0원 밑이어도 조기 해고가 없음
static func trainee(day: int) -> bool:
	return workdays_until(day) <= TRAINEE_DAYS


## 방사선사 모드 보수교육비 (2026-12-10 사용자): 5일에 한 번. 내고 나서 0원 이하면 바로 종료
## 2026-12-18 사용자 "보수 교육비 10만원으로 줄여" (그 전 50만 원)
const EDU_FEE := 100000
const EDU_EVERY := 5


## 겹쳐 입기 기믹 스위치. 지금은 꺼 둠: 신체+검사복 합성 그림을 받은 뒤 켭니다 (2026-12-09 사용자)
const LAYERED_ENABLED := false
## 운영자 모드(개발·점검용 기능: 하루 스킵, 저장 없이 출근, 특수 캐릭터만 등장)는 이제 상수가 아니라 Game.operator.
## 2026-12-13 사용자: 설정 창의 "소리·화면" 버튼을 OPERATOR_TAPS 번 누르면 켜지고, 게임을 켤 때마다 꺼진 채로 시작.
const OPERATOR_TAPS := 5

## 틀니 (2026-12-09 사용자): 50대 이상만. 차트에 적히지 않고, 입이 3초에 한 번 꾸물거림
## 원장 뇌물 (2026-12-10 사용자): 다음 출근 전에 돈을 내고 징계 1회 삭제.
## 처음 30만 원·하루 한 번 → 밸런스 시뮬 뒤 10만 원·하루 횟수 무제한 (2026-12-10, 사용자 선택 카드)
const BRIBE_COST := 100000
## 하루에 낼 수 있는 횟수. 0 = 무제한
const BRIBE_PER_DAY := 0
## 아무 기믹도 없는 환자 비율 (2026-12-10 사용자: 2%). 환복만 하면 바로 촬영
const CLEAN_CHANCE := 0.02
## 장비회사 콜이 열리는 단계 (11일차 = 전기 이식기기가 나오기 시작하는 날. Claude 제안, 사용자 확인 전)
## 단계별 "이관이 정답인 환자" 비율 (이식물 카드가 열리는 단계 3부터). 전기 이식기기는 장비회사가 된다고 하면 촬영이라 실제 이관 비율은 조금 낮음.
## 2026-12-14: 단계가 11개로 늘며 표를 상수로 꺼냄. 단계 3은 0.2 → 0.22 (테스터: 초반에 이관이 잘 안 나옴), 종합 시험부터 0.36
const REFER_CHANCE := [0.0, 0.0, 0.0, 0.22, 0.25, 0.3, 0.3, 0.32, 0.34, 0.36, 0.36]
## 새 기믹이 열린 첫날 (2026-12-20 사용자 "출근 모드에서 새 기믹이 생길 때에는 새 기믹이 확률적으로 더 많이 나오는지 봐줘"):
## 출근 모드에서 그 단계가 열린 당일(DB.debut_day)에만, 그날 새로 열린 것이 평소보다 훨씬 자주 나옴. 다음 날부터는 평소 비율.
## 물건(2·3일차): 새 물건이 뽑기 통에 DEBUT_ITEM_BOOST 배, 검사복 속 물건은 거기에 DEBUT_UNDER_BOOST 배 더. 2일차 틀니는 DEBUT_DENTURE_CHANCE.
## 이관 사유(5·9·11·15·19일차): 새 종류(DEBUT_CATS)를 지금 목록 길이 × DEBUT_REFER_SHARE 만큼 더 넣어 이관 환자의 절반 남짓이 새 사유.
## 배수는 Claude 판단 (사용자 확인 전). 방사선사 모드·종합 시험은 모든 기믹이 평소 비율로 섞임.
const DEBUT_ITEM_BOOST := 3
const DEBUT_UNDER_BOOST := 2
const DEBUT_DENTURE_CHANCE := 0.5
const DEBUT_REFER_SHARE := 1.0
const DEBUT_CATS := {4: ["active"], 5: ["foreign"], 6: ["condition"], 7: ["fake"], 8: ["tesla", "recent"]}

## 1일차 맛보기 (2026-12-21 사용자 "첫날부터 숨은 물건도 나오게 하고, 개수가 적게 하자"):
## 출근 모드 1일차(단계 0)에도 검사복 속 물건이 나옴. 환자마다 DAY1_HIDDEN_CHANCE 로 딱 하나,
## DAY1_HIDDEN_STAGE 단계까지의 검사복 속 물건(지금은 배꼽 피어싱) 가운데 그 캐릭터 그림에 준비된 것만.
## 그 환자의 물건 수는 그대로(숨은 물건이 보이는 물건 한 자리를 대신함).
## 같은 날 사용자 "더 늘려. 너무 적다. 그냥 2일차에 비해 물건 개수가 적게 해" → 확률 0.1 → 0.25 (값은 Claude 판단),
## 대신 1일차는 환자당 물건이 1~2개 (2일차 1~3개, PatientGen._items 의 counts).
const DAY1_HIDDEN_CHANCE := 0.25
const DAY1_HIDDEN_STAGE := 1

static func debut_day(mode: String, day: int) -> bool:
	return mode == "career" and day in STAGE_DAYS
## 과잉 거절 함정 (단계 TESLA_STAGE~): 금속이지만 찍어도 되는 이식물(정상 카드)이 섞일 확률. 그 전 단계는 0.3
const TRAP_BAIT := 0.5
## 종합 시험 (단계 EXAM_STAGE~, 2026-12-14 사용자: "다 겹쳐서 결국 이관만 하면 되는 쉬운 문제가 되지 않게"):
## 겁나 보이지만 찍어도 되는 요소를 한 환자에 여러 개 겹침. 촬영이 정답인 환자가 절반을 넘게 유지하고, 괜히 이관하면 더 크게 깎음.
const EXAM_BAIT := 0.7          # 정상 카드 이식물 하나
const EXAM_BAIT_2 := 0.3        # 하나 더
const EXAM_COND_BAIT := 0.6     # 조영·신장·임신·폐소공포 쪽 미끼 (수치 정상, 수유 중, 가벼운 폐소공포 …)
const EXAM_XRAY_CLEAR := 0.16   # 파편 이력은 있는데 사진이 깨끗 (평소 XRAY_CLEAR_CHANCE)
## 2026-12-15 사용자 "불필요 이관이랑 만져서 나가는 애들은 급여 패널티 살짝 줄여" → 값은 Claude 판단:
## 불필요 이관 1.2 → 1.1배, 종합 시험부터 2.0 → 1.8배, 두 번 만져 나간 환자 총 1.5 → 1.3배(터치 1배 + 퇴장 0.5 → 0.3)
## 2026-12-18 사용자 "불필요 이관 2배 차감은 없애고": 종합 시험에서 따로 키우던 배수(EXAM_UNNEEDED_MULT 1.8)를 없앰. 이제 언제나 UNNEEDED_MULT
const UNNEEDED_MULT := 1.1       # 불필요 이관 차감 배수 (출근·방사선사 모드, 모든 날)
const LEFT_EXTRA_MULT := 0.3    # 두 번 잘못 만져 환자가 나갈 때 터치 1회분에 더 빠지는 몫

## 기다리다 지친 환자 (2026-12-18 사용자: "17일차부터는 한 명이 30초 이상 잡아먹으면 화내면서 나가버리고 징계 한 개",
## "당연히 징계니까 비용 패널티 있어야지"). 출근 모드만. 걸어 들어온 뒤부터 촬영·이관을 누를 때까지 잼 (일시 정지 중엔 멈춤).
## 차감은 두 번 잘못 만져 나간 환자와 같은 총 1.3배 + 패널티 1회 + 징계 1회 (배수는 Claude 판단)
## 같은 날 사용자 "방사선사 모드에서는 30초 퇴장은 기본으로" → 방사선사 모드는 처음부터 켜짐 (징계 1회라 그대로 끝).
## 방사선사 모드는 일시 정지 중에도 시계가 흐르므로 이 시간도 같이 흐름
const IMPATIENT_FROM_DAY := 23         # 근무일 D17 (2026-12-20 근무 20일. 그 전: 17일차)
const IMPATIENT_SEC := 30.0
const IMPATIENT_WARN_SEC := 20.0     # 이때 한 번 재촉하고, 남은 초가 환자 얼굴 옆에 뜸
const IMPATIENT_MULT := 1.3
const IMPATIENT_WHY := "30초 넘게 붙잡음 (환자 퇴장)"
const IMPATIENT_WARN_LINES := ["저기요, 아직이에요?", "언제 끝나요? 저 바빠요.", "얼마나 더 서 있어야 돼요?", "빨리 좀 해 주세요.", "주차 시간 끝나가는데요.",
	"혹시 저 잊으신 거 아니죠?", "다리 아파요. 아직이에요?"]
const IMPATIENT_WARN_LINES_CHILD := ["언제 끝나요? 심심해요.", "엄마가 밖에서 기다려요!", "아직이에요? 다리 아파요."]
const IMPATIENT_LEAVE_LINES := ["됐어요! 다른 병원 갈게요!", "사람을 세워 놓고 뭐 하는 거예요!", "시간 아까워서 못 있겠네.", "민원 넣을 거예요. 진짜로.",
	"30분도 아니고, 이게 뭐예요!", "에잉, 오늘 안 찍어!"]
const IMPATIENT_LEAVE_LINES_CHILD := ["나 집에 갈래!", "엄마! 여기 이상해!", "흥, 안 해!"]

static func impatient_on(mode: String, day: int) -> bool:
	return mode == "radio" or (mode == "career" and day >= IMPATIENT_FROM_DAY)

## 장비 점검 날 (2026-12-18 사용자가 고른 안 "16일차 장비 점검 날"): 3T 장비가 점검에 들어가 하루 종일 1.5T 만 씀.
## 이날부터 카드 조건에 "3T 장비에서만"(3T 에서만 시험한 이식물)이 섞임 → 1.5T 인 날엔 이관. 방사선사 모드는 처음부터 섞임.
const MAINT_DAY := 22                  # 근무일 D16 (2026-12-20 근무 20일. 그 전: 16일차)
const TESLA_LOW_WHY := "카드 조건 3T 장비에서만 (오늘 장비 1.5T)"
const FIELD_3T_ONLY := "3T only"     # 카드 field 값. 보드판에는 "3T 장비에서만"

static func three_t_only_on(mode: String, day: int) -> bool:
	return mode == "radio" or day >= MAINT_DAY
## ---------------------------------------------------------------- 딸려 오는 장비 (2026-12-20 사용자)
## 사용자가 고른 2월 17일(근무일 D13) 새 기믹 "딸려 오는 장비(미사일 효과)": 산소통 카트·휠체어·링거 폴대가 환자 옆에 같이 들어옴.
## 철제(은색·회색)면 눌러서 MRI용(흰 몸체·청록 포인트·MR 스티커)으로 바꿔야 하고, 그대로 촬영하면 장비가 자석으로 날아가 환자째 박살
## (신체 파괴와 같은 처리: 2배 차감 + 패널티 + 징계). 처음부터 MRI용을 끌고 오는 환자도 섞임: 그대로 두면 되고 눌러도 패널티 없음.
## 출근 모드 17일차부터, 방사선사 모드는 늘. 특수 캐릭터(101번~)·이상한 캐릭터·깨끗한 환자(2%)는 장비 없이 옴.
## 그림은 사용자 제공 6장 (assets/tools/equip_<id>_steel.png / _mr.png, 짝끼리 같은 틀이라 그대로 바꿔 끼움. 원본 art_source/tools/equip).
## 확률·화면 속 크기와 자리·이름·문장은 Claude 판단 (사용자 확인 전).
const EQUIP_DAY := 17
const EQUIP_CHANCE := 0.28           # 환자가 장비를 끌고 올 확률
const EQUIP_SAFE_CHANCE := 0.3       # 그 장비가 처음부터 MRI용일 확률 (미끼: 손댈 것 없음)
const EQUIP_IDS := ["tank", "chair", "pole"]
## h = 화면 속 높이(cm), x = 환자 가운데에서 오른쪽으로 떨어진 거리(cm). 환자 뒤에 서 있어서 몸에 가린 부분은 안 눌림
const EQUIP := {
	"tank": {"name": "철제 산소통", "safe": "MRI용 산소통", "why": "철제 산소통을 그대로 들임", "swap": "철제 산소통 → MRI용으로 교체", "h": 104.0, "x": 47.0},
	"chair": {"name": "철제 휠체어", "safe": "MRI용 휠체어", "why": "철제 휠체어를 그대로 들임", "swap": "철제 휠체어 → MRI용으로 교체", "h": 90.0, "x": 27.0},
	"pole": {"name": "철제 링거 폴대", "safe": "MRI용 링거 폴대", "why": "철제 링거 폴대를 그대로 들임", "swap": "철제 링거 폴대 → MRI용으로 교체", "h": 150.0, "x": 43.0},
}
const EQUIP_SAFE_NOTE := "이미 MRI용 장비입니다"
## 바꿔 준 뒤 환자가 하는 말
const EQUIP_SWAP_LINES := {
	"tank": ["어, 산소통이 가벼워졌네요?", "숨은 그대로 쉬어져요. 다행이다.", "하얀 통이 더 예쁘네요."],
	"chair": ["휠체어가 하얘졌네요.", "이건 쇠가 아니에요? 신기하네.", "제 휠체어는 꼭 돌려주세요."],
	"pole": ["폴대까지 바꿔야 해요?", "수액은 그대로 맞는 거죠?", "바퀴 소리가 조용해졌네요."],
}

static func equip_on(mode: String, day: int) -> bool:
	return mode == "radio" or day >= EQUIP_DAY

static func equip_tex(id: String, safe: bool) -> String:
	return "res://assets/tools/equip_%s_%s.png" % [id, "mr" if safe else "steel"]


## ---------------------------------------------------------------- 원장의 VIP 환자 (2026-12-20 사용자)
## 사용자가 고른 원장 기믹 1번 "원장의 VIP 환자: 원장이 '빨리 찍어'라고 재촉하지만 실제로는 이관이 정답인 함정".
## 출근 모드 원장 등장일(단계 BOSS_STAGE = 25·26일차)에만. VIP 가 들어오면 원장이 따라 들어와 서류 볼 것 없이 찍으라고 재촉하고, 무대 위에 금빛 VIP 표가 뜸.
## VIP 는 이관이 정답일 확률이 훨씬 높음(VIP_REFER_CHANCE). 전부는 아님: 전부면 "VIP = 이관" 한 줄 공식이 되어 차트를 볼 이유가 없어짐 (Claude 판단, 사용자 확인 전).
## 돈·징계는 평소 규칙 그대로이고 원장은 결과에 따라 한마디만 함. 확률·문장은 Claude 판단.
const VIP_CHANCE := 0.18
const VIP_REFER_CHANCE := 0.75
const VIP_TAG := "원장 VIP"
const VIP_LINES := ["내 골프 친구야. 묻지 말고 빨리 찍어.", "이분은 VIP야. 서류 볼 것 없이 바로 찍게.", "이사장님 조카분이셔. 기다리게 하지 마.",
	"후원회장님이야. 5분 안에 끝내.", "내 손님이네. 차트는 내가 봤어. 찍어.", "귀한 분이야. 이관 같은 소리는 하지도 말게."]
const VIP_REFER_OK_LINES := ["…이관? 내 손님을? 흠, 사유는 있겠지.", "골프 약속은 물 건너갔군. …잘 봤네.", "배짱은 있군. 사고보단 낫지."]
const VIP_BOOM_LINES := ["내 VIP를…! 이건 전부 자네 책임이야.", "찍으라고 했지 터뜨리라고는 안 했네!", "후원금이 날아갔군. 자네 월급도."]
const VIP_SCAN_OK_LINES := ["거 봐, 내 말대로 하니 빠르잖나.", "좋아. VIP는 이렇게 모시는 거야."]
const VIP_WASTE_LINES := ["멀쩡한 내 손님을 돌려보내? 깎아야겠군.", "찍어도 되는 분이었잖나. 실망이야."]


## ---------------------------------------------------------------- 원장의 갑질 쪽지 (2026-12-20 사용자)
## 사용자가 고른 원장 기믹 3번 "원장의 갑질 지시: 쪽지로 엉뚱한 지시를 내림 (따르면 벌금, 안 따르면 원장 말풍선만)".
## 출근 모드 원장 등장일에만. 환자가 들어올 때 보드판에 붉은 원장 쪽지가 한 장 붙음(눌러서 뗌): 안전 절차를 건너뛰라는 지시.
## 지시는 환자 사정과 상관없이 고르므로 쪽지가 정답을 알려 주지는 않음. 따르다 사고가 나면 평소 그 실수의 차감·징계가 그대로 나가고(벌금) 원장은 모르는 척.
## 무시하고 제대로 하면 원장이 투덜대는 한마디뿐(돈·패널티 없음). 횟수·지시 내용·문장은 Claude 판단.
const BOSS_NOTE_MAX := 3              # 하루에 붙는 쪽지: 1장은 꼭, 많으면 이만큼
const BOSS_NOTE_MORE := 0.6
const BOSS_NOTE_COLOR := "#f08a7c"
## id: nochange 환복 건너뛰기 / keep 금속 그대로 / allscan 이관 금지 / nocall 장비회사 콜 금지 / noxray 엑스레이 금지. 글은 한 줄 9자 안쪽
const BOSS_NOTES := [
	{"id": "nochange", "text": "환복 생략!\n세탁비 절감\n-원장"},
	{"id": "nochange", "text": "옷 갈아입힐\n시간에 한 명\n더! -원장"},
	{"id": "keep", "text": "금속 빼지 마\n환자 기분\n상함 -원장"},
	{"id": "keep", "text": "귀금속 손대면\n분실 민원!\n그대로 -원장"},
	{"id": "allscan", "text": "이관 금지!\n무조건 촬영\n실적! -원장"},
	{"id": "allscan", "text": "돌려보내면\n매출이 없네\n다 찍어 -원장"},
	{"id": "nocall", "text": "장비회사 콜\n금지. 통화료\n아까움 -원장"},
	{"id": "noxray", "text": "엑스레이 금지\n전기세가\n얼만데 -원장"},
]
## 쪽지대로 하다 사고가 났을 때 / 쪽지를 무시하고 제대로 했을 때 원장이 하는 말
const BOSS_NOTE_DENY_LINES := ["쪽지? 난 그런 거 쓴 적 없네.", "내가 시켰다는 증거 있나? 자네 판단이었지.", "지시는 지시고, 책임은 자네 거야.", "농담을 진담으로 듣나? 깎이는 건 자네야."]
const BOSS_NOTE_DEFY_LINES := ["내 쪽지를 무시해? …결과가 좋으니 넘어가지.", "말을 안 듣는군. 흠, 사고는 없었으니.", "쪽지 못 봤나? …됐네, 실적만 내게.", "고집은. 이번만 봐주는 거야."]


## 원장 쪽지 한 장을 겪은 뒤의 결과. kind = Game.finish_patient 에 넘긴 종류.
## 돌려주는 값: "deny" 쪽지대로 하다 사고 / "defy" 쪽지를 무시하고 제대로 함 / "" 쪽지와 상관없는 결과
static func boss_note_result(id: String, kind: String, p: Dictionary) -> String:
	var left := false
	for it in p.get("items", []):
		if not it.get("removed", false):
			left = true
	var v: Dictionary = p.get("vendor", {})
	match kind:
		"destroyed":
			if (id == "nochange" and not p.get("changed", false)) or (id == "keep" and left) or (id == "allscan" and p.get("refer", false)):
				return "deny"
		"skip_check":
			if (id == "nocall" and v.get("need", false) and not v.get("called", false)) or (id == "noxray" and p.has("skip_note")):
				return "deny"
		"ok", "refer_ok":
			if id == "nochange" or (id == "keep" and not (p.get("items", []) as Array).is_empty()) or (id == "allscan" and kind == "refer_ok") \
					or (id == "nocall" and v.get("need", false)) or (id == "noxray" and p.get("xray_need", false)):
				return "defy"
	return ""


## 시술 후 대기 기간 (단계 TESLA_STAGE~): 스텐트·판막·필터 카드에 "시술 6주 뒤부터". 차트의 시술 날짜와 오늘 날짜를 견줌 [게임 단순화]
const WAIT_WEEKS := 6
const WAIT_DAYS := 42
const RECENT_OK_CHANCE := 0.45  # 대기 기간이 있는 이식물(미끼)이 "최근 시술이지만 6주는 지남"으로 적힐 확률
const TESLA_WHY := "카드 조건 1.5T 까지 (오늘 장비 3T)"
const RECENT_WHY := "시술 후 6주가 안 됨"
## 그날 장비가 3T 일 확률 (나머지는 1.5T)
const TESLA_3T_CHANCE := 0.6
const REFER_STAGE := 3     # 9일차(D7, 2026-12-11 당김. 그 전엔 8일차·7일차): 이식물 카드와 함께 [진료과로 이관]이 열림 (그 전에는 이관할 환자가 없음)
const VENDOR_STAGE := 4
const VENDOR_CALL_SEC := 2.4          # 통화에 걸리는 시간 (근무 시계는 계속 흐름)
const VENDOR_OK_CHANCE := 0.5
const LEGACY_UNSAFE_CHANCE := 0.15    # 전기 이식기기 카드가 구형(MR Unsafe)일 확률: 콜 없이 이관

## 장비회사 직원의 답 (실제 MR Conditional 조건을 단순화).
## 박동기·제세동기: 본체와 리드가 모두 조건부 모델인지, 이식 6주, 배터리 교체 시기, 끊어지거나 남겨진 리드.
## 인공와우: 내부 자석과 고정 밴드. 자극기: 구성·임피던스·MRI 모드. 펌프·션트: 촬영 뒤 점검.
const VENDOR_LINES := {
	"pacemaker": {"ok": ["본체랑 리드 모두 조건부 모델 맞습니다. MRI 모드로 바꿔 드렸어요. 찍으셔도 됩니다.",
			"시리얼 확인했습니다. 전신 촬영 되는 구성이고 MRI 모드 켰어요. 끝나면 꼭 원래대로 돌려야 합니다.",
			"리드 저항, 배터리 다 정상입니다. 1.5T 기준으로 찍으세요.",
			"환자분 박동기 의존도 확인했고 고정 박동 모드로 바꿨습니다. 촬영 가능합니다.",
			"이식 3년 차, 조건 전부 충족입니다. 촬영하셔도 됩니다."],
		"no": ["리드가 조건부 모델이 아니네요. 촬영 안 됩니다.", "이식한 지 6주가 안 됐습니다. 지금은 안 됩니다.",
			"배터리 교체 시기라 MRI 모드 전환이 안 됩니다.", "본체만 바꾸고 예전 리드를 그대로 쓰신 분이에요. 조합이 조건 밖입니다.",
			"리드 저항값이 튀어요. 오늘은 촬영 불가입니다.", "흉부에 버려진 리드 조각이 남아 있다고 기록돼 있네요. 안 됩니다."]},
	"icd": {"ok": ["조건 다 맞습니다. 충격 치료 꺼 두었으니 찍으셔도 됩니다.",
			"빈맥 치료 기능 정지했습니다. 촬영 동안 심전도 감시만 붙여 주세요.",
			"본체·리드 같은 회사 조건부 조합 맞아요. 찍으셔도 됩니다.",
			"1.5T 전신 가능 모델입니다. 끝나면 바로 치료 기능 다시 켤게요."],
		"no": ["예전 리드가 몸에 남아 있는 분입니다. 촬영 안 됩니다.", "리드 하나가 끊어져 있어요. 촬영 안 됩니다.",
			"이식한 지 6주가 안 됐습니다.", "최근에 충격이 여러 번 나갔던 분이라 기능을 끌 수가 없어요. 안 됩니다.",
			"다른 회사 리드랑 섞인 조합입니다. 조건 확인이 안 돼요.", "배터리가 거의 없어서 설정 변경을 못 합니다."]},
	"cochlear": {"ok": ["전용 고정 밴드 채우면 1.5T까지 됩니다. 찍으셔도 됩니다.",
			"자석이 회전형이라 빼지 않고 찍어도 됩니다. 외부 장치만 꼭 빼 주세요.",
			"머리에 압박 붕대만 감고 1.5T로 찍으세요. 아플 수 있다고 미리 말씀해 주시고요.",
			"모델 확인했습니다. 3T까지 가능한 신형이에요. 촬영 가능합니다."],
		"no": ["이 모델은 내부 자석을 먼저 빼야 합니다. 오늘은 안 됩니다.", "촬영이 금지된 모델입니다.",
			"수술한 지 얼마 안 돼서 자석이 빠질 위험이 있어요. 안 됩니다.", "3T 장비면 이 모델은 안 됩니다. 1.5T 있는 병원으로 보내 주세요.",
			"양쪽 다 이식한 분이라 오늘 장비 조건으로는 안 됩니다."]},
	"dbs": {"ok": ["전신 촬영 되는 구성이고 저항값도 정상입니다. 찍으셔도 됩니다.",
			"자극 끄고 전압 0으로 맞췄습니다. 찍으셔도 됩니다.",
			"양쪽 리드, 연장선 다 조건부 맞습니다. 촬영 가능합니다.",
			"환자분 떨림이 다시 올 수 있으니 빨리 끝내 주세요. 촬영은 가능합니다."],
		"no": ["저항값이 비정상으로 나옵니다. 촬영 안 됩니다.", "조건이 확인 안 되는 구성입니다. 촬영 안 됩니다.",
			"연장선이 끊어진 것 같습니다. 열 날 수 있어요. 안 됩니다.", "본체를 가슴이 아니라 배에 넣으신 분이네요. 조건 밖입니다.",
			"머리 전용 촬영만 되는 모델인데 오늘 검사 부위가 아니네요. [머리 말고]"]},
	"scs": {"ok": ["MRI 모드로 바꿨습니다. 찍으셔도 됩니다.",
			"충전 꽉 찼고 리드 위치도 조건 안입니다. 촬영 가능해요.",
			"전신 가능한 신형 모델입니다. 리모컨은 밖에 두고 들어가세요.",
			"임피던스 정상, MRI 모드 확인 완료입니다."],
		"no": ["리드 위치가 조건 밖입니다. 촬영 안 됩니다.", "MRI 모드가 없는 구형 모델입니다.",
			"충전이 다 떨어져서 모드 전환이 안 됩니다. 충전하고 다시 오세요.", "시험용 임시 리드가 꽂혀 있는 상태예요. 안 됩니다.",
			"이 구성은 머리 촬영만 됩니다. 오늘 부위는 안 됩니다. [머리 말고]"]},
	"vns": {"ok": ["출력을 0으로 맞췄습니다. 찍으셔도 됩니다.",
			"송수신 코일 말고 일반 코일로 찍으시면 됩니다. 촬영 가능합니다.",
			"자석 대고 기능 멈췄습니다. 끝나면 다시 켜 드릴게요.",
			"목 쪽 리드 상태 정상입니다. 촬영 가능해요."],
		"no": ["이 모델은 오늘 검사 부위가 금지 구역입니다.", "리드 위치 기록이 없어서 조건 확인이 안 됩니다.",
			"리드가 끊어졌다는 기록이 있네요. 안 됩니다.", "출력 설정을 바꿀 담당자가 오늘 없습니다. 다음에 오세요."]},
	"pump": {"ok": ["촬영 가능합니다. 끝나면 펌프 점검만 잡아 주세요.",
			"자석 때문에 펌프가 잠깐 멈출 수 있는데 바로 다시 돌아요. 촬영 가능합니다.",
			"약 남은 양 충분하고 조건부 모델 맞습니다. 찍으세요.",
			"촬영 끝나고 20분 안에 회전자 다시 도는지만 확인해 주세요."],
		"no": ["촬영이 금지된 모델입니다.", "약이 가득 찬 상태라 오늘은 안 됩니다.",
			"펌프 점검 날짜가 지났어요. 점검 먼저 받으셔야 합니다.", "이 모델은 시술 직후라 안정될 때까지 안 됩니다."]},
	"shunt": {"ok": ["촬영 가능합니다. 끝나고 밸브 압력만 다시 확인하면 됩니다.",
			"자석에 설정이 안 바뀌는 신형 프로그래밍 밸브입니다. 그냥 찍으셔도 됩니다.",
			"압력 설정 확인했어요. 촬영 끝나면 신경외과에서 재설정만 받으세요.",
			"3T까지 되는 밸브입니다. 촬영 가능합니다."],
		"no": ["자석에 설정이 바뀌는 구형 밸브입니다. 재설정 장비가 없으면 안 됩니다.",
			"재설정해 줄 담당자가 오늘 없어요. 찍으면 안 됩니다.", "밸브 모델 기록이 안 맞습니다. 확인될 때까지 안 됩니다."]},
}
## 콜이 필요 없는 환자에게 걸었을 때 (상황별, 2026-12-10)
## 환복 버티기 (2026-12-12 사용자: "방사선사모드에서만 나오는 뚱뚱한 환자는 검사복 환복을 한번 버텨줘. \"부끄럽단 말야~\" 하면서")
## 가장 큰 체형인 61번 박태식(2026-12-20 까지는 방사선사 모드 전용이었음) (누구인지는 Claude 가 체형으로 고름). 첫 환복 시도는 말풍선만, 두 번째에 갈아입음.
const SHY_CHARS := ["61"]
const SHY_LINE := "부끄럽단 말야~"

## 귀여운 버릇 (2026-12-13 사용자: 트레일러의 꼬마 점프처럼 귀여운 연출을 몇 명에게만, 가끔).
## 판정·시간·급여와 상관없는 몸짓일 뿐이고, 화면을 누르면 바로 멈춤. 그림을 새로 그리지 않고 움직임만으로 만듦.
## 누가 무슨 버릇인지는 Claude 가 인물 설정을 보고 고른 제안 (사용자 확인 전).
##   hop 깡충깡충 / tiptoe 까치발로 기웃 / sway 흥얼흥얼 좌우로 / bow 꾸벅 인사 / doze 꾸벅꾸벅 졸다 화들짝 / jog 제자리 뛰기
const QUIRKS := {"15": "hop", "33": "hop", "14": "tiptoe", "79": "sway", "21": "sway", "60": "bow", "29": "bow",
	"65": "doze", "83": "doze", "27": "jog"}
const QUIRK_KINDS := ["hop", "tiptoe", "sway", "bow", "doze", "jog"]
const QUIRK_CHANCE := 0.6               # 그 캐릭터가 왔을 때 이번 방문에 버릇이 나올 확률 ("가끔")
const QUIRK_FIRST := [1.6, 3.2]         # 들어와서 처음 버릇이 나오기까지 (초)
const QUIRK_GAP := [8.0, 14.0]          # 그 뒤로 다시 나오는 간격 (초)


## 이 캐릭터의 버릇 종류 ("" = 없음). char_tag 는 "15_장다온_8" 같은 폴더 이름
static func quirk_of(char_tag: String) -> String:
	return str(QUIRKS.get(char_tag.get_slice("_", 0), ""))


## 이상한 캐릭터가 오는 날: 근무일 D6~D8 = 2월 8·9·10일 (2026-12-20 근무 20일. 그 전: 6·8·9일차). 날마다 40%, 마지막 날엔 반드시
const WEIRD_DAYS := [8, 9, 10]
const WEIRD_DAY_CHANCE := 0.4


## 쓸데없는 전화 (2026-12-12 사용자: "22일~24일 사이에는 쓸데없는 전화가 가끔 와서 꺼야하는 이벤트… 하루에 한번 이상… 애인인 곽소년한테서도 가끔")
## 출근 모드 22~24일에만. 근무 중 폰이 울리며 올라오고, 폰을 눌러 끊을 때까지 촬영 버튼이 잠김. 하루 1번은 꼭, 많으면 JUNK_CALL_MAX 번.
## 횟수·확률·발신자·문자 문장은 Claude 판단.
const JUNK_CALL_DAYS := [16, 18]        # 첫날, 마지막 날 = 근무일 D12~D14, 2월 16~18일 화~목 (2026-12-20 사용자 "쓸데없는 전화가 너무 많아 … 16일 17일 18일만. 19일 없애". 그 전: 16~19일)
const JUNK_CALL_MAX := 3
const JUNK_CALL_MORE := 0.5             # 한 번 온 뒤 또 올 확률
const JUNK_LOVER_CHANCE := 0.3          # 전화가 애인(곽소년)일 확률
const JUNK_LOVER := "곽소년"
const JUNK_CALLERS := ["저금리 대출 상담", "여론 조사", "인터넷 가입 권유", "보험 가입 안내", "중고차 딜러", "분양 사무소", "헬스장 재등록 안내",
	"카드사 이벤트", "모르는 번호", "국제 전화", "동창 (10년 만)", "택배 (잘못 건 전화)", "휴대폰 교체 권유", "정수기 렌탈"]
## 끊고 나면 곽소년이 보내는 문자
const JUNK_LOVER_TEXTS := ["일하는 중이지? 미안! 이따 통화해.", "퇴근하고 떡볶이 먹자!", "끊는 속도 보니 바쁘구나. 화이팅!", "오늘 저녁은 내가 살게.",
	"금속 조심해! 나도 조심할게.", "목소리 듣고 싶었는데. 이따 봐!", "점심은 먹었어? 굶지 말고.", "주말에 어디 갈지 생각해 놔!"]
## 벨이 계속 울리면 환자가 하는 말
const JUNK_NAG_LINES := ["전화 온 것 같은데요?", "안 받으세요?", "벨 소리가 좀 시끄럽네요.", "저… 전화부터 받으셔도 돼요.", "누구 전화예요?", "진동 소리에 놀랐어요."]


static func junk_call_day(day: int) -> bool:
	return day >= int(JUNK_CALL_DAYS[0]) and day <= int(JUNK_CALL_DAYS[1])


static func junk_caller() -> Dictionary:
	if randf() < JUNK_LOVER_CHANCE:
		return {"who": JUNK_LOVER, "lover": true, "after": str(JUNK_LOVER_TEXTS[randi() % JUNK_LOVER_TEXTS.size()])}
	return {"who": str(JUNK_CALLERS[randi() % JUNK_CALLERS.size()]), "lover": false, "after": ""}


## 보드판 포스트잇 (2026-12-14 사용자: "포스트잇 보드판 가리게… 13일차부터 16일차까지만 쓸데없는 전화랑 같은 확률로",
## "자연스러워야 하니까, 촬영 이후나 출근 때에만 붙도록. 이관 이후에는 안나오게")
## 출근 모드 15~18일(달력 일차, 월~목)에만. 누가 붙여 둔 쪽지가 차트 일부를 가리고, 눌러서 떼면 끝. 돈·패널티·콤보와 무관.
## 하루 1번은 꼭, 50%씩 더 붙어 최대 3번 (쓸데없는 전화와 같은 확률). 출근하자마자 붙어 있을 확률·문장은 Claude 판단.
const NOTE_DAYS := [11, 15]             # 첫날, 마지막 날 = 근무일 D9~D11, 2월 11·12·15일 (13·14일은 주말. 2026-12-20 근무 20일. 그 전: 10~12일차)
const NOTE_MAX := 3
const NOTE_MORE := 0.5                  # 한 장 붙은 뒤 또 붙을 확률
const NOTE_AT_START := 0.35             # 첫 쪽지가 출근 때 이미 붙어 있을 확률 (아니면 촬영을 마치고 돌아왔을 때)
## 쪽지 문장: 한 줄 9자 안쪽, 4줄까지 (selftest 가 쪽지 폭에 맞는지 검사)
const NOTE_TEXTS := ["오늘 회식 X\n(실적 미달)", "돋보기 빌려 감\n-옆방", "실적표 오늘 마감\n-원장실",
	"커피 머신 고장\n실적으로\n각성할 것\n-총무팀", "옆방 신입\n자격증은\nAI가 땄대\n쉿!", "점심시간\n10분 단축\n-경영지원팀",
	"휠체어 1대\n실종\n보신 분?", "어제 터진 방\n청소비는\n월급에서\n-시설팀", "웃으면\n실적 오름\n(근거 없음)",
	"이 쪽지 떼는\n시간도\n근무 시간\n-원장실", "냉장고 푸딩\n먹은 사람\n자수하세요", "다음 인사고과\n표정도 봄",
	"산소통 빌려 감\n금방 줄게\n-옆방", "주차장 3층\n흰색 차\n빼 주세요", "야근 수당은\n마음으로\n지급합니다",
	"자격증 진짜인\n분 원장실로\n(신기해서)", "AI 판독기\n점검 중\n오늘은 눈으로", "방사선사 구함\n자격 무관\n실적 필수",
	"엘리베이터\n고장\n환자도 계단", "생일 축하해요\n케이크는\n실적순", "어제 그 환자\n금니였대요",
	"탕비실 믹스\n1인 1개\n-총무팀", "금속 조심!\n(나는 못 함)\n-옆방", "퇴근 5분 전\n환자 받지 마\n(농담)"]


static func note_day(day: int) -> bool:
	return day >= int(NOTE_DAYS[0]) and day <= int(NOTE_DAYS[1])


## 반려동물 마이크로칩 (2026-12-12 사용자: "반려견만 마이크로칩 과거력 때문에 이관하거나 장비회사 부르는")
## 101번(강아지 수인)만. 칩은 배터리 없는 수동 RFID(ISO 11784/11785, 134.2kHz)라 MRI 뒤에도 그대로 읽히고 몸도 다치지 않지만,
## 칩 주변은 영상이 넓게 지워져 판독이 안 됨 → 장비회사 콜: 칩 옆(경추) 검사면 불가(이관), 떨어진 부위면 가능(촬영).
## 근거: Saito 2010 J Vet Med Sci(1.5T, 경흉부 칩 주변 척수까지 판독 불가·조직 손상은 미미), Haifley·Hecht 2012 JAVMA(53마리 MRI 뒤 전부 정상 판독).
const MICROCHIP_CHARS := ["101"]
const MICROCHIP := {"id": "microchip", "name": "동물등록 마이크로칩", "anchor": "back_upper", "age": [0, 2],      # 강아지 때 등록 (101번이 18살로 바뀌며 조정, 2026-12-12)
	"line": "%d년 동물등록 내장형 마이크로칩 삽입 (어깨뼈 사이)", "model": "FDX-B 134.2kHz"}
const MICROCHIP_NEAR := ["neck"]        # 칩 바로 옆이라 영상이 지워지는 검사 부위 (경추)
const MICROCHIP_WHY := "장비회사 확인: 칩 옆 영상 판독 불가"
const MICROCHIP_LINES := {
	"ok": ["등록번호 조회됩니다. 배터리 없는 수동 칩이라 촬영 가능합니다.",
		"칩은 어깨뼈 사이에 있고 오늘 부위랑 떨어져 있어요. 찍으셔도 됩니다.",
		"ISO 규격 칩 맞습니다. MRI 뒤에도 번호는 그대로 읽혀요. 촬영 가능합니다.",
		"조건부 제품이고 오늘 부위는 칩에서 멉니다. 촬영 가능합니다.",
		"칩 자체는 문제없습니다. 끝나고 리더기로 번호만 한 번 읽어 보세요."],
	"no": ["칩이 어깨뼈 사이에 있어요. 경추는 칩 주변이 까맣게 지워져서 판독이 안 됩니다.",
		"촬영은 버텨도 영상이 안 나옵니다. 칩 바로 옆 부위라 진료과와 상의하세요.",
		"오늘 부위가 하필 칩 옆이네요. 영상이 찌그러져서 못 씁니다.",
		"경추면 칩 그림자에 척수까지 가려집니다. 다른 검사로 돌리셔야 해요."],
}

const VENDOR_NONE_LINES := {
	"none": ["저희 쪽에 확인할 기기가 없는데요?", "그건 저희 제품이 아닙니다.", "등록된 기기가 없습니다. 카드를 다시 봐 주세요.",
		"환자분 성함으로 조회되는 기기가 없어요.", "선생님, 이 환자분 몸에 저희 기기 없는데요…", "바쁜데 장난 전화는 좀…"],
	"unsafe": ["카드에 MR Unsafe 라고 쓰여 있잖아요. 저희가 해 드릴 게 없습니다.", "그 모델은 단종된 구형이에요. 촬영 자체가 금지입니다.",
		"구형 모델이라 MRI 모드가 아예 없어요. 카드 다시 보세요."],
	"leads": ["본체 없이 리드만 남은 분이네요. 저희가 설정할 게 없습니다.", "등록된 본체가 없어요. 남은 선은 저희 소관이 아닙니다.",
		"제거 수술 기록만 있네요. 남은 리드는 저희가 확인 못 해요."],
	# 수동 이식물(관절·스텐트·정맥 포트 등): %s = 그 이식물 이름. 카드 유무에 따라 다른 말 (2026-12-10 사용자: 정맥 포트에 엉뚱한 대답)
	"passive": ["%s 말씀이시죠? 전원 없는 이식물이라 저희 담당이 아닙니다. 카드 보고 판단하세요.", "%s 말씀이세요? 그건 전기 기기가 아니에요. 카드에 적힌 조건대로 하시면 됩니다.",
		"전원도 없는 %s인데 저희한테 물으시면…", "카드에 촬영 조건 다 적혀 있을 텐데요?"],
	"passive_nocard": ["%s 말씀이시죠? 전원 없는 이식물이라 저희 담당이 아닙니다.", "카드가 없으면 저희도 확인해 드릴 방법이 없어요. 진료과에 물어보세요.",
		"저희 기기가 아니라서요. 카드 없는 이식물은 진료과 판단입니다."],
	"passive_ortho": ["%s 말씀이세요? 그건 정형외과 쪽 카드 보시면 됩니다."],
	"foreign": ["몸에 박힌 쇳조각은 저희 제품이 아닌데요…", "그건 기기가 아니라 금속 파편 같은데요. 저희 담당 아닙니다.",
		"저희는 이식 기기 회사입니다. 파편은 진료과에 물어보세요."],
}

## 주말 한 줄 (2026-12-11 사용자: 주말엔 짧은 휴식 장면이나 한 줄 자막. 문장은 Claude 작성)
const WEEKEND_LINES := {
	"토": ["알람 없이 푹 잤다.", "밀린 빨래를 돌렸다.", "하루 종일 이불 밖으로 나가지 않았다.", "숙소 앞 편의점까지가 이번 주 여행이었다.",
		"라면을 끓였다. 계란도 넣었다. 사치다.", "창밖으로 지나가는 구급차 소리에 괜히 놀랐다."],
	"일": ["내일이 월요일이라는 게 믿기지 않는다.", "엄마한테 전화했다. 잘 지낸다고 했다.", "MRI 안전 수칙을 한 번 더 읽어 봤다.",
		"저녁이 되자 다시 출근 생각이 났다.", "통장을 열어 봤다가 조용히 닫았다.", "주머니에 실핀이 하나 있었다. 직업병이다."],
	"worry": ["징계 생각에 잠을 설쳤다.", "원장실 문이 꿈에 나왔다."],
	"broke": ["통장 잔고를 몇 번이고 다시 봤다. 숫자는 그대로였다."],
}


## 콜이 필요 없는 환자에게 장비회사가 하는 말 (상황 + 그 환자의 수동 이식물 이름에 맞춰)
static func vendor_none_line(p: Dictionary) -> String:
	var ctx := str(p.get("vendor_ctx", "none"))
	var pool: Array = []
	if p.get("bighead", false):
		# 108번: 머리 코일이 맞는지는 장비회사가 알려 줌
		pool = BIGHEAD_VENDOR_LINES["no" if p.get("coil_no", false) else "ok"]
		return str(pool[randi() % pool.size()])
	if ctx == "passive":
		var dev := str(p.get("vendor_dev", "이식물"))
		if p.get("vendor_card", false):
			pool = VENDOR_NONE_LINES["passive"].duplicate()
			if str(p.get("vendor_dev_id", "")) in ["hip", "knee", "spine", "plate"]:
				pool += VENDOR_NONE_LINES["passive_ortho"]
		else:
			pool = VENDOR_NONE_LINES["passive_nocard"].duplicate()
		var line: String = pool[randi() % pool.size()]
		return line % dev if "%s" in line else line
	pool = VENDOR_NONE_LINES.get(ctx, VENDOR_NONE_LINES["none"])
	return str(pool[randi() % pool.size()])


## 돋보기 전용 물건(긴 수염·머리카락에 덮인 자리: 46번 목, 105번)이 나오기 시작하는 단계. 숨은 금속과 같이 3일차부터 (Claude 판단)
const LENS_ONLY_STAGE := 1
const DENTURE_MIN_AGE := 50
const DENTURE_CHANCE := 0.3
const DENTURE_STAGE := 1      # 3일차부터 (2026-12-10 사용자: 1일차부터 나오던 것 수정)


## 검사복 속 겹쳐 입기 확률 (확정: 7~11일차 사이 시작 / 수치는 제안)
static func layered_chance(day: int) -> float:
	if day < 7:
		return 0.0
	var t := {7: 0.10, 8: 0.15, 9: 0.20, 10: 0.28}
	return t.get(day, 0.35)


# ------------------------------------------------------------------ 몸 부위

## 아이템이 붙는 자리 -> 파괴 부위
const ANCHOR_PART := {
	"head_top": "scalp", "hair_back": "scalp", "hair_side_r": "scalp", "hair_side_l": "scalp",
	"ear_r": "ear", "ear_l": "ear", "ear_back_r": "ear", "ear_back_l": "ear",
	"brow": "face", "nose": "face", "eyes": "eye", "face": "face", "lip": "mouth",
	"neck": "neck", "chest": "chest", "belly": "belly", "back_upper": "back",
	"arm_upper_r": "arm", "arm_upper_l": "arm", "forearm_r": "arm", "forearm_l": "arm",
	"wrist_r": "hand", "wrist_l": "hand", "hand_r": "hand", "hand_l": "hand",
	"hip_r": "thigh", "hip_l": "thigh", "ankle_r": "foot", "ankle_l": "foot",
	"calf_r": "leg", "calf_l": "leg", "neck_side_r": "neck", "neck_side_l": "neck",
	"thigh": "thigh", "knee": "leg", "head": "head", "spine": "back", "body": "body", "arm_stump": "arm", "cane": "hand", "collar": "neck",
}

## 의수 (2026-12-10 사용자): 한쪽 팔이 없는 캐릭터만, 50% 넘는 확률로 끼고 옴. 반대 팔을 좌우로 뒤집은 모양 + 금속 이음새.
## 누르면 다른 물건처럼 빠짐. 근전동 의수라 금속·전자 부품이 있어 빼고 찍어야 함. 확률 0.55 는 Claude 판단.
const PROSTHESIS := {"id": "prosthesis", "name": "의수", "stage": 0, "layer": "outer", "anchors": ["arm_stump"],
	"destroy": "explode", "action": "remove"}
const PROSTHESIS_CHANCE := 0.55

## 지팡이 (2026-12-10 사용자, 86번): 지팡이 그림이 있는 캐릭터만. 일반 지팡이는 강철·알루미늄이라 검사실 안으로 들이면 안 됨
## (MR 안전 지팡이·휠체어로 바꿔 드림). 누르면 지팡이를 치우고 지팡이 없는 그림으로 바뀜. 확률 0.8 은 Claude 판단.
const CANE := {"id": "cane", "name": "지팡이", "stage": 0, "layer": "outer", "anchors": ["cane"],
	"destroy": "projectile", "action": "remove"}
const CANE_CHANCE := 0.8

## 금속 버클 목걸이 (2026-12-12 사용자, 101번 강아지 수인 한마루, 방사선사 모드 전용): 가죽 띠라 앞에서는 금속이 안 보이고, 뒤로 돌려야 버클이 보임.
## 누르면 빠지고 목걸이 없는 그림으로 바뀜 (tools/collar.py). 가끔은 안 하고 옴. 이름·확률 0.8 은 Claude 판단.
const COLLAR := {"id": "collar", "name": "금속 버클 목걸이", "stage": 0, "layer": "outer", "anchors": ["collar"],
	"destroy": "projectile", "action": "remove"}
const COLLAR_CHANCE := 0.8

const PART_NAME := {
	"scalp": "두피", "ear": "귀", "face": "얼굴", "eye": "눈", "mouth": "입", "neck": "목",
	"chest": "가슴", "belly": "배", "back": "등", "arm": "팔", "hand": "손", "thigh": "허벅지",
	"foot": "발", "leg": "다리", "head": "머리", "body": "전신",
}

# ------------------------------------------------------------------ 몸 밖 물건 (치울 것)
# layer: outer = 그냥 보임, under = 검사복 안(돋보기 필요)
# action: remove(빼기) / peel(떼기) / cool(찬 물수건)
# destroy: projectile / explode / burn
# shape: watch band ring chain pendant stud hoop glasses headband clip pin device patch disc tattoo phone lashes
# male_rate: 남성 환자에게는 이 확률로만 통과 / female_boost: 여성 환자에게는 뽑힐 몫이 이만큼 배 (2026-12-10 사용자: 헤어집게·속눈썹은 여성에게 자주, 남성에게 드물게)
# min_age: 이 나이부터만 나옴 (어린이에게 문신·니코틴 패치·피어싱이 붙지 않도록. Claude 판단, 사용자 확인 전)
const ITEMS := [
	{"id": "watch", "name": "손목시계", "stage": 0, "layer": "outer", "anchors": ["wrist_r", "wrist_l"], "shape": "watch", "color": "#c9ced3", "destroy": "projectile", "action": "remove"},
	{"id": "smartwatch", "name": "스마트워치", "stage": 0, "layer": "outer", "anchors": ["wrist_l", "wrist_r"], "shape": "watch", "color": "#2b2f36", "destroy": "explode", "action": "remove"},
	{"id": "bracelet", "name": "금속 팔찌", "stage": 0, "layer": "outer", "anchors": ["wrist_r", "wrist_l"], "shape": "band", "color": "#e0b84a", "destroy": "projectile", "action": "remove"},
	{"id": "rosary", "name": "묵주 팔찌", "stage": 0, "layer": "outer", "anchors": ["wrist_r", "wrist_l"], "shape": "band", "color": "#9aa3ad", "destroy": "projectile", "action": "remove"},
	{"id": "medalert", "name": "의료 경고 팔찌", "stage": 0, "layer": "outer", "anchors": ["wrist_l", "wrist_r"], "shape": "band", "color": "#d6dde2", "destroy": "projectile", "action": "remove"},
	{"id": "ring", "name": "반지", "stage": 0, "layer": "outer", "anchors": ["hand_r", "hand_l"], "shape": "ring", "color": "#e8c35a", "destroy": "projectile", "action": "remove"},
	{"id": "couplering", "min_age": 15, "name": "커플링", "stage": 0, "layer": "outer", "anchors": ["hand_l", "hand_r"], "shape": "ring", "color": "#d9dee3", "destroy": "projectile", "action": "remove"},
	{"id": "necklace", "name": "목걸이", "stage": 0, "layer": "outer", "anchors": ["neck"], "shape": "chain", "color": "#e3bf4f", "destroy": "projectile", "action": "remove"},
	{"id": "cross", "name": "십자가 목걸이", "stage": 0, "layer": "outer", "anchors": ["neck"], "shape": "pendant", "color": "#cfd5da", "destroy": "projectile", "action": "remove"},
	{"id": "earring", "min_age": 13, "name": "귀걸이", "stage": 0, "layer": "outer", "anchors": ["ear_r", "ear_l"], "shape": "hoop", "color": "#e8c35a", "destroy": "projectile", "action": "remove"},
	{"id": "earcuff", "min_age": 13, "name": "이어커프", "stage": 0, "layer": "outer", "anchors": ["ear_l", "ear_r"], "shape": "stud", "color": "#d9dee3", "destroy": "projectile", "action": "remove"},
	## 2026-12-10 사용자: 목 초커, 디자인 다른 안경 3종, 헤어핀 1종 추가
	{"id": "glasses_round", "name": "둥근 금테 안경", "stage": 0, "layer": "outer", "anchors": ["face"], "shape": "glasses", "color": "#e0b84a", "destroy": "projectile", "action": "remove"},
	{"id": "glasses_horn", "name": "뿔테 안경", "stage": 0, "layer": "outer", "anchors": ["face"], "shape": "glasses", "color": "#2b2f36", "destroy": "projectile", "action": "remove"},
	{"id": "glasses_aviator", "name": "보잉 선글라스", "stage": 0, "layer": "outer", "anchors": ["face"], "shape": "glasses", "color": "#c9a24a", "destroy": "projectile", "action": "remove"},
	{"id": "choker", "min_age": 13, "male_rate": 0.12, "female_boost": 2, "name": "금속 장식 초커", "stage": 0, "layer": "outer", "anchors": ["neck"], "shape": "chain", "color": "#2a2b33", "destroy": "projectile", "action": "remove"},
	{"id": "pearlpin", "male_rate": 0.12, "female_boost": 2, "name": "진주 헤어핀", "stage": 1, "layer": "outer", "anchors": ["hair_side_r", "hair_side_l"], "shape": "pin", "color": "#e8c35a", "destroy": "projectile", "action": "remove"},
	{"id": "glasses", "name": "금속테 안경", "stage": 0, "layer": "outer", "anchors": ["face"], "shape": "glasses", "color": "#8c949c", "destroy": "projectile", "action": "remove"},
	{"id": "headband", "name": "금속 머리띠", "stage": 0, "layer": "outer", "anchors": ["head_top"], "shape": "headband", "color": "#b8bec4", "destroy": "projectile", "action": "remove"},
	{"id": "hairclaw", "male_rate": 0.12, "female_boost": 2, "name": "헤어집게", "stage": 0, "layer": "outer", "anchors": ["hair_back"], "shape": "clip", "color": "#7b6a5a", "destroy": "projectile", "action": "remove"},
	{"id": "anklet", "min_age": 13, "name": "발찌", "stage": 0, "layer": "outer", "anchors": ["ankle_r", "ankle_l"], "shape": "band", "color": "#e3bf4f", "destroy": "projectile", "action": "remove"},
	## 디자인 추가 (2026-12-10 사용자: "발찌같은 악세서리 디자인 종류도 몇개 늘려줘"). 그림·이름은 Claude
	{"id": "anklet_charm", "min_age": 13, "name": "하트 참 은 발찌", "stage": 0, "layer": "outer", "anchors": ["ankle_r", "ankle_l"], "shape": "band", "color": "#cfd5da", "destroy": "projectile", "action": "remove", "male_rate": 0.25, "female_boost": 2},
	{"id": "anklet_double", "min_age": 13, "name": "두 줄 금 발찌", "stage": 0, "layer": "outer", "anchors": ["ankle_l", "ankle_r"], "shape": "band", "color": "#e3bf4f", "destroy": "projectile", "action": "remove"},
	{"id": "bangle", "name": "금속 뱅글", "stage": 0, "layer": "outer", "anchors": ["wrist_l", "wrist_r"], "shape": "band", "color": "#e0b84a", "destroy": "projectile", "action": "remove"},
	{"id": "magbracelet", "min_age": 15, "name": "자석 건강 팔찌", "stage": 0, "layer": "outer", "anchors": ["wrist_r", "wrist_l"], "shape": "band", "color": "#3c3f4a", "destroy": "projectile", "action": "remove"},
	{"id": "earring_drop", "min_age": 13, "name": "드롭 귀걸이", "stage": 0, "layer": "outer", "anchors": ["ear_l", "ear_r"], "shape": "stud", "color": "#42c4ba", "destroy": "projectile", "action": "remove", "male_rate": 0.25, "female_boost": 2},
	# 크고 화려한 귀걸이 2종 (2026-12-12 사용자 "예쁘고 큰걸로", 디자인·이름은 Claude)
	{"id": "earring_chandelier", "min_age": 13, "name": "샹들리에 귀걸이", "stage": 0, "layer": "outer", "anchors": ["ear_l", "ear_r"], "shape": "stud", "color": "#eec054", "destroy": "projectile", "action": "remove", "male_rate": 0.12, "female_boost": 2},
	{"id": "earring_heart", "min_age": 13, "name": "큰 하트 귀걸이", "stage": 0, "layer": "outer", "anchors": ["ear_r", "ear_l"], "shape": "stud", "color": "#f69eb4", "destroy": "projectile", "action": "remove", "male_rate": 0.12, "female_boost": 2},
	{"id": "bobbypin", "name": "실핀", "stage": 1, "layer": "outer", "anchors": ["hair_side_r", "hair_side_l", "hair_back"], "shape": "pin", "color": "#3a3330", "destroy": "projectile", "action": "remove"},
	{"id": "snapclip", "name": "똑딱핀", "stage": 1, "layer": "outer", "anchors": ["hair_side_l", "hair_side_r"], "shape": "pin", "color": "#e07a8a", "destroy": "projectile", "action": "remove"},
	{"id": "nosepierce", "min_age": 15, "name": "코 피어싱", "stage": 1, "layer": "outer", "anchors": ["nose"], "shape": "stud", "color": "#dfe4e8", "destroy": "projectile", "action": "remove"},
	{"id": "browpierce", "min_age": 15, "name": "눈썹 피어싱", "stage": 1, "layer": "outer", "anchors": ["brow"], "shape": "stud", "color": "#dfe4e8", "destroy": "projectile", "action": "remove"},
	{"id": "lippierce", "min_age": 15, "name": "입술 피어싱", "stage": 1, "layer": "outer", "anchors": ["lip"], "shape": "stud", "color": "#dfe4e8", "destroy": "projectile", "action": "remove"},
	{"id": "cartilage", "min_age": 15, "name": "연골 피어싱", "stage": 1, "layer": "outer", "anchors": ["ear_r", "ear_l"], "shape": "stud", "color": "#c7ccd1", "destroy": "projectile", "action": "remove"},
	{"id": "hearingaid", "name": "보청기", "stage": 1, "layer": "outer", "anchors": ["ear_back_r", "ear_back_l"], "shape": "device", "color": "#d8c3a5", "destroy": "explode", "action": "remove"},
	{"id": "magnail", "min_age": 13, "name": "마그네틱 네일", "stage": 1, "layer": "outer", "anchors": ["hand_r", "hand_l"], "shape": "stud", "color": "#7a5ccf", "destroy": "projectile", "action": "remove"},
	{"id": "pocketphone", "name": "검사복 주머니 속 휴대폰", "stage": 1, "layer": "outer", "anchors": ["hip_r", "hip_l"], "shape": "phone", "color": "#22262b", "destroy": "explode", "action": "remove", "gown_only": true},
	{"id": "navelpierce", "min_age": 15, "name": "배꼽 피어싱", "stage": 1, "layer": "under", "anchors": ["belly"], "shape": "stud", "color": "#dfe4e8", "destroy": "projectile", "action": "remove"},
	{"id": "nicotine", "min_age": 19, "name": "니코틴 패치", "stage": 2, "layer": "under", "anchors": ["arm_upper_r", "arm_upper_l"], "shape": "patch", "color": "#e6d2b5", "destroy": "burn", "action": "peel"},
	{"id": "fentanyl", "min_age": 19, "name": "진통제(펜타닐) 패치", "stage": 2, "layer": "under", "anchors": ["back_upper"], "shape": "patch", "color": "#eadfcf", "destroy": "burn", "action": "peel"},
	{"id": "motion", "name": "멀미 패치", "stage": 2, "layer": "outer", "anchors": ["ear_back_r", "ear_back_l"], "shape": "disc", "color": "#efe4d2", "destroy": "burn", "action": "peel"},
	{"id": "cgm", "name": "연속혈당측정기", "stage": 2, "layer": "under", "anchors": ["arm_upper_l", "arm_upper_r"], "shape": "disc", "color": "#f2f4f5", "destroy": "burn", "action": "peel"},
	{"id": "insulinpump", "name": "인슐린 펌프", "stage": 2, "layer": "under", "anchors": ["belly"], "shape": "device", "color": "#5a6470", "destroy": "explode", "action": "peel"},
	{"id": "ecgpad", "name": "심전도 패드", "stage": 2, "layer": "under", "anchors": ["chest"], "shape": "disc", "color": "#f4f6f7", "destroy": "burn", "action": "peel"},
	{"id": "maglash", "min_age": 15, "male_rate": 0.12, "female_boost": 2, "name": "자석 속눈썹", "stage": 2, "layer": "outer", "anchors": ["eyes"], "shape": "lashes", "color": "#141414", "destroy": "projectile", "action": "remove"},
	{"id": "magtherapy", "min_age": 15, "name": "자석 치료 패치", "stage": 2, "layer": "under", "anchors": ["back_upper"], "shape": "disc", "color": "#c0444a", "destroy": "burn", "action": "peel"},
	{"id": "tattoo_arm", "min_age": 19, "name": "팔의 대형 검은 문신", "stage": 2, "layer": "outer", "anchors": ["forearm_r", "forearm_l"], "shape": "tattoo", "color": "#25303a", "destroy": "burn", "action": "cool"},
	{"id": "tattoo_back", "min_age": 19, "name": "등의 대형 검은 문신", "stage": 2, "layer": "under", "anchors": ["back_upper"], "shape": "tattoo", "color": "#25303a", "destroy": "burn", "action": "cool"},
	## 문신 4종 추가 (2026-12-10 사용자: "문신 종류를 4개 더"). 짙은 검정·빨강 잉크의 산화철 안료가 열을 받는 위험
	## 물건으로 나오는 문신은 전부 "크고 짙은" 것만. 그림에 원래 그려진 작은 문신은 조치 대상이 아님 (2026-12-10 사용자)
	{"id": "tattoo_tribal", "min_age": 19, "name": "위팔의 짙은 트라이벌 문신", "stage": 2, "layer": "outer", "anchors": ["arm_upper_r", "arm_upper_l"], "shape": "tattoo", "color": "#25303a", "destroy": "burn", "action": "cool"},
	{"id": "tattoo_swallow", "min_age": 19, "name": "가슴의 짙은 제비 문신", "stage": 2, "layer": "under", "anchors": ["chest"], "shape": "tattoo", "color": "#25303a", "destroy": "burn", "action": "cool"},
	{"id": "tattoo_snake", "min_age": 19, "name": "종아리의 짙은 뱀 문신", "stage": 2, "layer": "outer", "anchors": ["calf_r", "calf_l"], "shape": "tattoo", "color": "#28523e", "destroy": "burn", "action": "cool"},
	{"id": "tattoo_rose", "min_age": 19, "name": "목의 진한 빨간 장미 문신", "stage": 2, "layer": "outer", "anchors": ["neck_side_r", "neck_side_l"], "shape": "tattoo", "color": "#a82632", "destroy": "burn", "action": "cool"},
	## 문신 4종 더 (2026-12-28 사용자: "문신 종류랑 디자인도 조금 더 개선 + 추가"). 도안·이름·자리는 Claude 가 정함.
	## 정강이 단검은 앞에서만(뱀은 뒤에서만) 보이고, 나비(허리)·하트(허벅지)·연꽃(가슴)은 검사복 속이라 돋보기로 찾음
	{"id": "tattoo_dagger", "min_age": 19, "name": "정강이의 짙은 단검 문신", "stage": 2, "layer": "outer", "anchors": ["calf_r", "calf_l"], "shape": "tattoo", "color": "#25303a", "destroy": "burn", "action": "cool"},
	{"id": "tattoo_butterfly", "min_age": 19, "name": "허리의 짙은 나비 문신", "stage": 2, "layer": "under", "anchors": ["spine"], "shape": "tattoo", "color": "#25303a", "destroy": "burn", "action": "cool"},
	{"id": "tattoo_heart", "min_age": 19, "name": "허벅지의 진한 빨간 하트 문신", "stage": 2, "layer": "under", "anchors": ["thigh"], "shape": "tattoo", "color": "#a82632", "destroy": "burn", "action": "cool"},
	{"id": "tattoo_lotus", "min_age": 19, "name": "가슴의 짙은 연꽃 문신", "stage": 2, "layer": "under", "anchors": ["chest"], "shape": "tattoo", "color": "#25303a", "destroy": "burn", "action": "cool"},
	## 액세서리 9종 추가 (2026-12-30 사용자: "악세서리 종류 추가하고"). 종류·이름·도안·자리·나오는 날은 Claude 가 정함(사용자 확인 전).
	## 배터리가 든 것(이어폰·스마트 반지·활동량 밴드)은 폭발, 진주 목걸이는 알이 아니라 뒷목 잠금쇠가 금속, 비녀는 뒤로 돌려야 보임,
	## 열쇠는 휴대폰처럼 검사복 주머니 속(환복한 뒤에만), 핫팩은 검사복 속 배·허리(돋보기)에 붙어 있고 떼는 물건.
	{"id": "earbud", "name": "무선 이어폰", "stage": 0, "layer": "outer", "anchors": ["ear_r", "ear_l"], "shape": "device", "color": "#f2f4f5", "destroy": "explode", "action": "remove"},
	{"id": "smartring", "min_age": 19, "name": "스마트 반지", "stage": 0, "layer": "outer", "anchors": ["hand_l", "hand_r"], "shape": "ring", "color": "#3c3f4a", "destroy": "explode", "action": "remove"},
	{"id": "fitband", "name": "활동량 밴드", "stage": 0, "layer": "outer", "anchors": ["wrist_r", "wrist_l"], "shape": "watch", "color": "#f69eb4", "destroy": "explode", "action": "remove"},
	{"id": "dogtag", "min_age": 19, "name": "군번줄", "stage": 0, "layer": "outer", "anchors": ["neck"], "shape": "pendant", "color": "#c4cdd6", "destroy": "projectile", "action": "remove"},
	{"id": "pearls", "min_age": 19, "male_rate": 0.08, "female_boost": 2, "name": "진주 목걸이", "stage": 0, "layer": "outer", "anchors": ["neck"], "shape": "chain", "color": "#fafaf8", "destroy": "projectile", "action": "remove"},
	{"id": "binyeo", "min_age": 45, "male_rate": 0.04, "name": "은비녀", "stage": 1, "layer": "outer", "anchors": ["hair_back"], "shape": "pin", "color": "#c4cdd6", "destroy": "projectile", "action": "remove"},
	{"id": "septum", "min_age": 15, "name": "코걸이", "stage": 1, "layer": "outer", "anchors": ["nose"], "shape": "stud", "color": "#dfe4e8", "destroy": "projectile", "action": "remove"},
	{"id": "pocketkeys", "name": "검사복 주머니 속 열쇠 꾸러미", "stage": 1, "layer": "outer", "anchors": ["hip_l", "hip_r"], "shape": "chain", "color": "#eec054", "destroy": "projectile", "action": "remove", "gown_only": true},
	{"id": "hotpack", "name": "붙이는 핫팩", "stage": 2, "layer": "under", "anchors": ["belly", "spine"], "shape": "patch", "color": "#fafaf8", "destroy": "burn", "action": "peel"},
]


## 검사복 속 겹쳐 입은 옷 (확정: 7~11일차 사이부터). protrude = 검사복 밖으로 삐져나오는 곳
const LAYERED := [
	{"id": "thermal", "name": "내복 상의", "color": "#d9d2c5", "top": true, "sleeve": "long", "protrude": "forearm"},
	{"id": "tshirt", "name": "반팔 티셔츠", "color": "#6f8fb3", "top": true, "sleeve": "short", "protrude": ""},
	{"id": "metalinner", "name": "금속 섬유 운동용 이너", "color": "#3c4650", "top": true, "sleeve": "short", "protrude": ""},
	{"id": "leggings", "name": "레깅스", "color": "#2d2f36", "top": false, "leg": "long", "protrude": "shin"},
	{"id": "stocking", "name": "압박 스타킹", "color": "#d7b99b", "top": false, "leg": "long", "protrude": "shin"},
	{"id": "shorts", "name": "운동용 반바지", "color": "#556b4f", "top": false, "leg": "short", "protrude": ""},
]

# ------------------------------------------------------------------ 몸속 이식물 / 숨은 위험 (차트로만 확인)
# kind: passive(전기 없음) / active(전기) / foreign(파편) / condition(몸 상태)
# card: 카드 확인 대상인지. refer: 카드와 무관하게 늘 협진인지.
# age: [최소, 최대] 그 시술·사고를 겪었을 때의 나이. 차트의 연도는 이 범위 안에서만 나옵니다 (태어나기 전 수술 방지)
const IMPLANTS := [
	{"id": "hip", "age": [45, 99], "name": "인공 고관절", "stage": 3, "kind": "passive", "anchor": "thigh", "line": "%d년 인공 고관절 치환술 (%s)", "model": "AXIS-H%d", "card": true},
	{"id": "knee", "age": [45, 99], "name": "인공 무릎 관절", "stage": 3, "kind": "passive", "anchor": "knee", "line": "%d년 인공 무릎 관절 수술 (%s)", "model": "KNEO-%d", "card": true},
	{"id": "spine", "age": [30, 99], "name": "척추 나사·막대", "stage": 3, "kind": "passive", "anchor": "spine", "line": "%d년 요추 유합술 (나사 고정)", "model": "SPN-%d", "card": true},
	{"id": "plate", "age": [6, 99], "name": "골절 금속판", "stage": 3, "kind": "passive", "anchor": "forearm_r", "line": "%d년 팔 골절 금속판 고정", "model": "PLT-%d", "card": true},
	{"id": "stent", "age": [40, 99], "name": "관상동맥 스텐트", "stage": 3, "kind": "passive", "anchor": "chest", "line": "%d년 심장 혈관 스텐트 시술", "model": "CORO-%d", "card": true, "wait": true},
	{"id": "valve", "age": [30, 99], "name": "인공 심장판막", "stage": 3, "kind": "passive", "anchor": "chest", "line": "%d년 심장판막 치환술", "model": "VALV-%d", "card": true, "wait": true},
	{"id": "iud", "age": [20, 50], "name": "구리 자궁내 장치", "stage": 3, "kind": "passive", "anchor": "belly", "line": "%d년 자궁내 장치(구리) 삽입", "model": "CU-%d", "card": true, "sex": "F"},
	{"id": "ivcfilter", "age": [30, 99], "name": "하대정맥 필터", "stage": 3, "kind": "passive", "anchor": "belly", "line": "%d년 하대정맥 필터 삽입", "model": "IVC-%d", "card": true, "wait": true},
	{"id": "port", "age": [5, 99], "name": "항암 정맥 포트", "stage": 3, "kind": "passive", "anchor": "chest", "line": "%d년 정맥 포트 삽입 (항암)", "model": "PORT-%d", "card": true},
	{"id": "expander", "age": [28, 99], "name": "자석 포트 조직 확장기", "stage": 3, "kind": "passive", "anchor": "chest", "line": "%d년 유방 재건 조직 확장기 삽입", "model": "EXP-%d", "card": true, "force_label": "MR Unsafe", "sex": "F"},
	{"id": "overseas", "age": [19, 99], "name": "기록 없는 해외 수술 금속", "stage": 3, "kind": "passive", "anchor": "thigh", "line": "%d년 해외에서 다리 수술 (기록 없음, 금속 들어감)", "model": "", "card": false, "refer": true},
	{"id": "oldclip", "age": [30, 99], "name": "구형 뇌동맥류 클립", "stage": 4, "kind": "passive", "anchor": "head", "line": "%d년 뇌동맥류 클립 결찰술", "model": "모델 불명", "card": true, "force_label": "확인 불가"},
	{"id": "pacemaker", "age": [5, 99], "name": "심장박동기", "stage": 4, "kind": "active", "anchor": "chest", "line": "%d년 심장박동기 삽입", "model": "PM-%d", "card": true, "refer": true},
	{"id": "icd", "age": [15, 99], "name": "삽입형 제세동기", "stage": 4, "kind": "active", "anchor": "chest", "line": "%d년 삽입형 제세동기(ICD) 시술", "model": "ICD-%d", "card": true, "refer": true},
	{"id": "leads", "age": [10, 99], "name": "몸속에 남은 리드선", "stage": 4, "kind": "active", "anchor": "chest", "line": "%d년 박동기 제거, 리드선은 남겨둠", "model": "", "card": false, "refer": true},
	{"id": "cochlear", "age": [2, 99], "name": "인공와우", "stage": 4, "kind": "active", "anchor": "ear_r", "line": "%d년 인공와우 이식", "model": "CI-%d", "card": true, "refer": true},
	{"id": "dbs", "age": [45, 99], "name": "뇌심부자극기", "stage": 4, "kind": "active", "anchor": "head", "line": "%d년 파킨슨병 뇌심부자극술", "model": "DBS-%d", "card": true, "refer": true},
	{"id": "scs", "age": [30, 99], "name": "척수자극기", "stage": 4, "kind": "active", "anchor": "spine", "line": "%d년 척수자극기 삽입 (만성 통증)", "model": "SCS-%d", "card": true, "refer": true},
	{"id": "vns", "age": [6, 99], "name": "미주신경자극기", "stage": 4, "kind": "active", "anchor": "neck", "line": "%d년 미주신경자극기 삽입 (뇌전증)", "model": "VNS-%d", "card": true, "refer": true},
	{"id": "pump", "age": [19, 99], "name": "체내 약물 주입 펌프", "stage": 4, "kind": "active", "anchor": "belly", "line": "%d년 체내 약물 주입 펌프 이식", "model": "IDP-%d", "card": true, "refer": true},
	{"id": "shunt", "age": [1, 99], "name": "프로그래밍형 VP 션트", "stage": 4, "kind": "active", "anchor": "head", "line": "%d년 뇌수두증 션트 수술 (압력 조절형)", "model": "VPS-%d", "card": true, "refer": true},
	{"id": "eyemetal", "age": [19, 99], "name": "눈 속 금속 파편 의심", "stage": 5, "kind": "foreign", "anchor": "eyes", "line": "%d년 작업 중 눈에 쇳가루 튐, 응급실 세척", "refer": true, "job": "eye"},
	{"id": "bullet", "age": [19, 99], "name": "총상 파편", "stage": 5, "kind": "foreign", "anchor": "thigh", "line": "%d년 총상, 파편 제거 수술", "refer": true},
	{"id": "shrapnel", "age": [19, 99], "name": "폭발 사고 파편", "stage": 5, "kind": "foreign", "anchor": "forearm_l", "line": "%d년 폭발 사고, 팔 파편 제거 수술", "refer": true},
	{"id": "buckshot", "age": [19, 99], "name": "산탄 파편", "stage": 5, "kind": "foreign", "anchor": "back_upper", "line": "%d년 사냥 중 산탄 사고", "refer": true},
	{"id": "army", "age": [19, 30], "name": "군 복무 중 파편상", "stage": 5, "kind": "foreign", "anchor": "thigh", "line": "%d년 군 복무 중 파편상 (다리)", "refer": true},
]

# ------------------------------------------------------------------ 엑스레이 열람 모니터 (2026-12-14 사용자)
## 책상 위 모니터를 누르면 그 환자의 엑스레이가 뜸. 파편이 남아 있으면 하얀 점으로 보임. 금속 파편 기믹(단계 5)과 함께 열림.
## 2026-12-14 사용자 결정 "사진이 정답을 가름": 과거력은 의심만 알려 주고, 이관할지 촬영할지는 사진이 정함.
##  - 파편 과거력이 있어도 사진이 깨끗하면 촬영이 정답 (XRAY_CLEAR_CHANCE: 그런 환자가 섞이는 비율)
##  - 금속 직업은 과거력에 없어도 눈에 파편이 찍혀 있을 수 있음 (XRAY_HIDDEN_CHANCE: 금속 직업 환자 가운데 비율)
## 두 비율은 Claude 판단(사용자 확인 전). 둘 다 0 이면 예전처럼 "과거력에 있으면 늘 이관"이고 모니터는 확인용.
const XRAY_STAGE := 5
## 도구는 필요한 날부터만 책상에 나옴 (2026-12-19 사용자 "도구들은 필요한 날부터만 등장하도록").
## 돋보기: 2026-12-21 사용자 "돋보기 첫날부터 나와야해" → 1일차부터 책상에 놓임 (같은 날 "첫날부터 숨은 물건도 나오게 하고, 개수가 적게" → DAY1_HIDDEN_CHANCE).
## (2026-12-19~20 에는 검사복 속 물건이 처음 나오는 2일차부터였음. 그 전엔 1일차부터, 2026-12-05.)
## 찬 물수건: 문신이 나오는 단계 2(3일차). 엑스레이 모니터는 XRAY_STAGE. 방사선사 모드는 처음부터 전부.
const MAGNIFIER_STAGE := 0
const TOWEL_STAGE := 2
## 확인 누락 패널티: 파편 이력이나 금속 직업이 보이는 환자(p["xray_need"])를 사진 한 번 안 보고 촬영·이관하면,
## 결과가 맞았더라도 장비회사 콜 누락과 같은 처리(기본 차감 1배 + 패널티 1회). 꺼 두면 결과만 판정.
## 2026-12-14 사용자 결정 "확인 누락 패널티 주기" 로 켬 (모니터를 안 켜고 찍어 맞히는 길을 막음).
static var XRAY_SKIP_PENALTY := true
const XRAY_SKIP_NOTE := "엑스레이 확인 누락"
const XRAY_CLEAR_CHANCE := 0.06
const XRAY_HIDDEN_CHANCE := 0.25
const XRAY_HIDDEN_TEXT := "눈 엑스레이에 금속 파편"      # 과거력에는 없고 사진에만 있는 파편 (안경을 끼면 모니터가 빛남)
## 엑스레이는 사람별이 아니라 부위별 네 장 (assets/tools/xray_<부위>.png, tools/make_xrays.py). 파편 자리(anchor) → 부위
const XRAY_PARTS := {"eyes": "eyes", "thigh": "thigh", "forearm_l": "forearm", "back_upper": "back"}
const XRAY_LABEL := {"eyes": "눈", "thigh": "허벅지", "forearm": "아래팔", "back": "등 위쪽"}
## 파편이 찍힐 수 있는 자리 (그림의 80x104 칸 기준). 순백 점이 뼈에 묻히지 않게 살·눈구멍 쪽으로만
const XRAY_ZONES := {
	"eyes": [Rect2(20, 43, 11, 8), Rect2(49, 43, 11, 8)],
	"thigh": [Rect2(18, 40, 16, 36), Rect2(53, 38, 11, 36)],
	"forearm": [Rect2(37, 30, 7, 40), Rect2(24, 30, 4, 36), Rect2(54, 30, 3, 30)],
	"back": [Rect2(10, 20, 22, 34), Rect2(48, 20, 22, 34)],
}
## 사고 종류마다 파편 개수 [최소, 최대]와 흩어지는 폭(칸). 산탄은 작은 알이 여럿, 눈은 아주 작은 조각 하나
const XRAY_DOTS := {
	"eyemetal": {"n": [1, 1], "spread": 0.0, "shapes": [0, 1]},
	"bullet": {"n": [2, 3], "spread": 5.0, "shapes": [3, 4, 2]},
	"shrapnel": {"n": [2, 4], "spread": 6.0, "shapes": [1, 2, 4]},
	"buckshot": {"n": [5, 8], "spread": 9.0, "shapes": [0]},
	"army": {"n": [2, 3], "spread": 5.0, "shapes": [1, 2, 4]},
}
## 파편 모양: 칸 단위 점 묶음 (xray_monitor.gd 가 순백으로 찍음)
const XRAY_SHAPES := [
	[[0, 0], [1, 0], [0, 1], [1, 1]],                       # 0 둥근 알
	[[0, 0], [1, 0], [1, 1]],                               # 1 작은 조각
	[[0, 0], [1, 0], [2, 0], [1, 1]],                       # 2 납작한 조각
	[[1, 0], [0, 1], [1, 1], [2, 1], [1, 2], [2, 2]],       # 3 찌그러진 탄두
	[[0, 0], [1, 1], [2, 1], [2, 2]],                       # 4 비스듬한 조각
]

## 몸 상태 위험 (19일차~). refer는 조건부: contrast 오더일 때만 등
const CONDITIONS := [
	{"id": "egfr_low", "stage": 6, "contrast_only": true},
	{"id": "dialysis", "stage": 6, "contrast_only": true},
	{"id": "anaphylaxis", "stage": 6, "contrast_only": true},
	{"id": "pregnant", "stage": 6, "sex": "F"},
	{"id": "preg_unknown", "stage": 6, "sex": "F"},
	{"id": "claustro_severe", "stage": 6},
]

# ------------------------------------------------------------------ 무해한 섞임 과거력 (확정: 32종 이상)
const DECOYS := [
	"%d년 맹장 수술", "%d년 제왕절개", "%d년 라식", "%d년 라섹", "%d년 쌍꺼풀 수술", "%d년 사랑니 발치",
	"치아 미백 (%d년)", "%d년 치과 스케일링", "%d년 레진 충전", "%d년 발목 골절, 깁스만 함", "%d년 무릎 주사 치료",
	"%d년 디스크 주사 치료", "도수 치료 중", "한방 침 치료 (침은 빼고 옴)", "부항 자국 있음", "%d년 편도 수술",
	"%d년 치질 수술", "%d년 내시경 용종 제거", "보톡스 (%d년)", "필러 (%d년)", "철분제 복용 중", "%d년 철분 주사 치료",
	"금속 알레르기 (피부염)", "녹슨 못 밟음, 파상풍 주사만 맞음", "피어싱 구멍만 남음 (장신구 없음)",
	"%d년 치아 교정 끝남 (장치 제거)", "예전에 CT 촬영", "%d년 갑상선 초음파", "녹내장 안약 사용", "백내장 검사만 받음",
	"금니 2개, 아말감 충전", "%d년 비중격 교정술", "반영구 눈썹 문신", "아이라인 반영구 화장", "%d년 수면 내시경",
	"예전에 MRI 촬영함 (문제 없었음)", "고혈압 약 복용", "당뇨 약 복용 (먹는 약)", "%d년 손목 터널 증후군 수술 (금속 없음)",
]

## 과거력이 일어났을 때의 나이 범위 [최소, 최대]. 글에 이 낱말이 들어 있으면 적용 (없으면 3살부터 아무 때나).
## 연도가 없는 줄은 지금 나이로 봅니다. 8살 환자에게 "제왕절개"나 "보톡스"가 적히지 않게 하는 용도.
const DECOY_AGE := {
	"제왕절개": [22, 44], "라식": [20, 45], "라섹": [20, 45], "쌍꺼풀": [17, 60], "사랑니": [17, 40], "치아 미백": [19, 70],
	"스케일링": [12, 99], "레진": [6, 99], "무릎 주사": [30, 99], "디스크 주사": [25, 99], "도수 치료": [15, 99],
	"한방 침": [15, 99], "부항": [19, 99], "치질": [25, 99], "용종": [35, 99], "보톡스": [22, 75], "필러": [22, 70],
	"철분 주사": [12, 99], "피어싱 구멍": [15, 99], "치아 교정": [12, 40], "갑상선": [15, 99], "녹내장": [40, 99],
	"백내장": [50, 99], "금니": [25, 99], "비중격": [17, 60], "반영구": [19, 99], "수면 내시경": [20, 99],
	"고혈압": [35, 99], "당뇨 약": [35, 99], "손목 터널": [30, 99],
}
const DECOY_SEX := {"제왕절개": "F"}

## 금속처럼 들리지만 괜찮은 직업 (미끼)
const JOBS_DECOY := ["철공소 경리", "철물점 운영", "보석 판매 직원", "고철 수집상 사무직", "자석 장난감 디자이너"]
## 눈 금속 이력이 따라올 수 있는 직업 (직업만으로는 촬영 가능: 제안)
const JOBS_METAL := ["철골 용접공", "선반·연마공", "금속 가공 기사", "철거 작업자", "대장장이", "자동차 정비공"]
const JOBS_PLAIN := [
	"회사원", "초등학교 교사", "간호사", "요리사", "대학생", "주부", "택시 기사", "개발자", "농부", "경찰관",
	"미용사", "배달 기사", "은퇴", "카페 운영", "공무원", "트럭 기사", "어린이집 교사", "프리랜서 디자이너",
	"헬스 트레이너", "편의점 점장", "군인", "약사", "회계사", "웹툰 작가",
]

## 나이에 따라 고르는 직업. [최소, 최대] 나이에만 나옴 (없는 직업은 20~67살)
const JOB_AGE := {"대학생": [19, 29], "군인": [20, 55], "은퇴": [60, 120], "주부": [25, 120], "농부": [25, 120], "택시 기사": [25, 75], "카페 운영": [25, 75]}
const JOBS_SENIOR := ["은퇴", "은퇴", "은퇴 (전 교사)", "은퇴 (전 공무원)", "주부", "농부", "아파트 경비원", "경로당 총무"]
static func school_job(age: int) -> String:
	if age < 7:
		return "미취학"
	if age <= 12:
		return "초등학생 (%d학년)" % (age - 6)
	if age <= 15:
		return "중학생"
	return "고등학생"


## 어린이 환자를 잘못 눌렀을 때 (어른용 대사는 쓰지 않음)
const TOUCH_LINES_CHILD := ["간지러워요!", "깜짝이야!", "거기 아니에요!", "하지 마세요!", "으앙!", "엄마한테 이를 거예요!", "히히, 간지러워!", "거기 배꼽이에요!", "아야야!",
		"선생님 장난꾸러기!", "또 만지면 울 거예요!", "엄마아!"]
const ANGRY_LINES_CHILD := ["엄마아아!", "집에 갈래요!", "선생님 미워요!", "으아앙!", "선생님 나빠요!", "엄마한테 갈래!", "다시는 안 올 거야!"]

const SURNAMES := ["김", "이", "박", "최", "정", "강", "조", "윤", "장", "임", "한", "오", "서", "신", "권", "황", "안", "송", "류", "홍", "전", "고", "문", "양"]
const GIVEN_M := ["민준", "서준", "도윤", "예준", "시우", "하준", "지호", "준서", "건우", "현우", "우진", "선우", "정훈", "성민", "동현", "영호", "상철", "재석", "태식", "병철", "광수", "진혁", "승현", "철수"]
const GIVEN_F := ["서연", "서윤", "지우", "하은", "민서", "지유", "윤서", "채원", "수아", "지민", "은정", "미경", "영희", "순자", "혜진", "수빈", "다은", "나연", "경자", "정숙", "유진", "소희", "보람", "아름"]

const EXAMS := [
	["뇌", "head"], ["경추", "neck"], ["요추", "spine"], ["무릎", "knee"], ["어깨", "arm"], ["복부", "belly"],
	["골반", "thigh"], ["손목", "hand"], ["발목", "foot"], ["심장", "chest"], ["유방", "chest", "F", 30], ["전립선", "belly", "M", 45],
]

# ------------------------------------------------------------------ 잘못된 터치 (확정 7개 + 제안 추가)
const TOUCH_LINES := ["어딜 만져요!", "무슨 짓이오?", "아흥!", "깜짝이야!", "변태!", "왜 이러세요?", "이러시면 곤란합니다!", "간지러워요!", "거기 아니에요!", "어머나!",
		"제 담당 맞아요?", "거긴 왜요?", "아야!", "선생님?!", "손 시려요!", "에구머니!", "그만 좀 찔러요!", "아니 거기가 아니라니까요!", "어이쿠!", "놀랐잖아요!",
		"허억!"]
const ANGRY_LINES := ["됐어요! 다른 병원 갈래요!", "원장님 어디 계세요?!", "민원 넣을 거예요!", "두 번이나?! 안 찍어요!", "이 병원 다신 안 와요!", "제 시간 돌려주세요!",
		"고객센터 번호 뭐예요?!", "책임자 불러요!", "됐어요, 그냥 갈게요!", "이런 대접은 처음이네요!"]

# ------------------------------------------------------------------ 환자 대사 (2026-12-10 사용자: "대사도 좀 많았으면", 같은 날 "환자 대사들은 대폭!" → 3배)
## 상황별 · 나이대별(kid <14, teen 14~19, young 20~39, mid 40~59, old 60+) · 성별(_F/_M). 문구는 Claude 작성.
## all 은 어린이를 뺀 모두에게. 잘못 만졌을 때 어른 대사는 위 TOUCH_LINES(확정 7개 포함)에 나이대별을 더해 씀.
const LINES := {
	"enter": {
		"all": ["안녕하세요.", "잘 부탁드려요.", "여기 맞죠?", "오래 걸리나요?", "추워요...", "MRI는 처음이에요.", "시끄럽다던데 진짜예요?", "예약 시간 맞게 왔죠?",
				"결과는 언제 나와요?", "검사비 실비 되나요?", "아침부터 물 한 모금도 안 마셨어요.", "검사 전에 화장실 다녀와도 돼요?", "이 통 안에 얼마나 있어야 해요?",
				"숨 참으라고 하면 참으면 되죠?", "폐소공포증은 없는 것 같아요… 아마도.", "접수처에서 여기로 가라던데요.", "번호표 여기 있어요.", "음악 틀어 주나요?", "잠들어도 괜찮아요?",
				"어제 잠을 못 자서 졸려요.", "인터넷에서 찾아보니까 무섭던데요.", "의사 선생님이 꼭 찍으라고 해서요.", "오늘 사람 많네요.", "주차장 자리가 하나도 없더라고요.",
				"가방은 어디 둬요?", "휴대폰 들고 들어가도 돼요?", "검사하다 움직이면 어떻게 돼요?", "조영제 맞는 거예요?", "아까 피 뽑고 왔어요."],
		"kid": ["엄마는 밖에 있어요.", "이거 아파요?", "로봇 기계 보러 왔어요!", "사탕 주세요.", "안 무서워요. 진짜로요.", "주사 안 맞죠?", "안녕하세요오!", "선생님 이름이 뭐예요?",
				"저 일곱 살이에요… 아니 여덟 살!", "기계 안에서 텔레비전 나와요?", "이따 아이스크림 먹으러 가요.", "아빠가 용감하면 장난감 사 준대요.", "저 어제 이빨 빠졌어요!",
				"여기 우주선이에요?", "안 움직이면 상 줘요?", "공룡 그림 그려 왔어요.", "무서우면 손 잡아 줘요?", "학교 안 가서 좋아요!", "선생님 옷 멋있어요.",
				"엄마가 착하게 있으래요.", "저 숫자 백까지 셀 수 있어요."],
		"teen": ["아 빨리 끝내 주세요.", "폰 써도 돼요?", "학교 빠지고 왔어요.", "엄마가 꼭 찍으래요.", "...안녕하세요.", "이거 몇 분 걸려요? 학원 가야 돼서.",
				"친구들한테 MRI 찍었다고 자랑해야지.", "이어폰 끼고 있어도 돼요?", "아 졸려…", "엄마는 왜 안 들어와요?", "축구하다 삐었어요.", "시험 기간인데 하필…",
				"사진 나오면 보여 줘요?", "저 이런 거 처음이에요.", "그냥 빨리 해 주세요."],
		"young": ["점심시간에 잠깐 나왔어요.", "회사에 반차 냈어요.", "에어컨 너무 세요.", "주차 30분 무료죠?", "택시 타고 급하게 왔어요.", "월차 쓰고 왔으니까 오래 걸려도 돼요.",
				"건강검진 패키지에 들어 있대요.", "어젯밤에 검색하다 겁먹었어요.", "필라테스하다 허리를 삐끗했어요.", "출근 전에 끝날까요?", "지난주에 예약 잡았던 사람이에요.",
				"주말 진료라 다행이에요."],
		"young_M": ["빨리 좀 부탁드립니다.", "운동하다 다쳤어요.", "회사에서 전화 오면 어떡하죠?", "헬스하다 어깨가 나갔어요.", "군대에서 MRI 찍어 봤어요.", "여자친구가 꼭 가 보래서요.",
				"회의 들어가야 해서 서둘러 주세요.", "등산하다 무릎이 좀…", "괜찮은 거 확인만 하고 갈게요."],
		"young_F": ["사진 찍는 거죠?", "화장 안 지워도 되죠?", "친구가 밖에서 기다려요.", "렌즈 끼고 왔는데 괜찮아요?", "머리끈은 빼야 하죠?", "친구가 MRI 시끄럽다고 겁줬어요.",
				"점심 약속 있어서 빨리요!", "향수 뿌리고 왔는데 괜찮죠?", "요가 끝나고 바로 왔어요."],
		"mid": ["아이고, 허리야.", "요즘 여기저기 쑤셔요.", "건강검진에서 다시 찍으래요.", "보험 처리 되죠?", "건강검진 결과지 들고 왔어요.", "어깨가 안 올라가요.",
				"두통이 한 달째예요.", "계단 내려갈 때 무릎이 시큰해요.", "애들이 꼭 찍어 보래서요.", "작년보다 더 아픈 것 같아요.", "검사비가 얼마나 나올라나.",
				"이 나이 되니 병원이 단골이네요."],
		"mid_M": ["회사에서 잠깐 나왔습니다.", "담배 끊으라는 소리는 그만 듣고 싶네요.", "골프 치다 허리를 삐끗했어요.", "회식 다음 날이라 좀 그렇네요.", "아내가 가 보라고 등 떠밀었어요.",
				"점심시간 끝나기 전에 가야 합니다."],
		"mid_F": ["아이고 선생님, 젊으시네.", "우리 애 또래 같으시네요.", "애들 학원 데리러 가야 해서요.", "남편은 주차하고 온대요.", "갱년기라 그런지 여기저기 아파요.",
				"애들 학교 보내고 바로 왔어요.", "시장 보고 가야 하는데…", "어머, 기계가 생각보다 크네요.", "선생님 피부 좋으시다."],
		"old": ["어이구, 여기가 그 통 속에 들어가는 데여?", "귀가 잘 안 들려요. 크게 말해 줘요.", "우리 손주가 데려다줬어.", "젊은 양반, 잘 부탁혀.", "아침도 굶고 왔어.",
				"지난번에도 찍었는디 또 찍어?", "허리 굽은 거 펴서 누워야 혀?", "내가 오늘 세 번째 병원이여.", "약봉지 다 들고 왔어.", "보청기 껴야 들리는디…",
				"아들이 바빠서 혼자 왔어.", "버스 타고 한 시간 걸렸어.", "아이고 다리야, 의자 좀 줘.", "이게 그 자석 통이여?", "이 기계 비싸겄네.", "찍으면 아픈 데가 다 보여?",
				"점심때까지 끝나겄지?", "내 이름 불렀어? 잘 안 들려서."],
		"old_M": ["허허, 요즘 병원은 번쩍번쩍하구먼.", "군대에서 다친 무릎이 또 말썽이여.", "허허, 이 나이에 겁날 게 뭐 있어.", "왕년엔 내가 쌀가마도 번쩍 들었어.", "할멈이 밖에서 기다려.",
				"경로당에서 다들 여기 좋다더라."],
		"old_F": ["아이고 춥다, 춥다.", "우리 영감도 여기서 찍었어.", "우리 며느리가 예약해 줬어.", "손주 사진 볼텨?", "할아버지는 집에서 기다려.", "아이고, 여기는 왜 이리 밝디야."],
	},
	"change": {
		"all": ["옷 갈아입으니 좀 춥네요.", "이 옷 뒤가 좀 허전한데요?", "사이즈가 좀 크네요.", "이거 입으니까 진짜 환자 같네요.", "끈이 어디 있는지 모르겠어요.",
				"앞으로 여미는 거 맞죠?", "이거 입고 나가면 다 보이는 거 아니에요?", "옷이 좀 얇네요.", "갈아입은 옷은 어디 둬요?", "양말도 벗어요?", "생각보다 편하네요.",
				"아, 거울 없나요?"],
		"kid": ["우와, 잠옷 같아요!", "이 옷 헐렁해요!", "슈퍼히어로 망토 같아요!", "이거 공주 드레스 같아요!", "우주복이에요?", "소매가 손을 다 덮어요!", "빙글빙글 돌면 펄럭여요!",
				"이거 집에 가져가도 돼요?", "나 의사 선생님 같아요!"],
		"teen": ["이거 사진 찍으면 안 돼요.", "옷 진짜 별로다...", "완전 환자복이네…", "친구들이 보면 놀리겠다.", "이거 너무 커요.", "빨리 찍고 갈아입을래요."],
		"young": ["이런 옷 어디서 파나요? 편하네요.", "끈 이렇게 묶는 거 맞아요?", "회사 사람들이 보면 안 되는데.", "끈이 왜 이렇게 많아요?", "이거 거꾸로 입은 거 아니죠?",
				"생각보다 시원하네요."],
		"mid": ["아이고, 끈 묶기도 힘드네.", "배가 좀 나왔죠? 하하.", "옛날 환자복보다 낫네.", "허리끈이 좀 짧은데요?", "아이고, 단추 없는 게 편하구먼.",
				"이거 사이즈 하나 큰 거 없어요?"],
		"old": ["이 나이에 이런 옷을 다 입어 보네.", "단추가 어딨어? 끈이여?", "젊은이, 이거 앞이 앞이여 뒤가 앞이여?", "이걸 우째 입는 거여?", "등짝이 시원허네.",
				"옷이 이리 가벼워서 감기 걸리겄어.", "젊은이가 끈 좀 묶어 줘.", "내 옷은 잃어버리면 안 되여.", "이 옷 입으니 입원한 것 같구먼."],
	},
	"item": {
		"all": ["아, 그것도 빼야 해요?", "깜빡했네요.", "잃어버리면 안 돼요!", "그거 비싼 거예요.", "잘 보관해 주세요.", "그런 게 붙어 있었네?", "그거 매일 하는 거라 잊어버렸어요.",
				"아, 그게 금속이에요?", "그건 몸에 붙어 있는 줄도 몰랐네요.", "꼭 돌려주셔야 해요.", "이따 제가 직접 챙길게요.", "그거 빼면 허전한데.", "어휴, 그걸 하고 왔네.",
				"그거 행운의 물건인데요.", "다른 것도 빼야 해요?", "주머니에 넣어 둔 줄 알았는데.", "그거 떨어뜨리지 마세요!", "선생님 눈썰미 좋으시네요."],
		"kid": ["그거 내 보물인데!", "돌려주는 거죠?", "엄마가 사 준 거예요!", "그거 반짝이 스티커예요!", "그거 친구랑 똑같은 거예요.", "잃어버리면 울 거예요.",
				"그거 할머니가 사 줬어요.", "다시 붙여 줘요!", "그거 마법 반지예요."],
		"teen": ["그거 한정판이에요!", "아 그거 빼면 안 예쁜데...", "그거 빼면 사진 이상하게 나와요.", "아 그거 빼기 귀찮은데.", "엄마한테 비밀이에요.", "조심히 다뤄 주세요, 진짜로."],
		"young_F": ["그거 남자친구가 준 거예요.", "네일 받은 지 이틀 됐는데...", "그거 어제 산 거예요.", "속눈썹까지요? 진짜요?", "그 핀 없으면 머리 다 풀리는데…",
				"귀걸이 한쪽 잃어버리면 안 돼요."],
		"young_M": ["그거 커플 거예요. 조심히요.", "아, 그것도요? 몰랐네.", "그거 시계 비싼 거예요.", "아, 그건 습관이라.", "운동용 밴드인데 그것도요?", "몰랐어요, 죄송합니다."],
		"mid": ["아이고, 그걸 몰랐네.", "그거 결혼할 때 받은 거예요.", "그거 우리 애가 선물한 거예요.", "돋보기 안경 없으면 안 보이는데.", "그거 오래 차서 잘 안 빠져요.",
				"아이고, 깜빡깜빡하네."],
		"old": ["그거 우리 영감이 준 거여.", "그게 쇠붙이였어?", "아이고, 눈이 어두워서 몰랐네.", "그거 30년 낀 거여.", "그거 없으면 허전혀.", "그게 몸에 붙어 있었어?",
				"그거 금이여, 조심혀.", "아이고, 내 정신 좀 봐.", "잘 챙겨 줘, 우리 손주가 준 거여."],
	},
	# 문신에 찬 물수건 조치할 때 (2026-12-10 사용자: 물건 뺄 때 대사가 나와서 이상함)
	"cool": {
		"all": ["앗, 차가워!", "오, 시원하네요.", "문신도 문제가 돼요?", "이거 데워진다고요? 처음 알았네.", "차가운 거 대고 찍는 거예요?",
				"으, 차갑다…", "이거 지워지는 건 아니죠?", "이거 몇 년 된 건데 괜찮아요?", "물수건이 생각보다 차갑네요.", "문신한 데 뜨거워지면 말할게요.",
				"찜질하는 것 같고 좋네요.", "이거 제 첫 문신인데요.", "타투이스트가 이런 말은 안 해 줬는데.", "시원해서 잠 오겠다."],
		"kid": ["으앙, 차가워!", "이거 스티커인데요?"],
		"teen": ["헐, 차가워요!", "이거 엄마한테 말하면 안 돼요."],
		"young_F": ["이거 레터링 지워지면 안 돼요.", "차가워서 소름 돋았어요."],
		"young_M": ["오, 시원하다.", "이거 친구들이랑 맞춘 건데."],
		"mid": ["젊을 때 한 건데, 이게 말썽이네.", "아이고, 시원하다."],
		"old": ["아이고 차가워라.", "젊을 때 객기로 한 거여.", "시원해서 좋구먼."],
	},
	"wrong": {
		"teen": ["아 진짜 뭐예요!", "신고할 거예요!", "헐, 뭐 하세요?", "선생님 지금 장난해요?", "거기 아니라니까요!", "아, 진짜 깜짝 놀랐잖아요."],
		"young": ["선 넘으시네요.", "지금 뭐 하시는 거예요?", "그만 좀 하세요.", "제대로 보고 하세요!", "아까부터 왜 그러세요?", "거긴 아무것도 없어요!"],
		"mid": ["이 양반이 어딜!", "허허, 거긴 아니오.", "이보세요, 정신 차려요!", "어허, 이게 무슨 짓이요?", "허허, 손이 왜 그리 가요?", "그쪽 아니에요, 선생님."],
		"old": ["어이구 망측해라!", "젊은 사람이 왜 이랴!", "에구머니!", "아이고 이 사람아!", "어디를 짚는 거여!", "늙은이 놀리는 거여?", "에헤이, 거긴 아니여!", "망측혀라!",
				"간지러워 죽겄네!"],
	},
	"angry": {
		"teen": ["엄마한테 다 말할 거예요!", "다시는 안 와요!", "이런 병원 처음 봐요!"],
		"young": ["리뷰에 다 쓸 거예요!", "본사에 민원 넣을게요.", "시간 버렸네요, 진짜."],
		"old": ["에잉, 다른 병원 갈란다!", "내가 이 나이에 이런 꼴을!", "내 아들 부를 거여!", "고얀 사람 같으니라고!", "에잉, 세상이 말세여!", "내가 살다 살다 별꼴을 다 보네!"],
		"mid": ["책임자 나오라 그래요!", "다시는 안 옵니다!", "이게 병원이야?"],
	},
	"refer": {
		"all": ["네? 다른 과로 가라고요?", "또 기다려야 해요?", "그럼 오늘 못 찍어요?", "아까 접수할 때 말해 주지...", "알겠어요. 어디로 가면 돼요?",
				"다른 과요? 오늘 하루 다 가겠네.", "그럼 예약 다시 잡아야 해요?", "제가 뭐 잘못했나요?", "위험한 거예요?", "검사비는 환불되죠?", "의사 선생님이 그러라고 하셨어요?",
				"알았어요, 안전한 게 먼저죠.", "그 과는 몇 층이에요?", "이것 때문에 휴가 썼는데…", "그럼 거기 가서 뭐라고 하면 돼요?"],
		"kid": ["그럼 집에 가요?", "야호, 끝났다!", "엄마한테 가면 돼요?", "그럼 사진 안 찍어요?", "다른 방에도 로봇 있어요?", "에이, 기계 타 보고 싶었는데."],
		"old": ["어디로 가라고? 2층?", "아이고, 또 걸어가야 혀?", "또 딴 데로 가라고? 아이고 다리야.", "젊은이, 같이 좀 가 줘.", "내가 뭐 큰 병이여?", "거기 엘리베이터 있어?"],
		"teen": ["아 그럼 학원 늦는데.", "헐, 그냥 집 가도 돼요?"],
		"mid": ["회사에 뭐라고 하지…", "다음에 또 와야 해요?"],
	},
	"idle": {
		"all": ["저기요...?", "아직이에요?", "다리 아파요.", "저 뭐 하면 돼요?", "선생님, 저 잊으신 거 아니죠?", "여기 계속 서 있어요?", "추운데 언제 해요?",
				"저 다음 사람한테 밀린 거예요?", "뭐 기다리는 중이에요?", "하품 나오네요…", "시간 꽤 됐는데요.", "저 여기 있어요!"],
		"kid": ["심심해요!", "언제 끝나요?", "엄마 보고 싶어요.", "선생님, 놀아 줘요!", "나 노래 불러도 돼요?", "다리가 저려요!", "하나, 둘, 셋… 백까지 셀까요?", "졸려요…"],
		"old": ["젊은 양반, 아직이여?", "아이고, 앉아 있으면 안 되나?", "내가 여기 온 거 잊어버린 겨?", "아이고, 서 있기 힘들어.", "점심 먹을 시간 지나겄네.",
				"젊은 양반, 나 여기 있소!"],
		"teen": ["아 언제 해요…", "폰 보면 안 돼요?", "그냥 갈까…"],
		"mid": ["아직 멀었어요?", "다른 일 보러 가도 돼요?", "허리가 아파서 오래는 못 서 있어요."],
	},
	## 단골 (2026-12-11 사용자): 두 번째 방문부터 들어오며 하는 말. revisit = 다른 날 또 옴, revisit_today = 같은 날 또 옴. 문장은 Claude 작성
	"revisit": {
		"all": ["또 왔어요~", "저 기억하시죠?", "지난번엔 감사했어요.", "오늘도 잘 부탁드려요.", "이번엔 다른 데가 아파서요.", "저 단골 됐네요.", "또 뵙네요, 선생님.",
				"이제 순서는 다 외웠어요.", "의사 선생님이 또 찍으래요.", "지난번 결과가 애매하대요.", "이 병원 MRI만 몇 번째인지 모르겠어요.", "오늘은 금방 끝나죠?",
				"지난번 그 자리 그대로네요.", "또 저예요."],
		"kid": ["선생님 또 만났다!", "저 또 왔어요! 이번에도 안 울 거예요.", "우주선 또 타러 왔어요!", "저번에 저 용감했죠?", "오늘도 가만히 있으면 상 줘요?"],
		"teen": ["...또 왔어요.", "아 또 찍어요? 진짜요?", "저번에 그 선생님이네.", "이번엔 진짜 마지막이죠?"],
		"young": ["회사에 또 반차 냈어요.", "여기 포인트 적립은 안 되나요?", "이쯤 되면 정기권 끊어야겠어요."],
		"mid": ["자주 뵙네요, 선생님.", "올 때마다 주차가 전쟁이에요.", "병원비 영수증만 한 뭉치예요."],
		"old": ["아이고, 또 왔네 또 왔어.", "선상님, 나 기억하지?", "병원이 이제 경로당이여.", "그 통에 또 들어가야 혀?", "올 때마다 고생이 많소."],
	},
	"revisit_today": {
		"all": ["아까 왔던 사람이에요. 다른 부위도 찍으래요.", "또 저예요. 오더가 하나 더 났대요.", "오늘만 두 번째네요.", "아까 뺀 거, 다시 다 하고 왔네요… 죄송해요.",
				"수납하고 왔더니 한 번 더 찍으라네요.", "아까 그 사람 맞아요."],
		"kid": ["아까 봤죠! 또 왔어요!", "한 번 더 타도 된대요!"],
		"old": ["아까 찍은 걸로는 모자란다네.", "또 오라 해서 또 왔소."],
	},
}


static func age_group(age: int) -> String:
	if age < 14:
		return "kid"
	if age < 20:
		return "teen"
	if age < 40:
		return "young"
	if age < 60:
		return "mid"
	return "old"


## 그 환자에게 어울리는 대사 하나 (없으면 "")
## 캐릭터 전용 대사 (2026-12-12 사용자: "캐릭터들 전용 상황별 대사들도 3개씩 더"): 캐릭터마다 상황 7가지 × 3줄.
## 원고 tools/char_lines/*.txt → tools/build_char_lines.py → scripts/data/char_lines.json. 문장·인물 설정은 Claude 작성.
## 전용 대사가 있는 상황이면 CHAR_LINE_CHANCE 확률로 전용 대사, 아니면 아래 공통 대사에서 뽑음 (비율은 Claude 판단).
const CHAR_LINES_PATH := "res://scripts/data/char_lines.json"
const CHAR_LINE_CHANCE := 0.5
static var _char_lines := {}
static var _char_lines_loaded := false


## 전용 대사 속 인물 설정에 맞춘 차트 직업 (없으면 ""). 금속 직업·미끼 직업이 뽑힌 방문(p.job_gimmick)엔 쓰지 않고, 그때는 전용 대사도 쉼.
static func char_job(char_tag: String) -> String:
	char_lines(char_tag, "enter")
	return str(_char_lines.get(char_tag.get_slice("_", 0), {}).get("job", ""))


static func char_lines(char_tag: String, kind: String) -> Array:
	if not _char_lines_loaded:
		_char_lines_loaded = true
		var f := FileAccess.open(CHAR_LINES_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_char_lines = parsed
	var own: Dictionary = _char_lines.get(char_tag.get_slice("_", 0), {})
	return own.get(kind, [])


## 도감에서 누를 때마다 하는 말 (2026-12-18 사용자: "터치할 때마다, 그 캐릭터들이 하던 특유의 대사들도 도감에서 말풍선"):
## 그 캐릭터의 전용 대사 전부(상황 7가지 × 3줄). 이상한 캐릭터는 정해진 대사.
const DEX_TALK_KINDS := ["enter", "change", "item", "wrong", "angry", "refer", "idle"]
static func dex_talk_lines(char_tag: String) -> Array:
	if char_tag == "weird":
		return WEIRD_LINES.duplicate()
	if char_tag == "weird_friend":
		return WEIRD_FRIEND_GREET + WEIRD_FRIEND_TALK
	var out: Array = []
	for kind in DEX_TALK_KINDS:
		out += char_lines(char_tag, kind)
	return out


static func line_for(kind: String, p: Dictionary) -> String:
	# 114번이 변신해 있는 동안은 흉내 낸 환자의 말투로 (나이·성별 칸도 그 환자 것으로 바뀌어 있음)
	var who := look_tag(p)
	var own := char_lines(who, kind)
	# 특수 캐릭터(수인·요정·로봇…)는 공통 대사가 안 어울려서 전용 대사만
	if not own.is_empty() and not p.get("job_gimmick", false) and (randf() < CHAR_LINE_CHANCE or is_special(who)):
		return str(own[randi() % own.size()])
	var t: Dictionary = LINES.get(kind, {})
	var g := age_group(int(p.get("age", 30)))
	var pool: Array = []
	if g != "kid":
		pool += t.get("all", [])
		if kind == "wrong":
			pool += TOUCH_LINES
		elif kind == "angry":
			pool += ANGRY_LINES
	elif kind == "wrong":
		pool += TOUCH_LINES_CHILD
	elif kind == "angry":
		pool += ANGRY_LINES_CHILD
	pool += t.get(g, [])
	pool += t.get(g + "_" + str(p.get("sex", "F")), [])
	if pool.is_empty():
		return ""
	return str(pool[randi() % pool.size()])


## 이상한 캐릭터에게 검사복을 입히려 할 때 (거부)
const WEIRD_REFUSE := [
	"그 옷은 입지 않아.",
	"벗기려 들지 마. 넌 아직 볼 준비가 안 됐어.",
	"내 차림이 규칙에 안 맞나? 그럼 규칙을 의심해 봐.",
	"거절하지. 넌 순서만 따르는군.",
	"손 치워. 이건 네가 다룰 수 있는 문제가 아니야.",
]

const WEIRD_LINES := [
	"넌 너무 고정관념이 강해. 그래서 제대로 된 것을 보지 못하고, 판단하지 못하고 있지.",
	"매일 같은 순서로, 같은 곳만 확인하는군. 그게 정말 확인일까?",
	"저장되지 않는 순간이 있다는 걸, 생각해 본 적은 있나?",
	"열심히 하는 것과 제대로 보는 것은 다른 일이야.",
]

## 멍청이 월드 엔딩(이스터에그)을 본 뒤의 이상한 캐릭터 (2026-12-23 사용자: 후드 벗고 반갑게 인사, 플레이어를 "동지"라 부름, 여전히 이관만 가능).
## 문장은 Claude 작성(사용자 확인 전). GREET = 들어와 후드를 벗으며, TALK = 누를 때, REFUSE = 환복 거부, BYE = 이관할 때
const WEIRD_FRIEND_GREET := [
	"오, 동지! 다시 보는군. 이번엔 후드 없이 인사하지.",
	"반갑네, 동지. 이제야 서로 얼굴을 알아보는군.",
	"동지! 깨어난 눈으로 보니 이 병원도 좀 달라 보이지?",
	"어이, 동지. 후드는 이제 필요 없겠어. 우린 같은 걸 봤으니까.",
]
const WEIRD_FRIEND_TALK := [
	"동지, 오늘도 순서만 따르고 있진 않겠지?",
	"규칙은 지키되, 규칙을 의심하는 건 잊지 마, 동지.",
	"저장되지 않는 순간을 알아챈 건 동지뿐이었어.",
	"이 세계가 멍청하다는 걸 아는 것만으로도, 동지는 반쯤 나온 거야.",
	"열심히만 하던 시절이 그립진 않겠지, 동지?",
]
const WEIRD_FRIEND_REFUSE := [
	"하하, 동지. 그 옷은 여전히 안 입어. 알잖아?",
	"동지라도 그건 안 돼. 난 찍히러 온 게 아니거든.",
	"손 치우게, 동지. 날 보낼 곳은 이관 버튼이 알고 있어.",
]
const WEIRD_FRIEND_BYE := [
	"역시 동지야. 정답을 알고 있군.",
	"또 보세, 동지.",
	"그래, 그거야. 다음에 또 들르지, 동지.",
]

# ------------------------------------------------------------------ 아침 브리핑 (강화일, 내용은 제안)
## 날짜는 달력 일차 = 2월 날짜 (강화일 1·2·3·4·5·9·11·15·19·24·25일 + 날짜 이벤트 17·22·23일, 마지막 근무 26일). 2026-12-20 근무 20일로 날짜를 옮기고 17·25일은 새로 씀
const BRIEFINGS := {
	1: {"who": "사수 선배 방사선사", "title": "첫 출근", "line": "환자 들어오면 무조건 옷부터 갈아입혀. 그게 첫 번째야. 이 자석은 꺼지는 날이 없어. 문 넘는 건 전부 의심해.",
		"points": ["환자가 오면 무조건 검사복 환복부터! 환자를 빠르게 두 번 누르면 갈아입힙니다. 일상복 그대로 넣으면 통째로 박살나요", "그다음 금속 찾기: A/D나 옆으로 끌어서 돌리고, 휠(두 손가락)로 확대. 금속은 눌러서 빼기", "검사복 속은 트레이의 돋보기를 끌어다 대면 보여요. 배꼽에 피어싱을 숨기고 오는 환자가 꽤 있습니다", "다 됐으면 보드판 아래 [촬영] (키보드 1). 촬영하는 동안에도 근무 시간은 흐릅니다", "엉뚱한 곳을 누르면 급여 패널티. 두 번이면 환자가 화나서 나갑니다"]},
	2: {"who": "사수 선배 방사선사", "title": "환복으로 안 사라지는 것", "line": "옷 갈아입었다고 끝 아니야. 머리 속, 귀 뒤, 입. 그리고 검사복 안쪽. 책상의 돋보기, 오늘은 더 바빠질 거야.",
		"points": ["실핀, 피어싱, 보청기는 확대해서 찾기", "50대 이상 환자의 입이 자꾸 꾸물거리면 틀니. 입가를 눌러 빼기", "책상의 돋보기를 끌어다 환자 위에 대면 검사복 속이 보이고, 렌즈 안의 물건을 눌러 뺄 수 있어요. 오늘부터는 환자마다 물건이 더 많습니다", "검사복 주머니와 배꼽도 꼭 확인하기"]},
	3: {"who": "접수 문진 간호사", "title": "문진표와 피부에 붙은 것", "line": "환자분이 '없어요' 체크해도 믿지 마세요. 팔 걷어 보면 꼭 하나씩 붙어 있어요. 문신은 떼는 게 아니라 식히는 거예요.",
		"points": ["보드판에 문진표가 추가됩니다 (Tab 으로 서류 넘기기)", "약물 패치, 혈당측정기, 심전도 패드는 눌러서 떼기", "크고 짙은 문신은 책상의 찬 물수건을 끌어다 문신 위에 놓기. 문신은 그대로 남고 젖어서 반짝입니다", "작거나 옅은 문신, 반영구 화장은 그대로 둬도 됩니다. 검사복 속 문신은 돋보기를 대 둔 채 렌즈 안에 물수건을 놓기"]},
	4: {"who": "영상의학과 전문의", "title": "몸속 이식물과 안전 라벨", "line": "찍을지 말지 최종 책임은 내가 져. 근데 카드 확인은 네 손이야. 금속이라고 다 돌려보내면 그것도 사고고.",
		"points": ["보드판에 이식물 카드가 추가되고, [진료과로 이관] 버튼(키보드 2)이 켜집니다", "카드가 MR Safe / MR Conditional 이면 촬영", "MR Unsafe, 확인 불가, 카드 없음이면 이관", "찍어도 되는 환자를 이관하면 그것도 차감입니다"]},
	5: {"who": "심장기기 간호사와 의학물리학자", "title": "전기로 움직이는 이식기기", "line": "박동기, 인공와우, 자극기. 카드에 Conditional이라 써 있어도 조건이 맞는지는 만든 회사만 알아요. 전화 한 통이면 됩니다.",
		"points": ["[장비회사 콜] 버튼(키보드 3)이 켜집니다. 전기로 움직이는 기기의 카드가 MR Conditional이면 전화로 확인", "된다고 하면 촬영, 안 된다고 하면 이관. 전화 없이 결정하면 맞아도 패널티", "카드가 없거나 MR Unsafe, 리드선만 남은 경우는 전화 없이 바로 이관", "전기 없는 이식물은 어제처럼 카드로 판단"]},
	9: {"who": "MR 안전 책임자", "title": "숨은 과거력과 엑스레이", "line": "직업 칸 한 줄이 제일 무서워. 용접, 연마, 군대. 그런데 글만 보고 돌려보내진 마. 책상에 열람 모니터 놨으니까 사진으로 확인해. 사진은 거짓말 안 해.",
		"points": ["책상의 엑스레이 열람 모니터를 누르면 그 환자의 사진이 뜹니다. 다시 누르거나 다른 곳을 누르면 꺼져요", "파편 이력(눈 쇳가루·총상·폭발·산탄·파편상)이나 금속 직업(용접·연마 등)이 보이면 사진 확인. 하얀 점이 보이면 이관, 깨끗하면 촬영", "이런 환자를 사진 한 번 안 보고 결정하면 결과가 맞아도 패널티", "무해한 과거력이 많이 섞입니다. 끝까지 읽기"]},
	11: {"who": "영상의학과 전문의와 조영제 담당 간호사", "title": "조영제, 임신, 폐소공포증", "line": "오더지에 '조영'이 있으면 결과지부터. 숫자 하나 보는 데 3초면 돼.",
		"points": ["보드판에 결과지가 추가됩니다", "조영 검사인데 eGFR 30 미만, 투석, 조영제 아나필락시스면 이관", "임신 중이거나 임신 가능성 모름이면 이관 (수유 중은 촬영)", "진정이 필요한 심한 폐소공포증은 이관 (가벼우면 촬영)"]},
	15: {"who": "병원장 (실적 회의)", "title": "서류를 의심하기", "line": "자격증도 AI로 따는 세상이야. 서류라고 다 진짜겠어? 실적은 사고 안 낸 사람 거야.",
		"points": ["이식물 카드의 이름, 생년월일, 모델명을 차트와 대조", "하나라도 안 맞거나 위조 표시가 있으면 카드가 없는 것으로 봅니다", "카드가 무효면 전기 없는 이식물도 이관"]},
	17: {"who": "MR 안전 책임자", "title": "딸려 오는 장비", "line": "환자만 보지 마. 옆에 끌고 온 것도 봐. 산소통, 휠체어, 링거 폴대. 쇠로 된 건 저 방에서 대포알이야. 문 앞에서 MRI용으로 바꿔.",
		"points": ["오늘부터 산소통·휠체어·링거 폴대를 끌고 오는 환자가 있습니다", "은색·회색 철제 장비는 눌러서 MRI용으로 바꾸기. MRI용은 흰 몸체에 청록 포인트, MR 스티커가 붙어 있어요", "처음부터 MRI용을 끌고 온 환자는 그대로 두면 됩니다. 눌러도 패널티는 없어요", "철제 장비를 그대로 두고 촬영하면 장비가 자석으로 날아가 환자째 박살 + 징계"]},
	19: {"who": "의학물리학자", "title": "장비 세기와 날짜", "line": "오늘부터 방이 두 개야. 1.5T 방, 3T 방. 카드에 적힌 숫자가 방 숫자보다 작으면 못 들어가. 그리고 갓 시술한 사람은 날짜를 세어 봐.",
		"points": ["보드판 오른쪽 위 쪽지에 오늘 날짜와 오늘 장비(1.5T 또는 3T)가 붙습니다", "카드 조건이 '1.5T 장비까지'인데 오늘 장비가 3T면 이관. '3T 장비까지'면 어느 방이든 촬영", "스텐트·판막·필터 카드에 '시술 6주 뒤부터'가 있으면 과거력의 시술 날짜를 확인. 6주(42일)가 안 됐으면 이관", "금속이라고 겁먹고 다 이관하지 마세요. 조건이 맞는 이식물은 찍는 게 정답이고, 오늘부터 그런 환자가 늘어납니다"]},
	22: {"who": "의학물리학자", "title": "장비 점검 날", "line": "3T 방이 오늘 점검이야. 하루 종일 1.5T 하나로 버텨. 낮은 장비라고 안심하지 마. 3T에서만 시험한 물건은 1.5T에 넣으면 안 돼.",
		"points": ["오늘은 3T 장비가 점검 중이라 하루 종일 1.5T 만 씁니다 (보드판 쪽지에 '3T 점검 중')", "카드 조건이 '3T 장비에서만'이면 1.5T 에서는 시험한 적이 없는 것. 오늘은 이관", "'1.5T 장비까지', '3T 장비까지' 카드는 오늘 촬영해도 됩니다", "앞으로도 1.5T 인 날에는 '3T 장비에서만' 카드를 이관하세요"]},
	23: {"who": "접수 창구 팀장", "title": "기다리다 지친 환자", "line": "대기실이 꽉 찼어요. 한 사람 붙잡고 30초 넘기면 그냥 나가 버려요. 그리고 그 민원은 전부 선생님 징계로 와요.",
		"points": ["오늘부터 환자 한 명을 30초 넘게 붙잡으면 화내며 나갑니다", "나간 환자는 징계 1회 + 급여 차감 (두 번 잘못 만져 나간 환자와 같은 크기)", "20초가 지나면 환자가 재촉하고, 얼굴 옆에 남은 초가 빨갛게 뜹니다", "시간은 걸어 들어온 뒤부터 촬영·이관을 누를 때까지 셉니다. 일시 정지 중에는 멈춰요"]},
	24: {"who": "MR 안전 책임자", "title": "종합 시험", "line": "지금까지 배운 게 한 환자한테 한꺼번에 와. 겁나 보이는 것투성이지. 근데 하나씩 따져 보면 절반 넘게는 찍어도 되는 사람이야. 다 돌려보내는 건 판단이 아니라 도망이고.",
		"points": ["한 환자에게 이식물 카드, 파편 이력, 조영, 날짜 조건이 여러 개 겹쳐서 옵니다", "하나씩 확인해서 걸리는 것이 하나라도 있으면 이관, 전부 통과하면 촬영", "찍어도 되는 환자가 절반이 넘습니다. 괜히 이관하면 그만큼 차감", "어제처럼 30초가 넘으면 환자가 나갑니다. 순서 추천: 환복·금속 → 카드(등급·세기·날짜·위조) → 전기 기기면 전화 → 파편 이력이면 사진 → 조영이면 결과지"]},
	25: {"who": "병원장", "title": "원장이 지켜본다", "line": "인사고과가 코앞이야. 오늘부터는 내가 직접 돌아볼 거네. 내 손님도 좀 오실 거고, 쪽지도 좀 붙여 둘 거야. 평소처럼 하게. 평소처럼.",
		"points": ["원장이 근무 중에 지나가며 한마디씩 합니다", "원장의 VIP 환자: 원장이 서류 볼 것 없이 찍으라고 재촉합니다. 판정은 평소 그대로예요. VIP 일수록 차트를 끝까지 보세요", "원장의 쪽지: 보드판에 붉은 쪽지로 엉뚱한 지시가 붙습니다. 따르다 사고가 나면 차감과 징계는 내 몫, 무시하면 원장이 투덜대고 끝", "내일이 마지막 근무일입니다. 근무 평가는 누적 소득과 패널티 횟수로 정해집니다"]},
	26: {"who": "인사팀", "title": "마지막 근무", "line": "오늘이 마지막 근무일입니다. 평소처럼 하시면 됩니다. 평소처럼요.",
		"points": ["끝나면 급여명세서와 함께 근무 평가가 나옵니다"]},
}

# ------------------------------------------------------------------ 가이드 매뉴얼 (출근일 기준 해금)
## 방사선사 모드 첫 판 안내: 조작법이 아니라 이 모드가 어떤 모드인지만 (2026-12-06 사용자)
const RADIO_GUIDE := {"who": "영상의학과 실장", "title": "실적만 봅니다", "line": "여기선 며칠 버텼는지 아무도 안 물어봐. 얼마 벌었는지만 남아.",
	"points": ["처음부터 모든 기믹이 열린 마지막 날 난이도", "랭킹은 모은 월급으로만 매겨집니다", "일시 정지 중에도 시간이 흐르고, 저장은 없습니다", "징계 1회 또는 불필요 이관 3회면 그대로 끝", "환자 한 명을 30초 넘게 붙잡으면 화내며 나갑니다. 그것도 징계예요", "5일마다 보수교육비 10만 원. 내고 나서 0원 이하면 그대로 끝"]}

## 2026-12-14 사용자: "설명이 너무 복잡하고 어렵다 … 쉽게 설명하는 것도 필요" → 쪽마다 쉬운 말 한 줄 요약("sum")을 맨 위에 두고,
## 어디·어떻게·놓치면은 [자세히]를 눌렀을 때 펼쳐짐 (새로 열린 쪽은 펼친 채로). 문장은 Claude 가 다시 씀.
## {rent1} {rentN} {bribe} 는 manual_screen 이 지금 금액으로 바꿔 넣음.
const MANUAL := [
	{"stage": 0, "title": "검사복 환복", "sum": "환자가 오면 무조건 옷부터! 두 번 눌러 검사복으로 갈아입힙니다.",
		"where": "환자 몸 아무 데나", "how": "빠르게 두 번 누르기 (더블클릭·두 번 터치). 다른 일보다 먼저 합니다", "miss": "일상복 그대로 촬영하면 온몸이 박살 + 징계"},
	{"stage": 0, "title": "보이는 금속", "sum": "몸에 걸친 금속은 눌러서 뺍니다.",
		"where": "손목, 손가락, 목, 귀, 얼굴, 머리, 발목", "how": "A/D 로 돌려 보고 휠로 확대해서 찾기. 뒷모습도 꼭 보기", "miss": "금속이 자석에 끌려가 그 부위가 뜯겨 나감"},
	{"stage": 0, "title": "촬영", "sum": "환복하고 금속을 다 뺐으면 [촬영]. 키보드 1.",
		"where": "보드판 아래 버튼", "how": "어두운 버튼은 아직 쓸 일이 없는 버튼. 촬영하는 동안에도 근무 시간은 흐릅니다", "miss": "남은 금속이 있으면 그 부위 파괴 + 징계"},
	{"stage": 0, "title": "잘못된 터치", "sum": "아무 데나 누르면 안 됩니다. 금속만 누르세요.",
		"where": "금속이 없는 몸, 검사복", "how": "한 번은 급여 차감. 같은 환자를 두 번 잘못 누르면 환자가 나가고 징계", "miss": "징계 10회면 감옥"},
	{"stage": 0, "title": "돋보기", "sum": "검사복 속은 돋보기를 대면 보입니다. 공짜예요.",
		"where": "가운데 트레이의 돋보기", "how": "끌어다 환자 위에 대고, 렌즈 안에 보이는 금속을 눌러 빼기. 트레이 근처에 놓으면 제자리로", "miss": "검사복 속 금속이 그대로 들어감"},
	{"stage": 0, "title": "조작", "sum": "A/D 돌리기 · 휠 확대 · 1 2 3 버튼 · Tab 서류 넘기기.",
		"where": "키보드와 마우스", "how": "A/D·옆으로 끌기 = 돌리기 / 휠·Q·E = 확대 / 확대 중 W·S = 위아래 / 1 촬영 · 2 진료과로 이관 · 3 장비회사 콜 / Tab·Shift+Tab = 보드판 서류 넘기기", "miss": "-"},
	{"stage": 0, "title": "숙소 임대료", "sum": "일한 날마다 숙소 임대료가 빠집니다. 통장이 마이너스가 되면 해고.",
		"where": "급여명세서", "how": "일급을 받자마자 빠짐 (쉬는 주말은 없음). 1일차 {rent1}에서 마지막 날 {rentN}까지 조금씩 오름", "miss": "출근할 때 누적 소득이 0원 밑이면 조기 해고 (처음 3근무일은 수습 기간이라 봐줌)"},
	{"stage": 0, "title": "원장 뇌물", "sum": "징계가 쌓였으면 돈으로 지울 수 있습니다.",
		"where": "급여명세서의 [징계 1회 지우기] 버튼", "how": "{bribe}을 낼 때마다 징계가 1회 줄어듭니다. 돈만 있으면 몇 번이든", "miss": "징계가 10회가 되면 감옥"},
	{"stage": 1, "title": "숨은 금속", "sum": "작은 금속은 숨어 있습니다. 확대해서 찾으세요.",
		"where": "머리카락 속, 귀 뒤, 코·눈썹·입술, 검사복 주머니, 배꼽", "how": "확대해서 찾고 눌러 빼기. 검사복 속(배꼽 등)은 돋보기로", "miss": "그 부위 파괴"},
	{"stage": 1, "title": "틀니", "sum": "입이 꾸물거리는 어르신은 틀니. 입가를 눌러 뺍니다.",
		"where": "50대 이상 환자의 입", "how": "차트에는 적혀 있지 않음. 입이 몇 초마다 꾸물거리면 입가를 누르기", "miss": "입 부위 파괴"},
	{"stage": 2, "title": "피부에 붙은 것", "sum": "피부에 붙인 패치와 센서는 떼고 찍습니다.",
		"where": "팔뚝, 등, 귀 뒤, 가슴, 배 (검사복 속은 돋보기)", "how": "눌러서 떼기. 문진표에 '아니오'라고 해도 붙어 있을 수 있음", "miss": "패치 속 금속 막이나 센서가 뜨거워져 화상"},
	{"stage": 2, "title": "문신", "sum": "크고 짙은 문신에는 찬 물수건을 끌어다 놓습니다. 문신은 그대로, 젖어서 반짝이면 끝.",
		"where": "팔, 위팔, 등, 가슴, 목, 종아리 (검사복 속은 돋보기)", "how": "가운데 칸의 찬 물수건을 꾹 눌러 끌어다 문신 위에 놓기. 검사복 속 문신은 돋보기를 대 둔 채 렌즈 안에 놓기. 짙은 잉크에는 금속 성분이 들어 있어 촬영 중에 뜨거워질 수 있어 식혀 둠. 작거나 옅은 문신, 반영구 화장은 그대로 둬도 됨 [게임 단순화]", "miss": "화상"},
	{"stage": 3, "title": "이식물 카드", "sum": "몸속 금속은 카드를 봅니다. Safe·Conditional 은 촬영, Unsafe·확인 불가·카드 없음은 이관.",
		"where": "보드판 [이식물 카드] 장 (Tab 으로 넘김)", "how": "과거력에 수술·시술이 있으면 카드 확인. 금속이라고 다 못 찍는 것이 아님: 카드가 괜찮으면 촬영", "miss": "잘못 찍으면 그 부위 파괴. 괜히 이관하면 불필요 이관 1.1배 차감"},
	{"stage": 3, "title": "진료과로 이관", "sum": "찍으면 안 되는 환자는 [진료과로 이관]. 키보드 2.",
		"where": "보드판 아래 버튼", "how": "맞게 이관하면 촬영과 똑같이 수당을 받음", "miss": "찍어도 되는 환자를 이관하면 1.1배 차감"},
	{"stage": 4, "title": "전기 이식기기", "sum": "전기로 움직이는 기기는 장비회사에 전화부터. 키보드 3.",
		"where": "과거력의 박동기·제세동기·인공와우·자극기·약물 펌프·션트", "how": "카드가 MR Conditional 이면 [장비회사 콜]. 된다고 하면 촬영, 안 된다고 하면 이관. 카드가 없거나 MR Unsafe, 리드선만 남은 경우는 전화 없이 바로 이관 [게임 단순화]", "miss": "기기 폭발. 전화를 건너뛰면 결과가 맞아도 패널티"},
	{"stage": 5, "title": "숨은 과거력과 엑스레이", "sum": "파편 이력이나 금속 직업이 보이면 모니터로 사진 확인. 하얀 점은 이관, 깨끗하면 촬영.",
		"where": "과거력, 직업 칸, 책상의 엑스레이 열람 모니터", "how": "눈 쇳가루·총상·폭발·산탄·파편상 이력이나 용접·연마 같은 직업이면 모니터를 눌러 사진 보기. 글이 아니라 사진이 정답. 무료 [게임 단순화]", "miss": "파편 부위 파괴. 사진이 깨끗한데 이관하면 불필요 이관. 사진을 안 보고 결정하면 결과가 맞아도 패널티"},
	{"stage": 6, "title": "조영제와 몸 상태", "sum": "오더에 '조영'이 있으면 결과지의 eGFR 숫자 확인. 30 미만이면 이관.",
		"where": "검사 요청서(조영 여부), 결과지, 문진표", "how": "조영 검사 + (eGFR 30 미만 / 투석 중 / 조영제 아나필락시스) = 이관. 임신 중·임신 가능성 모름·진정이 필요한 심한 폐소공포 = 이관. 수유 중·가벼운 폐소공포·가벼운 두드러기는 촬영", "miss": "의료 사고 (파괴와 같은 처리)"},
	{"stage": 7, "title": "서류 의심", "sum": "카드의 이름·생년월일·모델명이 차트와 다르면 가짜. 가짜 카드는 없는 카드, 즉 이관.",
		"where": "이식물 카드와 검사 요청서", "how": "하나라도 다르거나 AI 생성 표시, 엉뚱한 사진이면 카드 무효", "miss": "그 부위 파괴"},
	{"stage": 8, "title": "장비 세기 (1.5T / 3T)", "sum": "카드 조건과 오늘 장비 세기가 안 맞으면 이관.",
		"where": "보드판 오른쪽 위 쪽지(오늘 장비), 이식물 카드의 조건 줄", "how": "오늘 장비가 3T 인데 카드가 '1.5T 장비까지'면 이관. '3T 장비까지'면 어느 장비든 촬영. 22일차부터는 '3T 장비에서만' 카드도 나옴: 오늘 장비가 1.5T 면 이관, 3T 면 촬영", "miss": "그 부위 파괴 (당기는 힘과 발열이 시험한 범위를 넘음)"},
	{"stage": 8, "title": "시술 후 대기 기간", "sum": "스텐트·판막·필터는 시술하고 6주가 지나야 찍습니다.",
		"where": "과거력의 시술 날짜, 쪽지의 오늘 날짜, 카드의 조건 줄", "how": "카드에 '시술 6주 뒤부터'가 있고 시술 날짜가 6주(42일) 안이면 이관. 6주가 지났거나 연도만 적힌 오래된 시술은 촬영 [게임 단순화]", "miss": "그 부위 파괴"},
	{"stage": 8, "title": "과잉 거절 함정", "sum": "금속이라고 다 이관하면 손해. 카드가 괜찮고 조건이 맞으면 찍습니다.",
		"where": "이식물 카드", "how": "인공 관절, 척추 나사, 심장판막, 스텐트, 구리 자궁내 장치처럼 무서워 보여도 카드가 Safe·Conditional 이고 조건이 맞으면 촬영이 정답", "miss": "불필요 이관 차감"},
	{"stage": 9, "title": "종합 시험", "sum": "한 환자에 여러 가지가 겹칩니다. 하나라도 걸리면 이관, 다 통과하면 촬영.",
		"where": "차트 전체", "how": "순서 추천: 환복·금속 → 카드(등급·세기·날짜·위조) → 전기 기기면 전화 → 파편 이력이면 사진 → 조영이면 결과지. 겁나 보여도 찍어도 되는 환자가 절반이 넘음", "miss": "걸리는 것을 놓치면 그 부위 파괴, 괜히 이관하면 불필요 이관 차감"},
	{"stage": 8, "day": 22, "title": "장비 점검 날", "sum": "22일차는 3T 장비 점검 날. 하루 종일 1.5T 만 씁니다.",
		"where": "보드판 오른쪽 위 쪽지 ('3T 점검 중'), 이식물 카드의 조건 줄", "how": "'3T 장비에서만' 카드는 1.5T 에서 시험한 적이 없으니 이관. '1.5T 장비까지'·'3T 장비까지' 카드는 촬영", "miss": "그 부위 파괴"},
	{"stage": 8, "day": 23, "radio": true, "title": "기다리다 지친 환자", "sum": "23일차부터(방사선사 모드는 늘) 한 명을 30초 넘게 붙잡으면 화내며 나갑니다.",
		"where": "환자 얼굴 옆 (20초부터 남은 초가 빨갛게 뜸)", "how": "걸어 들어온 뒤부터 촬영·이관을 누를 때까지 셈. 출근 모드는 일시 정지 중에 멈추고, 방사선사 모드는 계속 흐름. 장비회사 통화 시간도 들어감", "miss": "환자 퇴장 + 징계 1회 + 급여 1.3배 차감"},
	{"stage": 7, "day": 17, "radio": true, "title": "딸려 오는 장비", "sum": "철제 산소통·휠체어·링거 폴대는 눌러서 MRI용으로 바꿉니다.",
		"where": "환자 오른쪽 옆에 같이 들어온 장비", "how": "은색·회색 철제 장비를 누르면 MRI용(흰 몸체, 청록 포인트, MR 스티커)으로 바뀜. 처음부터 MRI용이면 그대로 두기. 눌러도 패널티 없음", "miss": "장비가 자석으로 날아가 환자째 박살 + 징계 (신체 파괴와 같은 2배 차감)"},
	{"stage": 10, "title": "원장 등장", "sum": "원장이 지켜봅니다. 판정 규칙은 그대로, 압박과 엉뚱한 지시만 늘어납니다.",
		"where": "근무 화면 왼쪽 아래", "how": "원장이 지나가며 한마디씩 함. 신경 쓰지 말고 하던 대로", "miss": "-"},
	{"stage": 10, "title": "원장의 VIP 환자", "sum": "원장이 빨리 찍으라고 재촉해도 판정은 차트대로. VIP 는 이관이 정답인 경우가 많습니다.",
		"where": "무대 위 금빛 '원장 VIP' 표, 원장 말풍선", "how": "평소와 똑같이 확인해서 걸리는 것이 있으면 이관, 전부 통과하면 촬영", "miss": "평소와 같음: 잘못 찍으면 파괴 + 징계, 괜히 이관하면 불필요 이관 차감"},
	{"stage": 10, "title": "원장의 쪽지", "sum": "붉은 쪽지의 지시는 무시하세요. 안전 절차가 먼저입니다.",
		"where": "보드판에 붙는 붉은 쪽지 (눌러서 뗌)", "how": "환복 생략, 금속 그대로, 이관 금지, 전화·엑스레이 금지 같은 지시가 옴. 따르지 않아도 원장이 투덜대기만 함", "miss": "쪽지대로 하다 사고가 나면 평소 그 실수의 차감·징계가 그대로"},
]

# ------------------------------------------------------------------ 스토리 (컷 그림: 사용자 제공 assets/story/story_<장면>.png, 없으면 코드 도트)
## 자막은 2026-12-10 사용자 요청으로 Claude 가 다시 씀 (확정 문장: 오프닝 마지막 줄, 이상한 캐릭터 대사 3개는 그대로)
const OPENING := [
	{"scene": "news", "text": "속보. AI가 대신 치른 시험으로 딴 면허가 3만 건. 책임지겠다는 사람은 0명."},
	{"scene": "lobby_fake", "text": "가운은 누구나 입을 수 있는 세상. 사람들은 면허 대신 숫자를 믿기 시작했다. 실적이라는 숫자를."},
	{"scene": "director_graph", "text": "\"우리 병원은 실적만큼 드립니다. 그래프는 거짓말을 안 하거든요.\" 좋아, 증명해 보지 뭐."},
	{"scene": "gate", "text": "진짜 면허를 쥐고 첫 출근. 이건 내가 제대로 인정받는 '방사선사'가 되기까지의 이야기이다."},
]

## 엔딩 4컷 (장면: 사용자 확정 / 제목·자막: 2026-12-10 Claude 가 새로 씀)
const ENDINGS := {
	"home": {"title": "명패와 집문서", "cuts": [
		["podium", "박수 소리가 MRI 소음보다 크게 울렸다. 드디어, 제대로 인정받는 방사선사."],
		["office_plate", "책상 위에 '파트장' 명패가 놓였다. 의자가 이렇게 푹신할 줄이야."],
		["home_family", "월급으로 산 건 집이었는데, 들어 있던 건 웃음소리였다."],
		["mentor", "이제 직접 찍진 않는다. 대신 신입들에게 가르친다. \"자, 금속부터 찾는 거야.\""]]},
	"luxury": {"title": "오션뷰와 고소장", "cuts": [
		["party", "실적은 와인이 되고, 위스키가 되고, 끝나지 않는 파티가 되었다."],
		["blank_face", "샴페인 거품 사이로 양심이 살짝 찔렀다. 못 들은 척했다."],
		["ocean_view", "공허함은 오션뷰로 덮었다. 바다는 넓었고, 와인은 비쌌다."],
		["lawsuits", "대리석 식탁 위 고소장들은 오늘도 개봉을 기다린다. 내일 읽지 뭐."]]},
	"promo": {"title": "승진, 그리고 바하마", "cuts": [
		["board_fist", "게시판에 붙은 승진 공고. 내 이름이다. 주먹이 먼저 반응했다."],
		["friends", "고기는 내가 샀다. 다들 그래서 더 기뻐하는 것 같았다."],
		["plaque", "감사패까지 받았다. 방패 모양인 건, 아마 환자들을 지켜서겠지."],
		["beach", "그리고 바하마. 여긴 자기장도 금속 탐지도 없다. 병맥주 뚜껑만 빼고."]]},
	"decent": {"title": "넥타이를 다시 매는 아침", "cuts": [
		["board_rival", "승진 공고에 붙은 건 라이벌의 사진. 사진발까지 좋다. 얄밉게."],
		["dark_room", "불 꺼진 방에서 곱씹어 봤다. 아쉽다. 그래도 후회는 없다."],
		["phone_comfort", "띵동, 띵동. '고생했어', '다음엔 너야'. 메시지가 이불처럼 쌓였다."],
		["mirror_tie", "다음 인사고과까지 D-365. 넥타이를 고쳐 맨다."]]},
	"mom": {"title": "엄마, 명절에 갈게", "cuts": [
		["scolded", "원장님 목소리가 MRI 소음보다 컸던 날."],
		["chicken", "치킨 한 조각에 겨우 살아났는데, 엄마한테 문자가 왔다. '밥은 먹고 다니니?'"],
		["phone_tears", "'엄마 나 그만두고 싶'까지 쓰다가, 와르르 무너졌다."],
		["phone_resolve", "지우고 다시 썼다. \"엄마 나 할 수 있어! 명절에 내려갈게\""]]},
	"fired": {"title": "웃으며 건넨 권고사직", "cuts": [
		["rival_up", "{money}. 마지막 날까지 버텼지만 병원이 정한 최소 실적 {need}에는 못 미쳤다. 악수는 전부 라이벌 쪽으로 몰렸다."],
		["director_talk", "\"실적이 기준에 한참 모자라는군. 자네, 다른 직장을 알아보는 게 서로 좋지 않겠나?\" 웃으면서 하는 말이 제일 무섭다."],
		["bench_resume", "공원 벤치에서 이력서를 넘긴다. 경력란이 생각보다 짧다."],
		["weird_street", "\"한심한 놈. 다시 시작해보는 건 어때?\""]]},
	"jail": {"title": "수갑 찬 실적왕", "cuts": [
		["arrest", "징계가 쌓이고 쌓여 결국 수갑이 채워졌다. 금속인데, 빼 달라고 할 수도 없고."],
		["leaving", "동료들은 손을 흔들었고, 친구들은 등을 돌렸다."],
		["cell", "철창 속의 나날. 그러던 어느 날, 면회객이 왔다."],
		["weird_visit", "\"한심한 놈. 다시 시작해보는 건 어때?\""]]},
	"early": {"title": "출근보다 빠른 퇴근", "cuts": [
		["kicked", "{money}. 받은 수당보다 차감과 임대료가 더 많이 나간 것이다. 원장님은 적자 직원에게 설명 대신 구둣발을 줬다."],
		["walk_night", "갈 곳 없는 밤거리. 오늘따라 가로등이 유난히 밝다."],
		["bench_beer", "편의점 캔맥주 하나. 입사 축하주가 퇴사 기념주가 될 줄이야."],
		["weird_street", "\"한심한 놈. 다시 시작해보는 건 어때?\""]]},
	"early2": {"title": "치트키의 대가", "cuts": [
		["kicked_glasses", "안경을 낀 채로 걷어차였다. 사유는 '부정행위'. 다 보였는데, 이건 못 봤다."],
		["walk_night", "뭐든 보이는 안경을 쓰고도, 갈 길은 보이지 않았다."],
		["bench_beer_glasses", "캔맥주를 홀짝이며 생각했다. 내가 틀린 건가, 세상이 틀린 건가."],
		["shout", "\"세상 사람들은 왜 이렇게 멍청한 거야? 젠장!\""]]},
	"volunteer": {"title": "히든: 병원의 지박령", "cuts": [
		["aging", "월급날은 꼬박꼬박 왔는데 통장은 비어 있었다. 사진 속 나만 젊었다."],
		["ward_bed", "출퇴근 시간이 아까워서, 집을 빼고 병상으로 이사했다."],
		["endless_line", "\"다음 분~\" 대기 줄은 복도 끝까지, 아니 세상 끝까지 이어졌다."],
		["ghost", "사람들이 수군댄다. 밤이면 복도에 웃는 방사선사가 나온다고."]]},
	"dumbworld": {"title": "히든: 멍청이 월드에서 탈출", "cuts": [
		["smoking_area", "머릿속을 긁어 대는 이상한 기분. 병원 뒤 흡연장에 쭈그려 앉아 머리를 싸맸다."],
		["weird_smile", "\"그래. 너도 이제 깨달았구나?\""],
		["glasses_hand", "\"요령 없이 그저 '열심히'만 하는 게 왜 한심하다는 건지 말야.\""],
		["glasses_on", "두근거리는 손으로 안경을 썼다. 세상이 청록색으로 반짝였다."]]},
}

## 엔딩 컷. 해고 엔딩(매출 부족)은 왜 해고됐는지 숫자로 알려 줌 (2026-12-14 테스터: "엔딩에서 설명 더 필요").
## known = 방금 끝난 판이면 그 판의 누적 소득, 엔딩 기록에서 다시 볼 때는 숫자 없이
static func ending_cuts(id: String, total := 0, known := false) -> Array:
	var money := ""
	match id:
		"early":
			money = ("출근해 보니 누적 소득 %s" % _won(total)) if known else "출근해 보니 누적 소득이 0원 아래로 떨어져 있었다"
		"fired":
			money = ("최종 누적 소득 %s" % _won(total)) if known else "최종 누적 소득이 모자랐다"
	var out := []
	for c in ENDINGS[id]["cuts"]:
		out.append([c[0], str(c[1]).replace("{money}", money).replace("{need}", _won(END_DECENT))])
	return out


static func _won(n: int) -> String:
	var a := str(absi(n))
	var out := ""
	for i in a.length():
		if i > 0 and (a.length() - i) % 3 == 0:
			out += ","
		out += a[i]
	return ("-" if n < 0 else "") + out + "원"


## 스토리 곡 (2026-12-15 사용자 제공 12곡). 이야기 첫 컷의 장면으로 어느 이야기인지 알아냄 (첫 장면은 이야기마다 다름).
## 오프닝·엔딩 기록에서 다시 보기·자체 점검 어디서 틀어도 같은 곡이 나오게 컷만 보고 정함
static func story_bgm(cuts: Array) -> String:
	if cuts.is_empty():
		return ""
	var first = cuts[0]
	var scene := str(first.get("scene", "")) if first is Dictionary else str(first[0])
	if scene == str(OPENING[0]["scene"]):
		return "story_opening"
	for id in ENDINGS:
		if str(ENDINGS[id]["cuts"][0][0]) == scene:
			return "story_" + str(id)
	return ""


const ENDING_ORDER := ["home", "luxury", "promo", "decent", "mom", "fired", "jail", "early", "early2", "volunteer", "dumbworld"]

## 면책 문구 (기획서 원문, 맞춤법만 다듬음)
const DISCLAIMER := "이 게임 속 세계관은 어디까지나 픽션이며, 게임 속 판단 기준은 실제 지침을 단순화한 것입니다. 실제 검사는 각 병원의 안전 절차와 제품 라벨, 의료진의 판단을 따르세요. 게임을 실제 의료학적 근거로 활용해서는 안 됩니다."
const CREDITS := [
	"금속을 조심해!",
	"",
	"주요 근거",
	"ACR Manual on MR Safety (2024)",
	"ASTM F2503 (MR Safe / Conditional / Unsafe)",
	"HRS 2017 심장 이식기기 MRI 전문가 합의문",
	"FDA 금속 성분 경피 패치 권고 (2009)",
	"ACR·NKF 조영제와 신장 기능 합의",
	"대한자기공명기술학회 레벨 1 MRI 안전교육 (2025)",
	"",
	"폰트: Galmuri · Ark Pixel · Cubic 11 · GNU Unifont (SIL OFL 1.1) · PixelMplus (M+ FONTS LICENSE)",
]

## 만든 사람 (크레딧 이스터에그, 2026-12-10 사용자 문구 그대로)
const CREDIT_PEOPLE := [
	{"role": "자문 총괄", "name": "방사선사 곽키키", "front": "res://assets/credits/yejin_front.png", "back": "res://assets/credits/yejin_back.png",
		"desc": "프로 방사선사이자, 이 게임이 탄생할 수 있도록 최대의 지분을 가진 사람입니다. 많은 환자들이나 방사선사들이 안전한 촬영을 마칠 수 있도록 지금 이 순간에도 일선에서 부던히 노력하고 있습니다."},
	{"role": "개발 총괄", "name": "오락부장 곽소년", "front": "res://assets/credits/hyunwook_front.png", "back": "res://assets/credits/hyunwook_back.png",
		"desc": "세상을 즐겁게 살기 위해 항상 고민하고 사유하는 사람입니다. 돌아가지 않는 돌머리에서 아이디어를 있는 힘껏 쥐어 짜고, 발품까지 팔아 이상을 구현해내기 위해 목숨을 걸고 있습니다. 응원해주세요."},
]


# ------------------------------------------------------------------ 다듬기 묶음 (2026-12-11 사용자: 단골·접수 마감·콤보·오답 노트·도감·주말 요약·마지막 주)
## 아래 숫자와 문장은 따로 적지 않은 한 Claude 판단 (사용자 확인 전)

## 원장 등장: 근무일 D19(25일차, 단계 BOSS_STAGE)부터 긴장된 배경음 + 원장이 지나가며 한마디 (2026-12-20 근무 20일. 그 전: D17 = 19일차)
const FINAL_WEEK_D := 19
const DIRECTOR_EVERY := 3       # 환자 몇 명마다 한마디
const DIRECTOR_LINES := [
	"이번 달 실적, 자네한테 달렸어.", "인사고과가 코앞이야. 알지?", "사고만 치지 마. 사고만.", "옆 병원은 하루에 스무 명 찍는다던데.",
	"요즘 손이 좀 느려진 것 같은데?", "징계 기록, 내가 다 보고 있네.", "이제 며칠 안 남았어. 유종의 미를 거두게.", "승진 명단에 이름 올리고 싶지 않나?",
	"고소장 날아오면 자네 월급에서 까는 거 알지?", "(등 뒤에서 한참 지켜보다 말없이 지나간다)", "환자 회전율! 회전율이 생명이야.", "기계 값이 얼만지는 알고 일하나?",
]
const DIRECTOR_LAST_LINES := ["오늘이 평가 마지막 날이야.", "오늘 실적까지 보고 결정하겠네.", "마지막 날이라고 대충 하면 다 보여."]

## 하루 최대 인원: 그날 등장 인원의 2배를 받으면 접수 마감 (그날 근무 끝)
const DAY_CAP_MULT := 2

## 콤보 (2026-12-13 사용자 "콤보 혜택 강화"): 실수 없이 연속 5·10·13명째에 보너스, 15명째부터는 한 명마다 보너스.
## 대신 한 번에 받는 금액은 줄임: 그날 환자 1명분의 COMBO_BONUS_RATE (예전에는 5명마다 절반).
## 비율은 Claude 가 시뮬로 0.15 를 골랐다가 같은 날 사용자 확정 "20%하자" 로 0.2
const COMBO_MARKS := [5, 10, 13]
const COMBO_STREAK_FROM := 15
const COMBO_BONUS_RATE := 0.25    # 2026-12-15 사용자: 20% → 25%

## n명 연속일 때 보너스가 나오는지
static func combo_pays(n: int) -> bool:
	return n >= COMBO_STREAK_FROM or n in COMBO_MARKS


## 다음 보너스까지 몇 걸음째인지 (1부터. 소리가 한 음씩 올라가는 데 씀)
static func combo_step(n: int) -> int:
	var last := 0
	for m in COMBO_MARKS:
		if n > int(m):
			last = int(m)
	return maxi(1, n - last)
const COMBO_LINES := ["깔끔!", "정확!", "완벽!", "이 맛이지!", "손이 빠르다!"]

## 도감
const DEX_TITLE := "인간 금속 탐지기"       # 환자 전원(이상한 캐릭터·특수 캐릭터 제외) + 금속 전부 모으면 타이틀 화면에 붙는 히든 칭호
const DEX_EXTRA_ITEMS := [["denture", "틀니"], ["prosthesis", "의수"], ["cane", "지팡이"], ["collar", "금속 버클 목걸이"],
	["beardring", "금속 수염 링"], ["haircuff", "금속 헤어 커프"],
	["ribcoin", "갈비뼈 사이 동전"], ["ribkey", "갈비뼈에 건 열쇠"], ["ribphone", "갈비뼈 안 휴대폰"], ["colorlens", "빨간 컬러 렌즈"],
	["shuriken", "통나무에 박힌 수리검"], ["kunai", "통나무에 박힌 쿠나이"], ["tailring", "금속 꼬리 링"],
	["slimecoin", "점액 속 동전"], ["slimekey", "점액 속 열쇠"], ["slimepin", "점액 속 옷핀"]]
## 특수 캐릭터(101번~)와 그들만 가진 물건은 도감에 칸은 있지만 칭호 조건에서는 빠짐 (드물게 나와서, Claude 판단)
const DEX_BONUS_ITEMS := ["collar", "beardring", "haircuff", "ribcoin", "ribkey", "ribphone", "colorlens", "shuriken", "kunai", "tailring", "slimecoin", "slimekey", "slimepin"]

## 도감에 모을 금속 목록 [[id, 이름], …]
static func dex_items() -> Array:
	var out := []
	for it in ITEMS:
		out.append([str(it["id"]), str(it["name"])])
	out.append_array(DEX_EXTRA_ITEMS)
	return out


## 도감 상세 보기의 캐릭터 설명 (2026-12-18 사용자: "내가 직접 적는 설명"). 글은 사용자가 씀 → 여기서 지어내지 않음.
## scripts/data/dex_notes.json: {"01": "설명", "115": "설명", "ex_kiki": "설명", "weird": "설명"} (번호, 예외 캐릭터는 태그).
## 운영자 모드에서는 도감 상세 창에서 바로 써서 user://dex_notes.json 에 저장하고, 그 글이 게임에 든 글보다 먼저 보임.
## 출시판에는 그 파일의 내용을 scripts/data/dex_notes.json 에 옮겨 넣어야 모두가 읽음 (사용자 2026-12-18: 쓰는 사람은 운영자뿐, 읽는 건 모두).
const DEX_NOTES_PATH := "res://scripts/data/dex_notes.json"
const DEX_NOTES_USER := "user://dex_notes.json"
static var _dex_notes := {}
static var _dex_notes_user := {}
static var _dex_notes_loaded := false


static func dex_note_key(tag: String) -> String:
	return tag if EXCEPTION_NO.has(tag) else tag.get_slice("_", 0)


static func _dex_notes_ensure() -> void:
	if _dex_notes_loaded:
		return
	_dex_notes_loaded = true
	var built = JSON.parse_string(FileAccess.get_file_as_string(DEX_NOTES_PATH)) if FileAccess.file_exists(DEX_NOTES_PATH) else null
	# 운영자가 쓴 글은 저장 파일 안전장치(SaveFile)로 읽고 씀: 쓰다가 꺼져도 직전 글이 남음
	var mine = SaveFile.read(DEX_NOTES_USER) if SaveFile.exists(DEX_NOTES_USER) else null
	for pair in [[built, _dex_notes], [mine, _dex_notes_user]]:
		if pair[0] is Dictionary:
			for k in pair[0]:
				if pair[0][k] is String:
					pair[1][str(k)] = pair[0][k]


static func dex_note(tag: String) -> String:
	_dex_notes_ensure()
	var k := dex_note_key(tag)
	return str(_dex_notes_user.get(k, _dex_notes.get(k, "")))


## 운영자 모드에서 쓴 설명을 저장. 게임에 든 글과 같아지면(또는 둘 다 비면) 따로 적어 두지 않음
static func set_dex_note(tag: String, text: String) -> bool:
	_dex_notes_ensure()
	var k := dex_note_key(tag)
	text = text.strip_edges()
	if text == str(_dex_notes.get(k, "")):
		_dex_notes_user.erase(k)
	else:
		_dex_notes_user[k] = text
	return SaveFile.write(DEX_NOTES_USER, _dex_notes_user)


## 도감 상세 보기의 "등장": 그 캐릭터를 언제부터 만날 수 있는지 (2026-12-18, 항목 구성은 Claude 판단)
static func dex_appears(tag: String) -> String:
	if is_karma(tag):
		return "출근 모드 희귀"
	if is_special(tag):
		return "방사선사 모드 희귀"
	for wd in CAST_BY_WORKDAY.size():
		if CharLib.cast_pool(int(CAST_BY_WORKDAY[wd])).has(tag):
			return "출근 %d일차부터" % day_of_workday(wd + 1)
	return "방사선사 모드 전용"


## 글에서 찾는 말이 나오는 자리들 [[시작, 길이], …] (영문 대소문자 구분 없음, 겹치지 않게)
static func find_all(text: String, query: String) -> Array:
	var out := []
	query = query.strip_edges()
	if query == "":
		return out
	var from := 0
	while true:
		var i := text.findn(query, from)
		if i < 0:
			break
		out.append([i, query.length()])
		from = i + query.length()
	return out


## 찾은 자리를 파랗게 칠한 BBCode (RichTextLabel 용). 글 속의 [ 는 그대로 보이게 바꿈
static func highlight_bbcode(text: String, query: String, color: Color) -> String:
	var out := ""
	var at := 0
	for m in find_all(text, query):
		out += text.substr(at, int(m[0]) - at).replace("[", "[lb]")
		out += "[bgcolor=#%s][color=#ffffff]%s[/color][/bgcolor]" % [color.to_html(false), text.substr(int(m[0]), int(m[1])).replace("[", "[lb]")]
		at = int(m[0]) + int(m[1])
	return out + text.substr(at).replace("[", "[lb]")

## 키 안내 (설정 창)
const KEY_GUIDE := [
	["A / D  ·  ← / →", "환자 돌려 보기 (옆으로 끌어도 됨)"],
	["마우스 휠  ·  Q / E", "확대 / 축소 (두 손가락 벌리기)"],
	["W / S  ·  ↑ / ↓", "확대한 상태에서 위아래 이동"],
	["더블클릭 (두 번 터치)", "검사복으로 환복"],
	["클릭 (터치)", "금속 빼기 · 패치 떼기 · 문신 찬 물수건"],
	["돋보기 끌기", "검사복 속 보기. 렌즈 안을 눌러 뺌"],
	["1  ·  2  ·  3", "촬영 · 진료과로 이관 · 장비회사 콜"],
	["Tab  ·  Shift+Tab", "서류 다음 장 · 앞 장"],
	["Space  ·  화면 누르기", "자막 넘기기"],
	["ESC", "일시 정지 · 설정"],
]

## 오답 노트: 급여명세서 '오늘 놓친 것'을 누르면 나오는 실제 MRI 안전 지식 한 줄.
## 근거: ACR Manual on MR Safety(2024), ASTM F2503, FDA 경피 패치 권고(2009), HRS 2017, ACR·NKF 합의, 자석 속눈썹 연구(Slonimsky 외 2019), 서클렌즈 증례(BMC Med Imaging 2013). 게임용으로 줄인 설명
const WHY := {
	"projectile": "MRI 자석은 촬영하지 않을 때도 항상 켜져 있습니다. 자석에 끌리는 금속은 기계 쪽으로 날아가 흉기가 되기 때문에, 검사실에 들어가기 전에 모두 뺍니다.",
	"jewelry": "귀금속은 자석에 거의 끌리지 않아도, 전자기파에 뜨거워지거나 영상을 일그러뜨릴 수 있습니다. 재질을 하나하나 가릴 수 없으니 전부 빼는 것이 원칙입니다.",
	"device": "전자기기는 강한 자기장에서 고장 나고, 안에 든 배터리와 자석 부품이 끌려가거나 뜨거워질 수 있습니다. 시계·휴대폰·보청기는 검사실 밖에 둡니다.",
	"glasses": "안경테와 나사·경첩에는 자석에 끌리는 금속이 섞인 경우가 많습니다. 얼굴 바로 앞이라 머리 영상도 크게 일그러집니다.",
	"hairpin": "실핀과 머리핀은 대부분 강철입니다. 작아서 놓치기 쉽지만 자석에 가장 잘 끌려가는 물건 가운데 하나입니다.",
	"magnet": "자석이 든 물건은 MRI 자석에 강하게 끌립니다. 자석 속눈썹은 1.5T 실험에서도 세게 끌려가, 검사 구역에 들어가기 전에 떼도록 권고됩니다.",
	"patch": "붙이는 약 가운데 일부는 뒷면에 알루미늄 같은 금속 층이 있어, 촬영 중 뜨거워져 그 자리에 화상을 입힐 수 있습니다 (FDA 2009 권고). 검사 전에 떼고 끝나면 새것을 붙입니다.",
	"sensor": "연속혈당측정기와 인슐린 펌프는 대부분 제조사가 MRI 전에 떼도록 안내합니다. 강한 자기장에 기기가 망가지거나 값이 틀어질 수 있습니다.",
	"ecg": "일반 심전도 전극과 전선은 전자기파에 데워져 화상을 입힐 수 있습니다. 검사 중 감시가 필요하면 MRI 전용 전극을 씁니다.",
	"tattoo": "짙은 문신 잉크에는 산화철 같은 금속 안료가 들어 있기도 해서, 드물게 촬영 중 따끔거리거나 화상을 입습니다. 크고 짙은 문신에는 찬 물수건을 대고, 뜨거우면 바로 알리도록 안내합니다.",
	"denture": "틀니에는 금속 뼈대나 고리, 자석 부착 장치가 들어가기도 합니다. 영상을 일그러뜨리고 빠질 수도 있어 검사 전에 빼 둡니다.",
	"prosthesis": "의수·의족에는 금속 뼈대와 모터·배터리가 들어 있습니다. 검사실 밖에서 빼 두고 들어갑니다.",
	"cane": "일반 지팡이·휠체어·산소통은 MRI 사고에 자주 등장하는 물건입니다. 검사실 안에서는 자석에 끌리지 않는 MR 전용 장비로 바꿉니다.",
	"alien": "겉은 사람이어도 속은 다릅니다. 등 쪽 지퍼를 내려 거죽을 벗기고 본모습으로 찍어야 합니다. 지퍼는 검사복을 입힌 뒤 뒤로 돌려 돋보기로 보면 보입니다.",
	"robot": "몸 전체가 자석에 끌리는 강철이라 검사실 문턱도 넘으면 안 됩니다. 옷만 갈아입힌다고 달라지지 않으니 진료과로 이관해 다른 검사를 찾습니다.",
	"microchip": "동물등록 마이크로칩은 배터리 없는 작은 수동 RFID 칩입니다. MRI를 찍어도 번호는 그대로 읽히고 조직 손상도 거의 없다고 보고됐지만, 칩 주변은 영상이 넓게 지워져 바로 옆 부위(경추 등)는 판독할 수 없습니다. 조건을 확인하고, 칩 옆 부위 검사라면 진료과와 다른 방법을 상의합니다.",
	"collar": "가죽이나 천으로 된 물건도 버클·고리·징은 대부분 강철입니다. 벨트, 시곗줄, 목걸이 잠금쇠처럼 뒤쪽이나 안쪽에 숨은 금속 부속까지 돌려 보며 확인합니다.",
	"blade": "수리검·쿠나이 같은 날붙이는 강철입니다. 나무는 자석에 반응하지 않지만, 나무에 박힌 쇠는 자석 쪽으로 날아갑니다. 사람이 아니라 물건을 찍을 때도 금속은 전부 빼야 합니다.",
	"pocket": "동전·열쇠·휴대폰처럼 몸에 지닌 물건은 가장 흔히 놓치는 금속입니다. 열쇠와 동전은 자석 쪽으로 날아갈 수 있고 휴대폰은 고장 납니다. 검사실에 들어가기 전에 전부 꺼내 사물함에 둡니다.",
	"colorlens": "색이 들어간 미용 콘택트렌즈(서클렌즈)는 색소에 산화철 같은 금속 성분을 쓰기도 합니다. 눈 주변 영상을 일그러뜨리고 드물게 따갑거나 뜨거워질 수 있어, 검사 전에 빼도록 안내합니다.",
	"coil": "머리 코일은 머리를 감싸는 통 모양 수신 장치라 크기가 정해져 있습니다. 머리나 몸이 장비에 맞지 않으면 억지로 넣지 않고, 다른 코일이나 다른 검사를 쓸 수 있는지 진료과와 상의합니다.",
	"gown": "일상복에는 지퍼·단추·와이어와 주머니 속 물건이 숨어 있고, 금속 섬유가 든 기능성 옷은 화상을 일으킨 적이 있습니다. 그래서 주머니 없는 검사복으로 갈아입힙니다.",
	"card_none": "이식물은 제품마다 MRI 조건이 다릅니다. 제품명과 라벨(MR Safe / Conditional / Unsafe)을 확인할 수 없으면 찍지 않고 수술 기록부터 확인합니다.",
	"card_fake": "남의 카드나 모델명이 다른 카드는 아무것도 보증하지 못합니다. 같은 회사 제품도 모델에 따라 MRI 조건이 다릅니다.",
	"card_unsafe": "MR Unsafe 는 어떤 MRI 환경에서도 위험하다는 표시입니다 (ASTM F2503). 조건을 맞춰도 찍을 수 없습니다.",
	"card_unknown": "오래된 뇌동맥류 클립 가운데에는 자석에 끌리는 재질이 있고, 움직이면 뇌출혈로 이어질 수 있습니다. 재질이 확인되지 않으면 찍지 않습니다.",
	"no_record": "어떤 금속이 들어갔는지 모르면 안전하다고 볼 근거가 없습니다. 수술 기록이나 X선 사진으로 먼저 확인합니다.",
	"vendor_no": "MR Conditional 기기도 조건이 맞을 때만 안전합니다. 리드선 종류, 배터리 상태, 촬영 부위, 장비 세기 가운데 하나라도 어긋나면 찍지 않습니다.",
	"active": "박동기·자극기 같은 전기 이식기기는 자기장과 전자기파에 오작동하거나 리드선 끝이 뜨거워질 수 있습니다. 기기 없이 남은 리드선도 열을 모을 수 있어 진료과가 먼저 판단합니다.",
	"fragment": "몸속 금속 파편은 자기장에서 움직이거나 뜨거워질 수 있습니다. 특히 눈 속 쇳조각은 움직이면 실명할 수 있어, 금속 작업 이력이 있으면 눈 X선 사진부터 확인합니다. 책상의 엑스레이 열람 모니터에 하얀 점이 보이면 이관입니다.",
	"xray_skip": "파편 이력이나 금속 작업 이력은 '의심'일 뿐이라, 사진으로 확인하기 전에는 찍어도 되는지 돌려보내야 하는지 알 수 없습니다. 결과가 맞았더라도 확인 없이 내린 판단은 운이었을 뿐입니다.",
	"xray_clear": "파편이 다 빠졌거나 처음부터 남지 않았다면 MRI 를 찍을 수 있습니다. 과거력은 의심할 이유일 뿐이라, X선 사진에 금속이 보이지 않으면 돌려보내지 않고 촬영합니다.",
	"egfr": "신장 기능이 많이 떨어진 환자(eGFR 30 미만)에게 가돌리늄 조영제를 쓰면 드물게 신원성 전신 섬유증(NSF)이 생길 수 있습니다. 처방한 의사와 먼저 상의합니다.",
	"dialysis": "투석 환자는 가돌리늄 조영제가 몸에서 잘 빠져나가지 않습니다. 조영제 종류와 투석 일정을 진료과와 먼저 맞춥니다.",
	"allergy": "전에 조영제로 아나필락시스를 겪은 환자는 다시 겪을 위험이 높습니다. 조영 없이 찍을지, 다른 조영제를 쓸지는 의사가 정합니다.",
	"pregnant": "MRI 자체가 태아에게 해롭다는 증거는 없지만, 가돌리늄 조영제는 태반을 지나므로 꼭 필요할 때만 씁니다. 임신 중 검사는 의사가 득실을 따져 정합니다.",
	"preg_unknown": "임신 여부를 모르면 먼저 확인합니다. 조영제를 쓸지, 검사를 미룰지가 달라질 수 있습니다.",
	"claustro": "심한 폐소공포 환자는 검사 중 움직이거나 중단하게 됩니다. 진정제 처방이나 다른 검사 방법을 진료과와 상의합니다.",
	"skip_check": "MR Conditional 은 '조건을 지키면 안전'이라는 뜻입니다. 조건(장비 세기, 촬영 부위, 기기 설정)을 확인하지 않았다면 결과가 좋았어도 운이었을 뿐입니다.",
	"unneeded": "이관은 안전한 선택이지만 공짜가 아닙니다. 환자는 검사가 미뤄지고 진료과는 일이 늘어납니다. 카드가 MR Safe·Conditional 이고 서류가 맞으면 찍어도 됩니다.",
	"tesla": "MR Conditional 카드에는 '몇 T 장비까지'라는 조건이 붙습니다. 1.5T 에서만 시험한 이식물을 3T 에 넣으면 당기는 힘과 발열이 시험한 범위를 넘습니다. 장비 세기와 카드 조건을 꼭 견줘 보세요.",
	"recent": "자성이 약하게 있는 스텐트·필터·판막은 조직이 자라 들어와 단단히 자리 잡을 때까지(보통 6주쯤) 촬영을 미루기도 합니다. 요즘 제품은 바로 찍을 수 있는 것이 많아, 실제로는 제품 라벨을 따릅니다. [게임 단순화]",
	"tesla_low": "MR Conditional 조건은 시험한 장비에서만 보장됩니다. 3T 에서만 시험한 이식물은 1.5T 가 더 약하니 괜찮겠지 싶어도, 전자파 파장이 달라 리드선 끝이 오히려 더 뜨거워질 수 있습니다. 라벨에 없는 세기는 쓰지 않습니다.",
	"impatient": "MRI 대기는 길고 환자는 지칩니다. 안전 확인은 빼먹지 않되, 한 사람을 너무 오래 세워 두지 않도록 순서를 정해 빠르게 보는 것도 실력입니다. [게임 단순화]",
	"equip": "실제 MRI 사망 사고의 주범은 환자 몸의 금속보다 같이 들어온 장비입니다. 철제 산소통·휠체어·링거 폴대는 문턱을 넘는 순간 자석 쪽으로 날아갑니다(미사일 효과). 검사실에는 MR 표시가 붙은 비자성 장비만 들입니다.",
	"hotpack": "붙이는 핫팩 속에는 쇳가루가 들어 있습니다(쇳가루가 녹슬면서 열이 남). 쇳가루는 자석에 끌리고 영상을 일그러뜨리며, 촬영 중에 더 뜨거워져 화상을 입힐 수 있습니다. 옷 속에 붙여 두고 잊기 쉬우니 검사 전에 꼭 물어보고 뗍니다.",
	"touch": "환자 몸에 손을 대기 전에는 무엇을 왜 하는지 먼저 설명하고 동의를 구합니다. 금속 확인도 마찬가지입니다.",
}
const WHY_BY_NAME := {
	"검사복 환복 안 함": "gown", "카드 없음": "card_none", "카드 무효 (서류 불일치)": "card_fake", "카드 MR Unsafe": "card_unsafe",
	"카드 확인 불가": "card_unknown", "기록 없는 금속": "no_record", "장비회사 확인: 촬영 불가": "vendor_no", "전기 이식기기": "active",
	"몸속 금속 파편": "fragment", "조영 + 신장 기능 저하": "egfr", "조영 + 투석": "dialysis", "조영제 중증 알레르기": "allergy",
	"카드 조건 1.5T 까지 (오늘 장비 3T)": "tesla", "카드 조건 3T 장비에서만 (오늘 장비 1.5T)": "tesla_low", "30초 넘게 붙잡음 (환자 퇴장)": "impatient", "시술 후 6주가 안 됨": "recent",
	"임신": "pregnant", "임신 가능성 모름": "preg_unknown", "심한 폐소공포": "claustro", "장비회사 확인 누락": "skip_check",
	"불필요 이관": "unneeded", "불필요 이관 (엑스레이 깨끗)": "xray_clear", "엑스레이 확인 누락": "xray_skip", "잘못된 터치": "touch", "환자 퇴장": "touch", "틀니": "denture", "의수": "prosthesis", "지팡이": "cane", "금속 버클 목걸이": "collar",
	"장비회사 확인: 칩 옆 영상 판독 불가": "microchip",
	"금속 수염 링": "hairpin", "금속 헤어 커프": "hairpin", "온몸이 금속 (로봇)": "robot",
	"갈비뼈 사이 동전": "pocket", "갈비뼈에 건 열쇠": "pocket", "갈비뼈 안 휴대폰": "pocket", "빨간 컬러 렌즈": "colorlens",
	"머리가 머리 코일에 안 들어감": "coil", "사람 거죽을 쓴 채 촬영": "alien",
	"통나무에 박힌 수리검": "blade", "통나무에 박힌 쿠나이": "blade", "금속 꼬리 링": "jewelry",
	"점액 속 동전": "pocket", "점액 속 열쇠": "pocket", "점액 속 옷핀": "pocket",
	"철제 산소통을 그대로 들임": "equip", "철제 휠체어를 그대로 들임": "equip", "철제 링거 폴대를 그대로 들임": "equip",
}
const WHY_BY_ID := {"magbracelet": "magnet", "magnail": "magnet", "magtherapy": "magnet", "maglash": "magnet", "cgm": "sensor",
	"insulinpump": "sensor", "ecgpad": "ecg", "motion": "patch",
	"smartring": "device", "pearls": "collar", "pocketkeys": "pocket", "hotpack": "hotpack"}
const WHY_BY_SHAPE := {"watch": "device", "device": "device", "phone": "device", "glasses": "glasses", "headband": "hairpin", "clip": "hairpin",
	"pin": "hairpin", "lashes": "magnet", "tattoo": "tattoo", "patch": "patch"}

## 놓친 것의 이름 → 설명 한 줄 (없으면 "")
static func why_for(name: String) -> String:
	if WHY_BY_NAME.has(name):
		return WHY[WHY_BY_NAME[name]]
	for it in ITEMS:
		if str(it["name"]) == name:
			var key := str(WHY_BY_ID.get(str(it["id"]), WHY_BY_SHAPE.get(str(it.get("shape", "")), "jewelry")))
			return WHY[key]
	for l in LAYERED:
		if str(l["name"]) == name:
			return WHY["gown"]
	return ""
