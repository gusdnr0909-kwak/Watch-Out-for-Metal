#!/usr/bin/env python3
"""게임 글 번역 도구 (2026-12-18).

게임 코드는 한국어 글을 그대로 쓰고, 화면에 내보낼 때 scripts/ui/lang.gd 가 번역 파일에서 찾아 바꿉니다.
이 도구는 그 번역 파일을 관리합니다.

  python3 tools/i18n.py extract                 코드·데이터에서 한국어 글을 모아 assets/lang/text/source.json 을 새로 씀
  python3 tools/i18n.py check [locale..]        번역 파일 점검: 언어별 빠진 글 · 낡은 번역 · 오류(%d·%s 자리, 꺾쇠 태그, 남은 한글)
  python3 tools/i18n.py todo <locale>           그 언어에서 새로 번역할 글(빠진 것 + 낡은 것)을 JSON 으로 출력
  python3 tools/i18n.py pack <locale> <폴더> [묶음당 글 수] [core|lines]   새로 번역할 글을 번역 맡기기 좋은 묶음 파일로 나눠 씀
  python3 tools/i18n.py verify <locale> <묶음 파일> <번역 파일>   번역해 온 묶음 하나를 합치기 전에 점검
  python3 tools/i18n.py merge <locale> <파일..> 번역해 온 {"id": "번역"} 파일들을 그 언어 파일에 합침 (오류 있는 줄은 빼고 알려 줌)
  python3 tools/i18n.py prune                   더는 쓰이지 않는 번역을 언어 파일에서 지움

파일
  assets/lang/text/source.json   [{"id", "ko", "ctx", "was"?}]  id = 한국어 글의 sha1 앞 8자, ctx = 어디에 쓰이는 글인지
  assets/lang/text/<locale>.json {"id": "번역"}                  locale 은 assets/lang/flags.json 의 값 (en, ja, zh-Hans …)

글을 고치거나 더한 뒤의 순서: extract → check (언어별로 빠진 글·낡은 번역 수가 나옴) → todo/pack 으로 꺼내 번역 → merge → check.

글이 바뀌면 게임에서는 이렇게 됩니다
  - 새로 더한 글: 번역이 들어올 때까지 영어로, 영어도 없으면 한국어로 나옵니다 (게임이 멈추지 않음).
  - 조금 고친 글: id 가 바뀌지만 extract 가 "고치기 전 글"을 찾아 source.json 의 was 에 적어 둡니다.
    게임은 새 번역이 올 때까지 고치기 전 번역을 그대로 보여 주고, check 는 그 글을 '낡은 번역'으로 셉니다.
  - 지운 글: 번역 파일에 남아 있어도 쓰이지 않습니다. prune 으로 지웁니다.
"""
import difflib
import glob
import hashlib
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEXT_DIR = os.path.join(ROOT, "assets", "lang", "text")
SOURCE = os.path.join(TEXT_DIR, "source.json")
HAN = re.compile(r"[가-힣ㄱ-ㅎㅏ-ㅣ]")
SPEC = re.compile(r"%(?:\d+\$)?[-+0 ]*\d*(?:\.\d+)?[sdf]")
TAG = re.compile(r"\[/?[a-z]+[^\]\n]*\]")
NAMED = re.compile(r"\{[a-zA-Z][a-zA-Z0-9_]*\}")

