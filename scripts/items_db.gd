class_name ItemsDB
extends RefCounted
## 게임에 나오는 금속/기기 데이터.
## kind: "projectile" = 강자성 투사체, "device" = 전자기기 오작동/고장, "heat" = 발열·화상·영상 인공물
## 게임 연출(몸이 박살남)은 과장입니다. fact/src 는 실제 MRI 안전 지침을 쉽게 풀어 쓴 것이고,
## 게임을 위해 단순화한 부분에는 [게임 단순화] 표시를 붙였습니다.

const SRC_ACR := "ACR Manual on MR Safety (2020)"
const SRC_LABEL := "ASTM F2503 표기(MR Safe / Conditional / Unsafe)와 제조사 라벨"

## 눈에 보이는 물건: 클릭해서 뺄 수 있음
const VISIBLE := {
	"hairpin": {"name": "실핀(헤어핀)", "kind": "projectile", "day": 1,
		"fact": "강철 실핀은 강자성이라 자석 쪽으로 날아가는 투사체가 될 수 있습니다.", "src": SRC_ACR},
	"earrings": {"name": "귀걸이", "kind": "heat", "day": 1,
		"fact": "금·은이라도 합금 성분을 알 수 없고 발열·영상 왜곡 위험이 있어 장신구는 모두 뺍니다.", "src": SRC_ACR},
	"necklace": {"name": "목걸이", "kind": "heat", "day": 1,
		"fact": "고리 모양 금속은 전류가 유도되어 화상을 일으킬 수 있어 제거가 원칙입니다.", "src": SRC_ACR},
	"glasses": {"name": "안경", "kind": "projectile", "day": 1,
		"fact": "안경테의 나사·경첩 같은 금속 부품이 끌려가거나 영상을 망칩니다. 안경은 탈의실에 두고 들어갑니다.", "src": SRC_ACR},
	"clothing_metal": {"name": "금속 단추·지퍼 옷", "kind": "heat", "day": 1,
		"fact": "금속 단추·지퍼·은사 섬유는 발열과 영상 인공물의 원인이라 검사복으로 갈아입힙니다.", "src": SRC_ACR},
	"watch": {"name": "손목시계", "kind": "device", "day": 1,
		"fact": "시계와 스마트워치는 고장 나고, 금속 부품이 끌려갈 수 있습니다.", "src": SRC_ACR},
	"phone": {"name": "스마트폰", "kind": "projectile", "day": 2,
		"fact": "스마트폰에는 자석과 강자성 부품이 있어 끌려가고 기기도 망가집니다.", "src": SRC_ACR},
	"keys": {"name": "열쇠·동전", "kind": "projectile", "day": 2,
		"fact": "열쇠와 동전은 대표적인 강자성 투사체입니다. 주머니는 반드시 비웁니다.", "src": SRC_ACR},
	"belt": {"name": "벨트 버클", "kind": "projectile", "day": 2,
		"fact": "벨트 버클은 강자성 금속인 경우가 많아 투사체 위험이 있습니다.", "src": SRC_ACR},
	"anklet": {"name": "발찌", "kind": "heat", "day": 2,
		"fact": "발찌도 장신구라 제거합니다. 피부에 닿은 금속 고리는 발열·화상 위험이 있습니다.", "src": SRC_ACR},
	"piercing": {"name": "코 피어싱", "kind": "heat", "day": 2,
		"fact": "피어싱은 발열·화상과 영상 왜곡을 일으킬 수 있어 가능하면 뺍니다.", "src": SRC_ACR},
	"hearing_aid": {"name": "보청기", "kind": "device", "day": 3,
		"fact": "보청기는 전자기기라 자기장에서 고장 나므로 검사 전에 뺍니다.", "src": SRC_ACR},
	"patch": {"name": "약물 패치", "kind": "heat", "day": 3,
		"fact": "일부 약물 패치는 뒷면에 금속(알루미늄 등)이 들어 있어 화상을 일으킬 수 있습니다. 처방의와 상의 후 뗍니다.",
		"src": "FDA 공중보건 권고(2009, 금속 성분 경피 패치)"},
	"insulin_pump": {"name": "인슐린 펌프", "kind": "device", "day": 3,
		"fact": "인슐린 펌프와 연속혈당측정기는 대부분 제조사가 MRI 전에 떼라고 안내합니다.", "src": "제조사 사용 설명서"},
}

