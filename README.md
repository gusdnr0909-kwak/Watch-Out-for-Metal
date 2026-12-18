# 금속을 조심해! (Watch Out for Metal!)

AI 부정 시험으로 무자격자가 자격자로 둔갑한 디스토피아 한국. 실적만큼 보상하는 병원에 첫 출근한 "진짜" 방사선사가 되어,
환자 몸과 차트를 살피고 **금속을 빼거나 진료과로 이관**하는 서류 검사형 MRI 안전 게임입니다.
놓친 금속은 자석이 아주 요란하게 처리해 드립니다.

> 이 게임 속 세계관은 어디까지나 픽션이며, 게임 속 판단 기준은 실제 지침을 단순화한 것입니다.
> 실제 검사는 각 병원의 안전 절차와 제품 라벨, 의료진의 판단을 따르세요. 게임을 실제 의료학적 근거로 활용해서는 안 됩니다.

## 모드

| 모드 | 내용 |
| --- | --- |
| 출근 모드 | 1일차(월요일)부터 20일차(토요일)까지 주 6일 근무하며 월급을 모읍니다. 일요일만 쉬어서 근무는 18일. 새 기믹은 근무일 기준 1·2·3·4·5·7·9·11·13·15·17번째 날에 풀리고, 하루 근무는 3분에서 4분(근무 5일차부터), 5분(근무 10일차부터), 6분(15일차 = 근무 13일차부터)으로 늘어납니다. 처음 시작하면 1분짜리 간이 튜토리얼을 해 볼지 물어봅니다. 매일 숙소 임대료가 빠지고, 마지막 근무가 끝나면 엔딩. 환자 입장마다 자동 저장, 타이틀에서 이어하기. 징계 10회면 감옥행. |
| 방사선사 모드 | 모든 기믹이 풀린 난이도로 6분 근무를 계속 버팁니다. 저장 없음, 일시 정지 중에도 시간이 흐릅니다. 징계 1회 또는 불필요 이관 3회면 게임 오버, 5일마다 보수교육비. 랭킹은 총 소득 기준. |

엔딩은 히든 2개를 포함해 11종이고, 타이틀의 **엔딩 기록**에서 다시 볼 수 있습니다. 만난 환자와 찾은 금속은 **도감**에 남습니다. 도감에서 만난 환자 칸을 누르면 전신(앞뒤 돌리기, 두 번 눌러 일상복·검사복)과 설명을 볼 수 있습니다.

## 조작

| 동작 | 방법 |
| --- | --- |
| 환자 살펴보기 | `A`/`D` 또는 끌어서 회전, 휠·두 손가락으로 확대, 확대한 상태에서 `W`/`S` 위아래 이동 |
| 검사복 환복 | 환자 몸을 빠르게 두 번 누르기 (환자마다 한 번은 꼭) |
| 금속 치우기 | 해당 물건을 누르기. 잘못된 곳을 만지면 급여 패널티, 두 번이면 환자 퇴장 |
| 돋보기 | 꾹 누른 채 옮기면 검사복만 투명해져 속을 확인하고 누를 수 있음 |
| 엑스레이 열람 모니터 | 책상 위 모니터를 누르면 켜지며 그 환자의 엑스레이가 뜸 (금속 파편 기믹이 풀리는 15일차부터). 하얀 점이 파편. 다시 누르거나 다른 곳을 누르면 꺼짐. 파편 이력·금속 직업 환자를 사진 없이 촬영·이관하면 결과가 맞아도 패널티 |
| 촬영 / 진료과로 이관 / 장비회사 콜 | 보드판 아래 버튼 세 개 (이관과 콜은 해당 기믹이 풀리는 날부터) |
| 버튼 단축키 | `1` 촬영 · `2` 진료과로 이관 · `3` 장비회사 콜, `Tab`/`Shift+Tab` 서류 넘기기 |
| 매뉴얼 / 일시 정지 | `?` 버튼 / `ESC` |
| 스토리 넘기기 | `Space`·`Enter`·클릭, 이미 본 장면은 건너뛰기 |

**설정** (타이틀과 일시 정지 창): 소리·화면(볼륨, 음소거, 전체 화면), 보기 편하게(글씨 크기 4단계, 색약 모드, 화면 흔들림 끄기), 키 안내, 언어(국기 버튼과 자기 나라말 이름으로 된 16개 언어 목록. 타이틀의 설정에서 고르면 화면 글·차트·대사·스토리가 바로 그 언어로 바뀝니다. 근무 중 일시 정지 창에서는 바꿀 수 없습니다).

언어 목록과 국기는 `assets/lang/flags.json` · `assets/lang/PNG/`, 언어별 도트 글꼴과 라이선스는 `assets/fonts/lang/README.md` 에 있습니다.

### 번역 (16개 언어)

코드와 저장 파일은 한국어 그대로 두고, 화면에 보여 줄 때만 번역합니다 (`scripts/ui/lang.gd`). 번역 글은 `assets/lang/text/` 에 있습니다: `source.json`(한국어 원문 목록)과 언어마다 `<locale>.json`(원문 id → 번역).

- 번역이 빠진 글은 영어로, 영어도 없으면 한국어로 나옵니다.
- 한국어 글을 고치면 그 글의 번역은 "낡음"으로 표시되고, 새 번역이 올 때까지 고치기 전 번역이 나옵니다.
- 글을 고치거나 새 글을 넣은 뒤:
  1. `python3 tools/i18n.py extract` : 코드에서 한국어 글을 다시 모음
  2. `python3 tools/i18n.py check` : 언어마다 빠짐 · 낡음 · 오류 수를 보여 줌
  3. `python3 tools/i18n.py pack <locale> <폴더>` : 번역 맡길 묶음 파일을 만듦 (번역 규칙과 용어표는 `tools/i18n_guide.md`)
  4. `python3 tools/i18n.py merge <locale> <번역 파일…>` : 번역을 합침 (자리 표시 `%d` `%s` 가 원문과 다르면 받지 않음)