# 화면에 나오지 않는 줄: 개발자용 출력
SKIP_CALLS = ("print(", "push_error(", "push_warning(", "assert(", "printerr(")
# 번역하지 않는 글: 파일 이름·경로 조각 등 (정확히 일치)
SKIP_EXACT = {"한국", "한국어", "원", "민수", "[머리 말고]", " [머리 말고]", "좁은", "전기", "%d년"}
SKIP_PART = ("res://", "user://", ".png", ".json", ".ogg", ".gd")
# 번역하지 않는 표: 다른 표의 글을 열쇠로만 쓰는 것, 위조 카드에 적을 이름을 지어내는 재료(화면에서는 로마자로 옮겨 적음)
SKIP_CONST = {"DECOY_AGE", "DECOY_SEX", "JOB_AGE", "SURNAMES", "GIVEN_M", "GIVEN_F", "RENAMED"}
# 코드에 한글 없이 적혀 있지만 번역이 필요한 틀
EXTRA = [
    ("%s원", "금액 (%s = 숫자, 예: 12,300). 한국 돈 '원'을 그 언어에서 쓰는 방식으로 (예: ₩%s)"),
    ("%s MRI", "차트의 검사 이름 (%s = 검사 부위, 예: 뇌 MRI). 그 언어의 MRI 약어와 어순으로"),
    # 같은 한국어가 뜻이 둘인 글: "갈래|글" 로 따로 번역 (코드에서는 Lang.t2(글, 갈래)). 번역에는 "갈래|" 를 넣지 않음
    ("직업|모델", "직업 이름: (패션·광고) 모델. 앞의 '직업|' 은 구분 표시라 번역에 넣지 않음"),
]
SKIP_FILES = {"scripts/ui/lang.gd"}      # 번역기 자신 (한글 조각은 규칙이지 화면 글이 아님)
# 짧아서 뜻이 갈리는 글에 붙이는 설명 (ctx 뒤에 덧붙음)
HINTS = {
    " · 3T 점검 중": "보드판 쪽지의 '장비 1.5T' 뒤에 붙는 말: 3T 장비는 점검 중. 아주 짧게, 맨 앞의 ' · ' 그대로",
    "%s 3T 점검": "상단 표시: '16일차 (화)' 뒤에 붙는 말, 3T 장비 점검 날. 아주 짧게",
    "3T 장비에서만": "이식물 카드의 조건 칸: 3T 장비에서만 촬영 가능 (1.5T 는 안 됨). '%s 장비까지' 와 짝이 되는 말, 짧게",
    "3T 장비 점검 중 · 오늘은 1.5T 만": "근무 화면 위 노랑·검정 경고 테이프의 글. 한 줄, 짧게",
    "%s  너무 오래 기다려 환자 퇴장 · 징계": "알림 한 줄: 앞의 %s 는 차감된 금액. 환자가 너무 오래 기다리다 나감 + 징계. 짧게",
    "월": "요일: 월요일 (아주 짧게, 예: Mon)", "화": "요일: 화요일 (아주 짧게)", "수": "요일: 수요일 (아주 짧게)", "목": "요일: 목요일 (아주 짧게)",
    "금": "요일: 금요일 (아주 짧게)", "토": "요일: 토요일 (아주 짧게)", "일": "요일: 일요일 (아주 짧게)",
    "여": "차트의 성별 칸: 여성 (한두 글자로, 예: F)", "남": "차트의 성별 칸: 남성 (한두 글자로, 예: M)",
    "우": "수술 부위: 오른쪽 (짧게, 예: R)", "좌": "수술 부위: 왼쪽 (짧게, 예: L)",
    "수컷": "차트의 성별 칸 (수인 환자)", "암컷": "차트의 성별 칸 (수인 환자)", "로봇": "차트의 성별 칸 (로봇 환자)",
    "예": "문진표 대답: 예", "아니오": "문진표 대답: 아니오", "모름": "문진표 대답: 모름", "조금": "문진표 대답: 조금",
    "아니요": "확인 창 버튼: 아니요", "키": "사람의 키 (신장)", "창": "화면 설정: 창 모드 (전체 화면의 반대)", "화면": "설정 항목 이름: 화면",
    "기록": "설정 항목 이름: 저장된 게임 기록", "등장": "도감: 이 캐릭터가 게임에 나오는 때", "검사": "차트 항목 이름: 검사 종류",
    "발급": "이식물 카드 항목: 발급 연월", "사진": "이식물 카드 항목: 사진", "모델": "이식물 카드 항목: 기기 모델명",
    "조건": "이식물 카드 항목: MR 조건부 촬영 조건", "기기": "이식물 카드 항목: 이식 기기", "메모": "차트의 메모 칸",
    "끔": "설정 버튼: 끔 (Off)", "켬": "설정 버튼: 켬 (On)", "금속": "도감 탭 이름: 금속 물건", "환자": "도감 탭 이름: 환자",
    "출근": "버튼: 오늘 근무 시작", "저장": "버튼: 저장", "확인": "버튼: 확인 (OK)", "계속": "버튼: 게임 계속",
    "징계": "징계 횟수 (쌓이면 감옥 엔딩)", "패널티": "벌점 횟수", "전부": "검사 부위: 온몸 전부 (이상한 캐릭터의 차트)",
    "불명": "차트: 알 수 없음", "임신": "판정 이유: 임신", "조영": "조영제 사용",
    "방사선사": "주인공의 직업 (MRI 를 찍는 방사선사). 랭킹의 기본 이름으로도 씀",
    "%d일차  -%s": "%d = 날짜(일차), %s = 금액", "%d일차(%s)": "화면 위 표시라 아주 짧게. %d = 일차, %s = 요일",
    "%d일차 · %s요일": "%d = 일차, %s = 요일 (짧은 요일 이름이 들어감)", "%s요일 임대료": "%s = 요일 (짧은 요일 이름이 들어감)",
    "%s  %s · 징계": "알림: 첫 %s = 금액, 둘째 %s = 사고 종류", "%s  %s 없이 촬영": "알림: 첫 %s = 금액, 둘째 %s = '장비회사 확인' 또는 '엑스레이 확인'",
    "%s  %s 없이 이관": "알림: 첫 %s = 금액, 둘째 %s = '장비회사 확인' 또는 '엑스레이 확인'",
    "오늘 %s\n장비 %s": "보드판 쪽지 두 줄: 오늘 날짜 / MRI 장비 세기(1.5T·3T). 아주 짧게",
    "%s 비저장": "화면 위 표시. %s = 날짜 표시, 비저장 = 저장하지 않는 판", "오늘 +%s": "화면 위 표시: 오늘 번 돈. 아주 짧게",
    "누계 %s": "화면 위 표시: 지금까지 번 돈. 아주 짧게", "패널티 %d": "화면 위 표시. 아주 짧게", "징계 %d/10": "화면 위 표시. 아주 짧게",
    "징계 %d/1 · 불필요 %d/3": "화면 위 표시 (불필요 = 불필요 이관 횟수). 아주 짧게", "콤보 %d": "화면 위 표시. 아주 짧게",
    "+%s  %d명 연속 %s 콤보 보너스": "알림: 첫 %s = 금액, %d = 연속 인원, 둘째 %s = 칭찬 한마디",
    "%s 뺌": "알림: %s(금속 물건)를 뺐음", "%s 뗌": "알림: %s(패치)를 뗐음", "%s 벗김": "알림: %s(겹쳐 입은 옷)를 벗겼음",
    "%s 찬 물수건 조치": "알림: %s(문신 등)에 찬 물수건을 대는 조치를 했음",
    "%s %d년": "차트의 직업 칸: %s = 직업, %d = 경력 햇수 (예: 용접공 12년)", "%s / 모델 %s": "차트 과거력: 첫 %s = 수술 내용, 둘째 %s = 기기 모델명",
    "카드 %s": "판정 이유: 이식물 카드의 MR 등급 (%s = MR Unsafe 등)", "%s (%d번)": "도감: %s = 검사 부위, %d = 찍은 횟수",
    "%d번": "횟수", "%d곳": "찾은 곳의 수", "%d회": "횟수", "%s세": "나이 (%s = 숫자)", "실수 %d번": "이번 주 실수 횟수",
    " (저장 안 함)": "앞의 빈칸 유지", "주요 근거  %s": "크레딧: 참고한 MRI 안전 문헌 목록이 뒤에 붙음",
    "언어 · Language": "설정 탭 이름. 'Language' 는 그대로 두고 앞 낱말만 번역 (영어는 'Language' 만)",
    "Space ▶": "", "건너뛰기 ▶▶": "버튼: 장면 건너뛰기 (기호 유지)",
}
MARK_HEAD = " [머리 말고]"
JAMO_ONLY = re.compile(r"^[ㄱ-ㅎㅏ-ㅣ]$")