## 몸 안의 금속/기기: 뺄 수 없고 차트로만 확인. verdict "ok" = 촬영 가능, "refuse" = 촬영 보류(협진 의뢰)
## history 의 %d 에는 시술 연도가 들어갑니다.
const INTERNAL := {
	"pacemaker_cond": {"name": "MR 조건부 심박동기", "verdict": "ok", "kind": "device", "origin": Vector2i(19, 22),
		"history": "%d 심박동기 삽입술 (MR Conditional 시스템)",
		"card": "심박동기 카드: MR Conditional 확인 / 순환기내과 MRI 모드 설정 완료",
		"fact": "MR 조건부 심박동기는 라벨 조건(자장 세기, MRI 모드 전환, 모니터링)을 지키면 촬영할 수 있습니다.",
		"src": "제조사 라벨, HRS 2017 전문가 합의문"},
	"pacemaker_legacy": {"name": "구형 심박동기", "verdict": "refuse", "kind": "device", "origin": Vector2i(19, 22),
		"history": "%d 심박동기 삽입술 (타 병원, 모델 확인 안 됨)", "card": "",
		"fact": "MR 조건부가 아니거나 모델을 모르는 심박동기는 오작동·리드 발열 위험이 있어 일반 촬영을 보류하고 전문 프로토콜로 넘깁니다.",
		"src": "HRS 2017 전문가 합의문"},
	"hip": {"name": "인공 고관절", "verdict": "ok", "kind": "heat", "origin": Vector2i(11, 38),
		"history": "%d 인공 고관절 치환술 (티타늄 합금)", "card": "",
		"fact": "대부분의 정형외과 임플란트는 비강자성이라 촬영할 수 있고, 주로 영상 인공물이 문제입니다. 정확한 조건은 제품 라벨을 따릅니다.",
		"src": SRC_LABEL},
	"knee": {"name": "인공 무릎관절", "verdict": "ok", "kind": "heat", "origin": Vector2i(12, 47),
		"history": "%d 인공 무릎관절 치환술", "card": "",
		"fact": "인공 무릎관절도 대부분 촬영 가능(조건부)합니다. 무릎 근처 영상은 금속 때문에 흐려질 수 있습니다.",
		"src": SRC_LABEL},
	"stent": {"name": "관상동맥 스텐트", "verdict": "ok", "kind": "heat", "origin": Vector2i(17, 23),
		"history": "%d 관상동맥 스텐트 시술", "card": "",
		"fact": "현재 쓰이는 관상동맥 스텐트는 대부분 MR 조건부로, 라벨 조건 안에서 촬영할 수 있습니다.",
		"src": SRC_LABEL},
	"dental": {"name": "치과 임플란트", "verdict": "ok", "kind": "heat", "origin": Vector2i(15, 13),
		"history": "%d 치과 임플란트 식립", "card": "",
		"fact": "치과 보철물은 대부분 위험이 낮고 영상 왜곡만 생길 수 있습니다.",
		"src": SRC_ACR},
	"clip_ti": {"name": "티타늄 동맥류 클립", "verdict": "ok", "kind": "projectile", "origin": Vector2i(16, 5),
		"history": "%d 뇌동맥류 클립 결찰술", "card": "수술 확인서: 티타늄 클립, MR Conditional",
		"fact": "재질이 MR 조건부로 확인된 동맥류 클립은 조건 안에서 촬영할 수 있습니다.",
		"src": SRC_LABEL},
	"clip_old": {"name": "재질 미상 동맥류 클립", "verdict": "refuse", "kind": "projectile", "origin": Vector2i(16, 5),
		"history": "%d 뇌동맥류 클립 결찰술 (타 병원, 재질 미상)", "card": "",
		"fact": "과거 강자성 동맥류 클립이 MRI에서 돌아가 치명적 출혈이 생긴 사례가 있어, 재질을 확인하기 전에는 촬영하지 않습니다.",
		"src": SRC_ACR},
	"eye_fragment": {"name": "안구 내 금속 파편 의심", "verdict": "refuse", "kind": "projectile", "origin": Vector2i(13, 9),
		"history": "직업: 용접공. 눈에 쇳가루가 들어간 적 있음 (안와 X-ray 안 찍음)", "card": "",
		"fact": "안구 속 금속 파편은 자기장에 움직여 실명을 일으킬 수 있습니다. 의심되면 안와 X-ray로 먼저 확인합니다.",
		"src": SRC_ACR},
	"cochlear": {"name": "인공와우", "verdict": "refuse", "kind": "device", "origin": Vector2i(21, 9),
		"history": "%d 인공와우 이식술 (모델 확인 안 됨)", "card": "",
		"fact": "최신 인공와우는 조건부 촬영이 되는 경우가 많지만, 모델과 조건을 확인하기 전에는 내부 자석 이탈·통증 위험이 있어 보류합니다.",
		"src": SRC_LABEL},
	"shrapnel": {"name": "체내 파편", "verdict": "refuse", "kind": "projectile", "origin": Vector2i(16, 30),
		"history": "군 복무 중 파편상, 척추 근처에 금속 파편 남아 있음 (성분 미상)", "card": "",
		"fact": "체내 파편은 성분과 위치에 따라 위험이 다릅니다. 강자성인지 모르고 중요한 구조물 근처라면 영상의학과 판단 전까지 보류합니다. [게임 단순화]",
		"src": SRC_ACR},
}