- 조립하는 글은 `"글" + 변수` 로 잇지 말고 틀(`"%s 뺌" % 이름`)로 써야 번역됩니다.
- 다른 언어로 화면 찍기: `SHOT_LANG=de SHOT_ONLY=text godot -- --shots=폴더`. 한글이 남은 곳은 `LEAK`, 글끼리 겹친 곳은 `OVERLAP`, 창 밖으로 나간 글은 `OUT` · `OFFSCREEN` 줄로 알려 줍니다.

## 실행 방법

**Windows에서 바로 하기**

[WatchOutForMetal-windows.zip](https://github.com/gusdnr0909-kwak/Watch-Out-for-Metal/releases/latest/download/WatchOutForMetal-windows.zip) 을 받아 압축을 풀고 `WatchOutForMetal.exe` 를 실행합니다.
이 주소는 항상 최신 빌드를 가리킵니다. `main` 에 변경이 합쳐질 때마다 GitHub Actions(`.github/workflows/release.yml`)가 자체 점검과 완주 봇을 돌리고 새로 빌드해 [릴리스](https://github.com/gusdnr0909-kwak/Watch-Out-for-Metal/releases)에 올립니다.

**Godot로 열기**

1. [Godot 4.3](https://godotengine.org/download/archive/4.3-stable/) 표준판을 설치합니다.
2. Godot에서 이 폴더의 `project.godot` 을 열고 **F5** 를 누릅니다.

**Windows 실행 파일 만들기**

1. 에디터의 *편집기 → 내보내기 템플릿 관리* 에서 4.3 템플릿을 설치합니다.
2. *프로젝트 → 내보내기 → Windows Desktop* 으로 `build/windows/WatchOutForMetal.exe` 를 만듭니다.
   명령줄: `godot --headless --export-release "Windows Desktop" build/windows/WatchOutForMetal.exe`
3. 실행 파일 자체(탐색기) 아이콘은 내보낸 뒤 `python3 tools/set_exe_icon.py build/windows/WatchOutForMetal.exe assets/brand/icon_source.png` 로 바꿉니다.
   rcedit·wine 없이 exe 안의 아이콘 그림만 같은 자리에 덮어씁니다. 창·작업 표시줄 아이콘은 원래부터 브랜드 아이콘으로 나옵니다.

## 개발용 점검

- `godot --headless -- --selftest` : 날짜별 환자 생성, 캐릭터 그림·액세서리, 라운드 시간, 엔딩 데이터 자체 점검 (`SELFTEST OK` 출력)
- `godot --rendering-driver opengl3 --fixed-fps 60 -- --shots=<폴더>` : 주요 화면 스크린샷 자동 촬영과 입력 점검 (`INPUT …: true` 출력). 느린 컴퓨터에서는 `--fixed-fps 60` 을 꼭 붙이세요. 없으면 연출 시간이 밀려 인트로·건너뛰기 점검이 틀리게 나옵니다. `SHOT_ONLY=sched` 처럼 묶음 하나만 찍을 수도 있습니다
- `XDG_DATA_HOME=/tmp/bot godot --headless res://tests/playthrough_bot.tscn -- --wipe-saves-ok --bot=career --skill=1.0 --tutorial --expect=home` : 완주 봇. 오프닝부터 18일 근무, 엔딩, 타이틀까지 실제 화면 흐름으로 플레이합니다 (`BOT ALL DONE` 출력). `--bot=radio` 는 방사선사 모드, `--skill=0.6` 은 실수하는 봇. 저장 기록을 지우고 시작하므로 따로 둔 저장 폴더에서만 돌리세요
- `godot --headless -- --tool=res://tools/balance_stats.gd stats.json` 뒤 `python3 tools/balance_sim.py stats.json` : 지금 코드의 환자 구성으로 출근 모드 돈·엔딩 분포 시뮬레이션 (종합 시험에서 "겁나면 다 이관"하는 경우와의 비교 포함)

## 구조

| 경로 | 내용 |
| --- | --- |
| `scripts/core/` | 게임 상태·저장·급여·엔딩 판정, 환자 생성, 칩튠 효과음. `save_file.gd` 는 저장 파일 안전장치(임시 파일에 쓰고 바꿔치기, 깨지면 백업에서 되살림) |
| `tests/playthrough_bot.gd` | 완주 봇: 실제 화면 흐름으로 처음부터 엔딩까지 플레이해 보는 자동 점검 |
| `scripts/data/db.gd` | 아이템·과거력·협진 정답표·매뉴얼·스토리 대사 데이터 |
| `scripts/chars/` | 캐릭터 그림 세트 보관소 (`assets/characters/<번호_이름_나이>/`) |
| `scripts/work/` | 근무 화면: 두께 있는 보드형 캐릭터 무대, 촬영 연출(베드·MRI 기계·판 파손), 차트 보드판, 돋보기, HUD |
| `tools/prep_character.py` | 받은 캐릭터 그림 6장을 정리하고 기준점·액세서리를 자동으로 맞춰 붙이는 도구 |
| `tools/fit_review.py` | 액세서리가 얼굴·몸 부위에 잘 맞았는지 확대 컷으로 모아 보는 점검표 도구 |
| `scripts/story/` | 레터박스 스토리 재생 (컷 그림은 `assets/story/story_<장면>.png`) |
| `scripts/ranking/` | 랭킹 인터페이스와 로컬 저장 구현 (온라인 백엔드는 미정) |
| `assets/brand/` | 아이콘 로고, 글자 로고, AI 글라스 도트 |