# db.gd 의 표 이름 → 번역할 사람이 볼 설명
CONST_CTX = {
    "LINES": "환자가 하는 말 (말풍선)",
    "TOUCH_LINES": "엉뚱한 곳을 만졌을 때 환자가 놀라서 하는 말",
    "TOUCH_LINES_CHILD": "엉뚱한 곳을 만졌을 때 어린이 환자가 하는 말",
    "ANGRY_LINES": "두 번 잘못 만져서 환자가 화내며 나가는 말",
    "ANGRY_LINES_CHILD": "어린이 환자가 화내며 나가는 말",
    "IMPATIENT_WARN_LINES": "20초 넘게 기다린 환자가 재촉하는 말 (말풍선, 짧게)",
    "IMPATIENT_WARN_LINES_CHILD": "20초 넘게 기다린 어린이 환자가 재촉하는 말",
    "IMPATIENT_LEAVE_LINES": "30초 넘게 기다리다 화나서 나가는 환자의 말",
    "IMPATIENT_LEAVE_LINES_CHILD": "30초 넘게 기다리다 나가는 어린이 환자의 말",
    "IMPATIENT_WHY": "급여명세서의 차감 사유 한 줄",
    "TESLA_LOW_WHY": "급여명세서의 차감 사유 한 줄 (이식물 카드 조건이 '3T 장비에서만'인데 오늘 장비는 1.5T)",
    "VENDOR_LINES": "장비회사 직원이 전화로 하는 답 (이식 기기 MRI 촬영 가능 여부)",
    "VENDOR_NONE_LINES": "확인할 기기가 없는데 전화했을 때 장비회사 직원의 답",
    "MICROCHIP_LINES": "동물등록 칩에 대한 장비회사 직원의 답 (강아지 수인 환자)",
    "BIGHEAD_VENDOR_LINES": "머리가 아주 큰 환자의 머리 코일에 대한 장비회사 직원의 답",
    "BRIEFINGS": "아침 브리핑: 선배가 하는 말(line)과 오늘 새로 알 것(points)",
    "RADIO_GUIDE": "방사선사 모드 안내",
    "MANUAL": "가이드 매뉴얼 (쉬운 말로 쓴 MRI 안전 규칙)",
    "OPENING": "오프닝 이야기 자막 (디스토피아 블랙코미디, 1인칭 서술)",
    "ENDINGS": "엔딩 이야기 자막 (블랙코미디, 1인칭 서술)",
    "WHY": "오답 노트: 왜 위험한지 설명 (실제 MRI 안전 지식, 정확해야 함)",
    "WHY_BY_NAME": "놓친 것의 이름 (급여명세서 '오늘 놓친 것')",
    "ITEMS": "환자 몸에서 빼야 하는 금속 물건 이름",
    "LAYERED": "검사복 안에 겹쳐 입은 옷 이름",
    "IMPLANTS": "몸속 이식물 이름과 차트 과거력 문장 (%d = 연도, %s = 좌/우)",
    "DECOYS": "차트 과거력에 섞이는 무해한 미끼 (MRI와 무관한 병력, %d = 연도)",
    "DECOY_AGE": "(내부 열쇠) 미끼 과거력 낱말",
    "JOBS_DECOY": "직업 (금속과 관련 있어 보이지만 무해한 미끼)",
    "JOBS_METAL": "직업 (금속 파편 위험이 있는 일)",
    "JOBS_PLAIN": "직업",
    "JOBS_SENIOR": "직업 (노인)",
    "JOB_AGE": "직업",
    "EXAMS": "MRI 검사 부위",
    "PART_NAME": "몸 부위 이름",
    "XRAY_LABEL": "엑스레이 사진 부위 이름",
    "CONDITIONS": "의학적 상태",
    "DIRECTOR_LINES": "원장이 지나가며 하는 잔소리 (실적 압박)",
    "DIRECTOR_LAST_LINES": "마지막 날 원장의 잔소리",
    "NOTE_TEXTS": "보드판에 붙는 포스트잇 쪽지 (줄바꿈 유지, 한 줄에 라틴 문자 14자 안쪽, 블랙코미디)",
    "WEEKEND_LINES": "쉬는 날 한 줄 일기 (자막)",
    "KEY_GUIDE": "키 안내 (왼쪽 = 키, 오른쪽 = 하는 일)",
    "CREDITS": "크레딧",
    "CREDIT_PEOPLE": "크레딧: 만든 사람 소개",
    "DISCLAIMER": "면책 문구",
    "COMBO_LINES": "콤보 칭찬 한마디",
    "WEIRD_LINES": "이상한 캐릭터(후드 쓴 수수께끼 인물)가 하는 말: 차갑고 정교한 말투",
    "WEIRD_REFUSE": "이상한 캐릭터가 환복을 거부하는 말",
    "JUNK_CALLERS": "근무 중 걸려 오는 쓸데없는 전화의 발신자",
    "JUNK_LOVER_TEXTS": "애인이 보낸 문자",
    "JUNK_NAG_LINES": "전화벨이 울릴 때 환자가 하는 말",
    "ROBOT_HISTORY": "로봇 환자의 차트 과거력 (농담)",
    "ROBOT_TOUCH_LINES": "로봇 환자가 나사를 뽑힐 때 하는 말",
    "BONE_HISTORY": "해골 환자의 차트 과거력 (농담)",
    "FUR_HISTORY": "털북숭이 환자의 차트 과거력 (농담)",
    "WAX_LINES": "털북숭이 환자가 패치를 뗄 때 지르는 비명",
    "INVISIBLE_HISTORY": "투명인간 환자의 차트 과거력 (농담)",
    "ALIEN_HINTS": "사람 거죽을 쓴 외계인 환자의 차트 과거력 (수상한 단서)",
    "ALIEN_HISTORY": "외계인 환자의 차트 과거력",
    "ALIEN_REVEAL_LINES": "외계인이 정체를 들켰을 때 하는 말",
    "ALIEN_ENTER_LINES": "외계인이 거죽 없이 왔을 때 하는 말",
    "ZIP_TOUCH_LINES": "등의 지퍼를 건드렸을 때 외계인이 하는 말",
    "FOX_REVEAL_LINES": "변신한 여우 수인이 정체를 드러내며 하는 말 ('자기' = 연인을 부르는 말)",
    "FOX_SLIP_LINES": "변신한 여우 수인이 말실수하는 인사",
    "FOX_HINTS": "변신한 여우 수인의 차트 과거력 (수상한 단서)",
    "REDEYE_SEEN_LINES": "늘 눈을 감고 있는 환자가 빨간 눈을 들켰을 때 하는 말",
    "REDEYE_AFTER_LINES": "빨간 렌즈를 뺀 뒤 하는 말",
    "FUSSY_LINES": "치장을 좋아하는 환자가 속눈썹·네일을 떼기 싫어하는 말",
    "FUSSY_GIVE_LINES": "치장을 좋아하는 환자가 마지못해 허락하는 말",
    "SURNAMES": "(쓰이지 않음) 성",
    "GIVEN_M": "(쓰이지 않음) 이름",
    "GIVEN_F": "(쓰이지 않음) 이름",
}
FILE_CTX = {
    "scripts/main.gd": "화면 글 (타이틀·급여명세서·도감·랭킹·엔딩 기록)",
    "scripts/work/work_screen.gd": "근무 화면 글 (알림·상단 표시)",
    "scripts/work/board.gd": "보드판 차트 글 (검사 요청서·문진표·이식물 카드·결과지)",
    "scripts/core/patient_gen.gd": "환자 차트에 적히는 글 (과거력·문진·판정 이유)",
    "scripts/core/game.gd": "알림 글",
    "scripts/screens/settings_panel.gd": "설정 창",
    "scripts/screens/manual_screen.gd": "가이드 매뉴얼 창",
    "scripts/screens/dex_detail.gd": "도감 상세 보기",
    "scripts/data/db.gd": "게임 데이터",
}


