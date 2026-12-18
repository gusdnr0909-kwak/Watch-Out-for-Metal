# 번역 지침 (Translation guide)

"금속을 조심해! / Watch Out for Metal!" 의 글을 다른 언어로 옮길 때의 규칙입니다.
번역 파일과 도구는 `tools/i18n.py` 머리말을 보세요.

## 게임

- MRI 검사실에서 일하는 방사선사가 주인공인 서류 검사형 게임. 환자를 검사복으로 갈아입히고, 몸의 금속을 찾아 빼고,
  차트(검사 요청서 · 문진표 · 이식물 카드 · 결과지)를 읽어 **촬영**할지 **진료과로 이관**할지 정합니다. 금속을 놓치고 찍으면 환자 몸이 박살 납니다.
- 세계관: AI 부정 시험으로 무자격자가 넘쳐나는 디스토피아 한국. 실적만 따지는 병원. **블랙코미디**: 건조하고 시치미 떼는 말투, 과장 없이 담담하게 잔인한 농담.
- 실제 MRI 안전 지식(ACR Manual on MR Safety, ASTM F2503)을 담고 있어서 의학 내용은 정확해야 합니다.

## 말투

- 직역하지 말고 **현지화**합니다. 그 나라 사람이 처음부터 그 언어로 쓴 게임처럼 읽혀야 합니다. 말장난·속담·유행어는 뜻이 아니라 웃음이 살도록 바꿉니다.
- 환자 대사: 짧은 입말. ctx 에 적힌 나이 · 성별 · 직업 · 상황에 맞는 말씨로. 어르신은 편하게 말하고, 젊은 사람은 공손하게 말하는 식의 차이를 그 언어의 방식으로 살립니다.
- 선배의 브리핑: 반말, 툭툭 던지는 현장 말투. 원장: 실적만 따지는 높은 사람의 잔소리. 이상한 캐릭터: 차갑고 정교한 말투.
- 오프닝 · 엔딩 자막: 1인칭 과거형 서술, 담담한 블랙코미디.
- 가이드 매뉴얼 · 오답 노트: 쉬운 말, 정확한 내용. 의학 용어는 **그 나라 병원에서 실제로 쓰는 표준 표현**으로 (예: MRI 를 독일어 MRT, 프랑스어 IRM, 러시아어 МРТ, 중국어 간체 磁共振, 번체 磁振造影).
- 화면 글(버튼 · 상단 표시 · 알림): **아주 짧게**. 한글 한 글자 = 라틴 문자 두 글자 폭입니다. 번역이 원문 폭의 1.5배를 넘지 않게, 버튼과 상단 표시는 원문과 비슷한 폭으로.

## 꼭 지킬 것

1. **자리 표시**는 그대로: `%d` `%s` `%.2f` `%05d` `%%` `{money}` `{need}` `{rent1}` `{rentN}` `{bribe}`. 개수와 종류가 원문과 같아야 합니다.
   어순 때문에 순서를 바꿔야 하면 `%1$s` `%2$d` 처럼 번호를 붙입니다 (붙일 때는 그 글의 모든 자리에).
   `%s` 에는 이미 번역된 낱말이 그대로 끼워집니다. 격 변화 · 성 · 수에 걸리지 않게 문장을 짭니다 (예: "Removed: %s", "%s: 3").
   `{money}` 에는 "최종 누적 소득 3,200,000원" 같은 완결된 구절이, `{need}` `{rent1}` `{rentN}` `{bribe}` 에는 금액이 들어갑니다.
2. **꺾쇠 태그** `[b]` `[/b]` 같은 것은 그대로 둡니다. `[촬영]` 처럼 버튼 이름을 꺾쇠로 감싼 것은 태그가 아니라 글입니다: 그 버튼의 번역과 똑같이 적습니다.
3. **줄바꿈**(`\n`)은 원문과 같은 자리에. 포스트잇 쪽지는 줄 수가 같아야 하고 한 줄이 라틴 문자 14자(한자 · 가나 7자) 안쪽이어야 합니다.
4. 글 앞뒤의 **빈칸**, 기호(▶ ▾ ① ② · / ( ) : + -)는 그대로 둡니다. 여러 칸 띄운 것은 줄 맞춤이니 그대로.
5. **한글을 남기지 않습니다.** 사람 이름도 옮깁니다.
   - 한국 이름: 그 언어의 표기 관례로 (라틴 문자: Seo Ha-yun 꼴, 일본어: 가타카나, 중국어: 어울리는 한자 이름, 러시아어 · 우크라이나어: 키릴 문자, 태국어: 태국 문자).
   - 외국 이름(그레이스 오카포, 니콜라이 페트로프 …): 원래 철자로 (Grace Okafor, Nikolai Petrov). 그 문자를 쓰는 언어에서는 자국 문자로.