## 금속과 상관없는 이력(헷갈리게 만드는 용도)
const HARMLESS_HISTORY := [
	"%d 충수돌기(맹장) 절제술",
	"%d 라식 수술",
	"%d 편도 절제술",
	"%d 제왕절개",
	"%d 백내장 수술 (인공수정체)",
	"%d 무릎 연골 봉합술 (흡수성 봉합사)",
]

const MEMOS := [
	"검사가 처음이라 긴장함",
	"폐소공포증이 조금 있다고 함",
	"급하다고 계속 재촉함",
	"보호자 동반",
	"검사 끝나고 출근해야 한다고 함",
	"MRI 소리가 무섭다고 함",
	"어제도 다른 병원에서 검사함",
	"특이사항 없음",
	"아이돌 콘서트 가는 길이라 장신구가 많음",
	"노래를 흥얼거리는 중",
]


static func visible_pool(day: int) -> Array:
	var out: Array = []
	for id in VISIBLE:
		if VISIBLE[id].day <= day:
			out.append(id)
	return out


static func briefing(day: int) -> String:
	match day:
		1:
			return "첫 출근을 환영합니다!\n\n환자 몸에서 [b]금속[/b](헤어핀, 귀걸이, 목걸이, 안경, 시계, 금속 단추·지퍼 옷)을 [b]클릭[/b]해서 빼고 [lb]촬영 시작[rb]을 누르세요.\n\n놓친 금속은... 자석이 알아서 처리합니다. 아주 요란하게요."
		2:
			return "주머니와 허리, 발목을 잘 보세요.\n\n새로 등장: [b]스마트폰, 열쇠·동전, 벨트 버클, 발찌, 피어싱[/b]\n\n문진표도 차트에 붙기 시작합니다."
		3:
			return "오늘부터 차트에 [b]수술·시술 이력[/b]이 붙습니다. 몸속 금속은 뺄 수 없어요!\n\n[color=#7bd88f]촬영 가능[/color]: MR 조건부(Conditional)로 확인된 기기, 대부분의 인공관절·스텐트·치과 임플란트\n[color=#ff7b72]촬영 보류[/color]: 모델·재질을 모르는 심박동기·인공와우·동맥류 클립, 안구 파편 의심, 성분 미상 파편\n\n새로 등장: [b]보청기, 약물 패치, 인슐린 펌프[/b]"
		4:
			return "환자가 문진표에 '없음'이라고 적어도 [b]이력을 끝까지[/b] 읽으세요.\n사람은 생각보다 자주 잊어버립니다."
		_:
			return "환자들이 점점 더 많은 걸 달고 옵니다.\n오늘도 부디 무사히!"