def sid(ko):
    return hashlib.sha1(ko.encode("utf-8")).hexdigest()[:8]


def literals(line):
    """한 줄에서 문자열 리터럴을 꺼냄 (주석 안의 것은 빼고). 돌려주는 값은 실행할 때의 실제 글."""
    out = []
    i, n = 0, len(line)
    while i < n:
        c = line[i]
        if c == "#":
            break
        if c in "\"'":
            q = c
            j = i + 1
            buf = []
            while j < n and line[j] != q:
                if line[j] == "\\" and j + 1 < n:
                    e = line[j + 1]
                    if e == "u" and j + 5 < n:
                        buf.append(chr(int(line[j + 2:j + 6], 16)))
                        j += 6
                        continue
                    buf.append({"n": "\n", "t": "\t", "\\": "\\", '"': '"', "'": "'"}.get(e, "\\" + e))
                    j += 2
                else:
                    buf.append(line[j])
                    j += 1
            out.append("".join(buf))
            i = j + 1
        else:
            i += 1
    return out


def want(s):
    if not HAN.search(s) or s in SKIP_EXACT or JAMO_ONLY.match(s):
        return False
    if any(p in s for p in SKIP_PART):
        return False
    return True


def extract():
    found = {}          # ko -> ctx

    def add(ko, ctx):
        ko = ko.removesuffix(MARK_HEAD)      # 내부 표시는 화면에 나오기 전에 떼어짐 (patient_gen)
        if want(ko) and ko not in found:
            found[ko] = ctx

    for path in sorted(glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True)):
        rel = os.path.relpath(path, ROOT).replace("\\", "/")
        if rel in SKIP_FILES:
            continue
        top = ""
        for line in open(path, encoding="utf-8"):
            st = line.strip()
            if rel == "scripts/main.gd" and st.startswith("func _selftest("):
                break       # 여기부터는 자동 점검·스크린샷 코드
            m = re.match(r"^(?:const|static var|var)\s+([A-Za-z_0-9]+)", line)
            if m:
                top = m.group(1)
            elif re.match(r"^(?:static )?func ", line):
                top = ""
            if st.startswith("#") or st.startswith(SKIP_CALLS) or top in SKIP_CONST:
                continue
            ctx = CONST_CTX.get(top) if rel.endswith("db.gd") and top else None
            if ctx is None:
                ctx = FILE_CTX.get(rel, "화면 글")
            for s in literals(line):
                add(s, ctx)
    for ko, ctx in EXTRA:
        found.setdefault(ko, ctx)
    # 캐릭터별 대사
    cl_path = os.path.join(ROOT, "scripts", "data", "char_lines.json")
    names = {}
    for f in sorted(glob.glob(os.path.join(ROOT, "assets", "characters*", "*", "character.json"))):
        d = json.load(open(f, encoding="utf-8"))
        names[str(d.get("id", ""))] = d
        add(str(d.get("name", "")), "환자 이름 (그 언어 표기법으로 옮겨 적기. 외국 이름은 원래 철자로)")
    kinds = {"enter": "들어오며 하는 말", "change": "검사복으로 갈아입고 하는 말", "item": "금속 물건을 빼 줄 때 하는 말",
             "wrong": "엉뚱한 곳을 만졌을 때 하는 말", "angry": "화나서 나가며 하는 말", "refer": "진료과로 이관될 때 하는 말",
             "idle": "오래 기다리다 하는 말"}
    if os.path.exists(cl_path):
        cl = json.load(open(cl_path, encoding="utf-8"))
        for cid, d in cl.items():
            who = names.get(cid, {})
            sex = {"F": "여", "M": "남"}.get(str(who.get("sex", "")), str(who.get("sex", "")))
            head = "환자 %s번 %s (%s세 %s, %s) 의 대사" % (cid, who.get("name", "?"), who.get("age", "?"), sex, d.get("job", ""))
            add(str(d.get("job", "")), "직업")
            for k, arr in d.items():
                if isinstance(arr, list):
                    for s in arr:
                        add(str(s), "%s: %s" % (head, kinds.get(k, k)))
    dn = os.path.join(ROOT, "scripts", "data", "dex_notes.json")
    if os.path.exists(dn):
        try:
            for k, v in json.load(open(dn, encoding="utf-8")).items():
                if isinstance(v, str):
                    add(v, "도감의 캐릭터 설명 글")
        except Exception:
            pass
    rows = [{"id": sid(ko), "ko": ko, "ctx": (ctx + " · " + HINTS[ko]) if HINTS.get(ko) else ctx} for ko, ctx in found.items()]
    ids = {}
    for r in rows:
        if r["id"] in ids:
            sys.exit("id 충돌: %r / %r" % (r["ko"], ids[r["id"]]))
        ids[r["id"]] = r["ko"]
    n_stale = link_old(rows)
    os.makedirs(TEXT_DIR, exist_ok=True)
    with open(SOURCE, "w", encoding="utf-8") as f:
        f.write("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n")
    print("글 %d개, 한국어 %d자 → %s" % (len(rows), sum(len(r["ko"]) for r in rows), os.path.relpath(SOURCE, ROOT)))
    if n_stale:
        print("고친 글 %d개: 새 번역이 올 때까지 고치기 전 번역을 씁니다 (check 에서 '낡음')" % n_stale)