6. 그대로 두는 것: `MR Safe` `MR Conditional` `MR Unsafe` (국제 표준 표기), `eGFR` `Cr` `Hb` `mg/dL` `1.5T` `3T`, 모델명(AXIS-H3 …), `Space` `Esc` `A/D` 같은 키 이름, `AI`, `No.`
7. 글자: 도트 글꼴이라 드문 기호가 없습니다. 따옴표 · 줄표 · 말줄임표는 그 언어의 흔한 것만 쓰고 이모지는 쓰지 않습니다.
   우크라이나어의 아포스트로피는 `’`(U+2019), 태국어 숫자는 아라비아 숫자.
8. 돈은 한국 원 그대로 둡니다 (환산하지 않음). `%s원` 은 그 언어에서 원화를 적는 방식으로 (예: `₩%s`).

## 기준 낱말 (한국어 → 영어 기준)

한 번 정한 낱말은 그 언어 안에서 끝까지 같게 씁니다. 특히 아래 낱말은 화면 여러 곳에 나옵니다.

| 한국어 | 뜻 · 영어 기준 |
|---|---|
| 금속을 조심해! | 게임 제목. Watch Out for Metal! |
| 방사선사 | 주인공의 직업. radiographer (MRI technologist) |
| 출근 모드 / 방사선사 모드 | Career Mode / Radiographer Mode (끝없이 버티는 점수 모드) |
| 환복 / 검사복 / 일상복 | change (into a gown) / exam gown / street clothes |
| 촬영 | Scan (버튼. 아주 짧게) |
| 진료과로 이관 / 이관 | Refer back (검사를 의뢰한 진료과로 돌려보냄. 버튼) / referral |
| 불필요 이관 | Unnecessary referral (찍어도 되는 환자를 돌려보낸 실수) |
| 장비회사 콜 / 장비회사 | Call vendor / device vendor (이식 기기 제조사에 전화로 촬영 가능 여부 확인) |
| 검사 요청서 / 문진표 / 이식물 카드 / 결과지 | MRI request / Screening form / Implant card / Lab results (보드판의 서류 탭) |
| 과거력 / 수술력 | medical history / surgical history |
| 조영제 / 조영 / 비조영 | contrast agent / with contrast / without contrast |
| 엑스레이 (열람 모니터) | X-ray (viewer) |
| 돋보기 / 보드판 / 포스트잇 | magnifier / clipboard / sticky note |
| 급여명세서 | payslip |
| 수당 / 차감 / 누적 소득 | pay / deduction / total earnings |
| 패널티 | penalty (실수 횟수) |
| 징계 | disciplinary strike (10번이면 감옥 엔딩) |
| 숙소 임대료 / 보수교육비 | dorm rent / continuing-education fee |
| 원장 / 원장 뇌물 | the Director (병원장) / bribe |
| 콤보 | combo |
| 오답 노트 | review notes (놓친 것이 왜 위험한지 설명) |
| 도감 / 칭호 | collection (만난 환자 · 금속 모음) / title |
| 엔딩 기록 / 랭킹 / 크레딧 / 설정 | Endings / Leaderboard / Credits / Settings |
| 가이드 매뉴얼 / 브리핑 | guide manual / morning briefing |
| N일차 | Day N |
| 수습 기간 | probation |
| 이상한 캐릭터 | 후드를 쓴 수수께끼 인물 (the stranger) |
| AI 글라스 / 안경 | AI Glasses (치트 안경) |
| 수인 | 동물 귀 · 꼬리가 달린 사람 (beastfolk) |
| 틀니 / 의수 / 보청기 / 인공와우 | denture / prosthetic arm / hearing aid / cochlear implant |
| 심박조율기 / 제세동기 / 신경자극기 | pacemaker / ICD / neurostimulator |
| 스텐트 / 인공 관절 / 뇌동맥류 클립 | stent / joint replacement / aneurysm clip |
| 폐소공포증 / 투석 / 임신 | claustrophobia / dialysis / pregnancy |
| 금속 파편 | metal fragment (눈 · 몸속) |
| [게임 단순화] | [Simplified for the game] (실제 지침을 게임용으로 줄였다는 표시) |

## 번역한 뒤

`python3 tools/i18n.py check <locale>` 가 빠진 글 · 낡은 번역 · 자리 표시 · 태그 · 남은 한글 · 쪽지 줄 수를 점검합니다.
화면은 `SHOT_LANG=<locale> godot -- --shots=<폴더>` 로 그 언어로 찍어 봅니다 (한글이 남은 곳은 LEAK 줄로 나옴).