def link_old(rows):
    """고친 글 찾기: 지난 source.json 에서 사라진 글과 새로 생긴 글을 견주어, 많이 닮은 것끼리 잇고 was 에 옛 id 를 적음.
    옛 id 의 번역을 가진 언어가 하나도 없으면 적지 않음. 돌려주는 값 = was 가 붙은 글 수"""
    if not os.path.exists(SOURCE):
        return 0
    try:
        old = json.load(open(SOURCE, encoding="utf-8"))
    except Exception:
        return 0
    trs = [load_locale(loc) for loc in locales()]
    have = set()
    for tr in trs:
        have.update(tr.keys())
    new_ids = {r["id"] for r in rows}
    old_by_id = {r["id"]: r for r in old}
    # 지난번에 이미 이어 둔 것은 그대로 물려받음 (새 번역이 아직 안 온 언어가 있는 동안)
    for r in rows:
        prev = old_by_id.get(r["id"])
        if prev and prev.get("was"):
            r["was"] = list(prev["was"])
    gone = [r for r in old if r["id"] not in new_ids and (r["id"] in have or any(w in have for w in r.get("was", [])))]
    fresh = [r for r in rows if r["id"] not in old_by_id]
    used = set()
    for r in fresh:
        best, score = None, 0.0
        for g in gone:
            if g["id"] in used:
                continue
            if abs(len(g["ko"]) - len(r["ko"])) > max(6, len(r["ko"]) // 2):
                continue
            sc = difflib.SequenceMatcher(None, g["ko"], r["ko"]).ratio()
            if g["ctx"] == r["ctx"]:
                sc += 0.08
            if sc > score:
                best, score = g, sc
        if best and score >= 0.72:
            used.add(best["id"])
            r["was"] = ([best["id"]] + list(best.get("was", [])))[:3]
    n = 0
    for r in rows:
        if "was" not in r:
            continue
        # 모든 언어에 새 번역이 들어왔으면 이을 필요가 없음
        r["was"] = [w for w in r["was"] if w in have]
        if not r["was"] or (trs and all(r["id"] in tr for tr in trs)):
            del r["was"]
        else:
            n += 1
    return n


def load_source():
    return json.load(open(SOURCE, encoding="utf-8"))


def locales():
    return sorted(os.path.basename(p)[:-5] for p in glob.glob(os.path.join(TEXT_DIR, "*.json")) if not p.endswith("source.json"))


def load_locale(loc):
    p = os.path.join(TEXT_DIR, loc + ".json")
    return json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {}


def save_locale(loc, tr):
    """source.json 순서대로, 한 줄에 글 하나 (바뀐 줄만 diff 에 보이게)"""
    order = [r["id"] for r in load_source()]
    seen = set(order)
    keys = [k for k in order if k in tr] + sorted(k for k in tr if k not in seen)
    with open(os.path.join(TEXT_DIR, loc + ".json"), "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join("%s: %s" % (json.dumps(k), json.dumps(tr[k], ensure_ascii=False)) for k in keys) + "\n}\n")


def specs(s):
    """자리 표시(%d, %s, {money} …)를 순서 번호 없이 종류만 모아 정렬"""
    s = s.replace("%%", "")
    return sorted(re.sub(r"\d+\$", "", m) for m in SPEC.findall(s)) + sorted(NAMED.findall(s))


def problems(r, t, loc):
    """번역 한 줄의 오류 목록"""
    out = []
    if not isinstance(t, str) or t.strip() == "":
        return ["빈 번역"]
    if specs(r["ko"]) != specs(t):
        out.append("자리 표시가 다름: %s ≠ %s" % (specs(r["ko"]), specs(t)))
    if sorted(TAG.findall(r["ko"])) != sorted(TAG.findall(t)):
        out.append("꺾쇠 태그가 다름")
    if HAN.search(t) and loc != "ko":
        out.append("한글이 남음")
    if r["ko"].count("\n") != t.count("\n") and "쪽지" in r["ctx"]:
        out.append("쪽지 줄 수가 다름")
    if (r["ko"][:1] == " ") != (t[:1] == " ") or (r["ko"][-1:] == " ") != (t[-1:] == " "):
        out.append("앞뒤 빈칸이 다름")
    return out


def state(src, tr):
    """(빠진 글, 낡은 번역으로 버티는 글) 두 목록"""
    miss, stale = [], []
    for r in src:
        if r["id"] in tr:
            continue
        if any(w in tr for w in r.get("was", [])):
            stale.append(r)
        else:
            miss.append(r)
    return miss, stale


def check(which):
    src = load_source()
    bad = 0
    used = set()
    for r in src:
        used.add(r["id"])
        used.update(r.get("was", []))
    for loc in which or locales():
        tr = load_locale(loc)
        miss, stale = state(src, tr)
        errs = []
        for r in src:
            if r["id"] in tr:
                for why in problems(r, tr[r["id"]], loc):
                    errs.append((r, why))
        extra = [k for k in tr if k not in used]
        print("%-8s 번역 %d / %d   빠짐 %d   낡음 %d   오류 %d   안 쓰임 %d" % (loc, len(src) - len(miss) - len(stale), len(src), len(miss), len(stale), len(errs), len(extra)))
        for r, why in errs[:40]:
            print("   ! %s  %s\n       ko: %r\n       tr: %r" % (r["id"], why, r["ko"][:90], str(tr.get(r["id"]))[:90]))
        bad += len(errs) + len(miss) + len(stale)
    return bad


def todo_rows(loc):
    """새로 번역할 글: 빠진 것 + 낡은 것(old = 고치기 전 번역, 참고용)"""
    src = load_source()
    tr = load_locale(loc)
    miss, stale = state(src, tr)
    out = [{"id": r["id"], "ko": r["ko"], "ctx": r["ctx"]} for r in miss]
    for r in stale:
        old = next(tr[w] for w in r["was"] if w in tr)
        out.append({"id": r["id"], "ko": r["ko"], "ctx": r["ctx"], "old": old})
    return out


LINES_CTX = re.compile(r"^환자 (\d+번|이름)")


def pack(loc, out_dir, size, part=""):
    """번역 맡길 묶음 파일: [{"ctx": 설명, "items": {id: 한국어}}] 를 size 글씩. 같은 설명(ctx)의 글은 붙어 다님.
    part = "core" 면 화면 글·데이터만, "lines" 면 환자 이름과 캐릭터별 대사만"""
    rows = todo_rows(loc)
    if part == "core":
        rows = [r for r in rows if not LINES_CTX.match(r["ctx"])]
    elif part == "lines":
        rows = [r for r in rows if LINES_CTX.match(r["ctx"])]
    os.makedirs(out_dir, exist_ok=True)
    chunks, cur, n = [], [], 0
    groups = []
    for r in rows:
        if groups and groups[-1]["ctx"] == r["ctx"]:
            groups[-1]["items"][r["id"]] = r["ko"]
        else:
            groups.append({"ctx": r["ctx"], "items": {r["id"]: r["ko"]}})
        if "old" in r:
            groups[-1].setdefault("old", {})[r["id"]] = r["old"]
    for g in groups:
        if n and n + len(g["items"]) > size:
            chunks.append(cur)
            cur, n = [], 0
        cur.append(g)
        n += len(g["items"])
    if cur:
        chunks.append(cur)
    for i, c in enumerate(chunks):
        path = os.path.join(out_dir, "%s%s_%02d.json" % (loc, "_" + part if part else "", i + 1))
        with open(path, "w", encoding="utf-8") as f:
            f.write("[\n" + ",\n".join(json.dumps(g, ensure_ascii=False) for g in c) + "\n]\n")
    print("%s: 글 %d개 → 묶음 %d개 (%s)" % (loc, len(rows), len(chunks), out_dir))


def verify(loc, in_file, out_file):
    """번역해 온 묶음 하나를 점검 (합치지는 않음): 빠진 id, 모르는 id, 자리 표시·태그·한글·줄 수 오류"""
    src = {r["id"]: r for r in load_source()}
    want_ids = []
    for g in json.load(open(in_file, encoding="utf-8")):
        want_ids += list(g["items"].keys())
    try:
        data = json.load(open(out_file, encoding="utf-8"))
    except Exception as e:
        print("읽지 못함 (JSON 오류): %s" % e)
        return 1
    bad = 0
    miss = [k for k in want_ids if k not in data]
    if miss:
        bad += len(miss)
        print("빠진 id %d개: %s" % (len(miss), " ".join(miss[:30])))
    extra = [k for k in data if k not in want_ids]
    if extra:
        print("묶음에 없는 id %d개 (무시됨): %s" % (len(extra), " ".join(extra[:10])))
    for k in want_ids:
        if k in data and k in src:
            for why in problems(src[k], data[k], loc):
                bad += 1
                print("! %s  %s\n    ko: %r\n    tr: %r" % (k, why, src[k]["ko"][:100], str(data[k])[:100]))
    print("OK: %d개 모두 통과" % len(want_ids) if bad == 0 else "오류 %d개" % bad)
    return 1 if bad else 0


def merge(loc, files):
    src = {r["id"]: r for r in load_source()}
    tr = load_locale(loc)
    added, skipped = 0, 0
    for path in files:
        try:
            data = json.load(open(path, encoding="utf-8"))
        except Exception as e:
            print("   ! 읽지 못함 %s: %s" % (path, e))
            continue
        if not isinstance(data, dict):
            print("   ! {id: 번역} 꼴이 아님: %s" % path)
            continue
        for k, v in data.items():
            r = src.get(k)
            if r is None:
                skipped += 1
                continue
            why = problems(r, v, loc)
            if why:
                skipped += 1
                print("   ! %s  %s\n       ko: %r\n       tr: %r" % (k, "; ".join(why), r["ko"][:90], str(v)[:90]))
                continue
            tr[k] = v
            added += 1
    save_locale(loc, tr)
    miss, stale = state(list(src.values()), tr)
    print("%s: 합침 %d, 뺌 %d, 아직 빠짐 %d, 낡음 %d" % (loc, added, skipped, len(miss), len(stale)))


def pseudo(loc):
    """가짜 번역 (점검용, 커밋하지 않음): 한글을 라틴 문자로 바꿔 길이를 1.8배로 늘림. 화면에 한글이 남으면 번역이 새는 곳"""
    tr = {}
    for r in load_source():
        def sub(m):
            n = max(2, int(len(m.group(0)) * 1.8 + 0.5))
            return ("Zx" * n)[:n]
        tr[r["id"]] = re.sub(r"[가-힣ㄱ-ㅎㅏ-ㅣ]+", sub, r["ko"])
    save_locale(loc, tr)
    print("가짜 번역 %s: %d개" % (loc, len(tr)))


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "extract":
        extract()
    elif cmd == "check":
        sys.exit(1 if check(sys.argv[2:]) else 0)
    elif cmd == "todo":
        print(json.dumps(todo_rows(sys.argv[2]), ensure_ascii=False, indent=0))
    elif cmd == "pack":
        pack(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 400, sys.argv[5] if len(sys.argv) > 5 else "")
    elif cmd == "verify":
        sys.exit(verify(sys.argv[2], sys.argv[3], sys.argv[4]))
    elif cmd == "merge":
        merge(sys.argv[2], sys.argv[3:])
    elif cmd == "pseudo":
        pseudo(sys.argv[2])
    elif cmd == "prune":
        used = set()
        for r in load_source():
            used.add(r["id"])
            used.update(r.get("was", []))
        for loc in locales():
            tr = load_locale(loc)
            keep = {k: v for k, v in tr.items() if k in used}
            if len(keep) != len(tr):
                save_locale(loc, keep)
                print(loc, "안 쓰이는 번역", len(tr) - len(keep), "개 지움")
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
