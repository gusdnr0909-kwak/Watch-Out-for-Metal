#!/usr/bin/env python3
"""출근 모드 돈·엔딩 밸런스 시뮬레이션 (2026-12-28 판: 수당 = 그 환자 검사비 × 수당률, 차감도 그 환자 수당 기준.
2026-12-20: 주 5일·근무 20일(그 전 표본은 주 6일·18일), 촬영 중에도 시계가 흐름).

쓰는 법:
  1) godot --headless -- --tool=res://tools/balance_stats.gd stats.json 600    (지금 코드로 환자 표본 뽑기)
  2) python3 tools/balance_sim.py stats.json [--more]                 (지금 값. --more 는 조정안 비교표까지)

환자 구성(물건 수·돋보기 물건·틀니·이관·장비회사 확인)은 게임 코드가 만든 표본 그대로 씁니다.
수당·임대료·라운드 시간·콤보·접수 마감·뇌물·엔딩 조건도 게임 값(stats.json 의 meta)을 읽습니다.
플레이어의 손 빠르기와 실수율(TYPES)만 가정입니다. 실제 플레이 기록이 생기면 여기를 바꾸세요.
"""
import collections
import json
import math
import random
import statistics
import sys

# ---- 가정: 손 빠르기(초)와 실수율. speed 가 작을수록 빠르고 err 가 작을수록 정확함 ----
BASE_TIME = dict(R=7.0, D=1.0, C=1.5, I=2.2, U=4.0, H=3.0)  # 차트 읽기, 결정, 환복, 겉 물건 1개, 돋보기 물건 1개, 틀니
BASE_ERR = dict(mv=0.01, mu=0.05, md=0.15, tc=0.04, mr=0.08, un=0.02, sv=0.08)
# mv 겉 물건 놓침, mu 돋보기 물건 놓침, md 틀니 놓침, tc 잘못 만짐, mr 이관 사유 놓침, un 불필요 이관, sv 장비회사 확인 건너뜀
WALK = 2.2          # 환자가 걸어 들어오고 나가는 시간
JUNK_SEC = 4.0      # 쓸데없는 전화 한 통에 뺏기는 시간
SCAN_SEC = 5.0      # 촬영 연출 한 번 (2026-12-14 부터 근무 시계가 같이 흐름. 베드가 들어가는 깊이에 따라 3.5~6.5초, 평균값 가정)
XRAY_SEC = 1.8      # 엑스레이 모니터를 켜서 사진 보고 끄는 시간 (확인 대상 환자만)
TOWEL_SEC = 1.2     # 찬 물수건을 트레이에서 끌어다 문신에 대는 데 더 드는 시간 (2026-12-19, 예전엔 문신을 누르기만 함)


def ty(speed, err):
    t = {k: v * speed for k, v in BASE_TIME.items()}
    t.update({k: v * err for k, v in BASE_ERR.items()})
    return t


TYPES = collections.OrderedDict([
    ("초보", ty(1.4, 2.5)), ("보통", ty(1.0, 1.0)), ("숙련", ty(0.72, 0.35)), ("상급", ty(0.6, 0.12)), ("고수", ty(0.5, 0.0)),
])
ORDER = ["home", "luxury", "promo", "decent", "mom", "fired", "volunteer", "early", "jail"]
KO = dict(home="내 집", luxury="럭셔리", promo="승진", decent="번듯", mom="엄마", fired="해고", volunteer="봉사", early="조기 해고", jail="감옥")


class Rules:
    def __init__(self, meta, **over):
        self.stage_days = meta["stage_days"]
        self.round = meta["round"]
        self.rent3 = list(meta["rent"])
        self.H, self.PR, self.D = meta["end"]       # 럭셔리 / 승진 / 번듯한 직장인 금액
        self.HC = meta.get("end_home", self.H)      # 내 집 마련 금액 (패널티 0회일 때)
        self.B = meta["bribe"]
        # 콤보: [보너스가 나오는 연속 수들, 이 수부터는 매번, 한 번의 금액 비율]. 예전 표본(5명마다)은 [5, 비율]
        if len(meta["combo"]) == 2:
            self.combo_marks, self.combo_from, self.combo_rate = None, meta["combo"][0], meta["combo"][1]
        else:
            self.combo_marks, self.combo_from, self.combo_rate = meta["combo"]
        self.cap_mult = meta["cap_mult"]
        self.cast = meta["cast"]
        self.call_sec = meta["vendor_call_sec"] + 1.0
        self.scan_sec = SCAN_SEC
        self.pen_cap = meta.get("pen_cap", 10)    # 승진·번듯한 직장인의 패널티 상한
        self.grace = meta.get("trainee", 0)       # 수습 기간: 처음 며칠(근무일)은 그날 끝에 마이너스여도 조기 해고하지 않음
        # 아래는 조정안용 손잡이 (게임에는 없음)
        self.jail_at = 10          # 징계 몇 번에 감옥인지
        self.heal = False          # 징계 없이 하루를 마치면 징계 1회 지움
        self.trainee = 0           # 처음 며칠(근무일)은 차감이 절반
        self.bribe_keep = 5        # 뇌물 정책: 징계를 이 수 이하로 유지 (살 수 있을 때)
        self.combo = True
        for k, v in over.items():
            setattr(self, k, v)
        self.last = meta.get("last_day", 31)
        self.pay0, self.pay_step = meta.get("pay", [9000, 1350])       # 예전 표본(누구든 같은 수당)에서만 씀
        # 2026-12-28: 수당 = 검사비 × 수당률(만분율). 표본에 검사비가 없으면(예전 표본) 위의 고정 수당으로 셈
        self.prices = meta.get("exam_price")
        self.avg_price = meta.get("exam_price_avg", 680000)
        self.rate0, self.rate_step, self.rate_radio = meta.get("pay_rate_bp", [150, 15, 300])
        self.exam_stage = meta.get("exam_stage", 99)      # 이 단계부터 불필요 이관 차감이 exam_mult 배
        self.exam_mult = meta.get("exam_mult", 1.2)
        self.un_mult = meta.get("unneeded_mult", 1.2)     # 불필요 이관 배수 (2026-12-18 부터 언제나 1.1)
        self.left_extra = meta.get("left_extra", 0.5)     # 두 번 만져 나갈 때 터치 1회분에 더 빠지는 몫
        # 30초 퇴장: [시작 일차, 초, 배수]. 환자가 걸어 들어온 뒤 촬영·이관 버튼을 누를 때까지 (촬영 연출은 안 셈)
        self.impatient = meta.get("impatient", [99, 30.0, 1.3])
        self.junk = meta.get("junk_days", [22, 24])
        self.rent_by_day = meta.get("rent_by_day")
        self.rent_scale = 1.0      # 조정안용: 임대료 전체 배율
        self.strategy = "judge"    # "judge" 제대로 판단 / "refer" 겁나 보이면 다 이관 / "refer_exam" 종합 시험부터만 다 이관
        for k, v in over.items():
            setattr(self, k, v)
        if self.rent_by_day:        # 2026-12-20 부터 토·일 휴일(work_week 5). 그 전 표본은 일요일만 쉼
            week = meta.get("work_week", 6)
            self.days = [d for d in range(1, self.last + 1) if (d - 1) % 7 < week]
        else:
            self.days = [d for d in range(1, 32) if (d - 1) % 7 < 5]

    def combo_pays(self, n):
        if self.combo_marks is None:          # 예전 규칙: combo_from 명마다
            return n % self.combo_from == 0
        return n >= self.combo_from or n in self.combo_marks

    def stage(self, d):
        return max(i for i, s in enumerate(self.stage_days) if d >= s)

    def pay(self, d):
        return self.pay0 + self.pay_step * self.stage(d)

    def unit(self, d, row, radio=False):
        """그 환자의 수당: 검사비 × 그날 수당률, 100원 단위 (DB.exam_pay 와 같은 셈)"""
        if not self.prices:
            return 19800 if radio else self.pay(d)
        bp = self.rate_radio if radio else self.rate0 + self.rate_step * self.stage(d)
        price = self.prices.get(row[11] if len(row) > 11 else "", self.avg_price)
        return (price * bp + 500000) // 1000000 * 100

    def rsec(self, d):
        sec = 0
        for day, s in self.round:
            if d >= day:
                sec = s
        return sec

    def rent(self, d):
        if self.rent_by_day:
            return int(round(self.rent_by_day[str(d)] * self.rent_scale / 100)) * 100
        r1, r10, r30 = self.rent3
        w = r1 + (max(d, 1) - 1) * (r10 - r1) / 9 if d <= 10 else r10 + (min(d, 30) - 10) * (r30 - r10) / 20
        return int(round(w / 100)) * 100


def play_patient(t, rng, row, sp, R, refer_all=False):
    """환자 한 명. 돌려주는 값: (걸린 시간, 결과, 잘못 만짐 여부)"""
    outer, under, dent, refer, vneed, vok, _kind = row[:7]
    scary = row[7] if len(row) > 7 else (refer or vneed)
    xneed = row[8] if len(row) > 8 else 0
    cool = row[9] if len(row) > 9 else 0
    equip = row[10] if len(row) > 10 else 0      # 바꿔 줘야 하는 철제 장비 (2026-12-20): 한 번 누르면 되지만 놓치면 통째로 사고
    T = WALK + sp * (t["R"] + t["D"] + xneed * XRAY_SEC)
    if refer_all and scary:
        # 겁나 보이면 읽다 말고 바로 이관: 빠르지만, 찍어도 되는 환자였다면 불필요 이관
        T = WALK + sp * (t["R"] * 0.5 + t["D"])
        right = refer or (vneed and not vok)
        return T, ("refer" if right else "unneeded"), False
    work = sp * (t["C"] + (outer + equip) * t["I"] + under * t["U"] + dent * t["H"] + cool * TOWEL_SEC) + getattr(R, "scan_sec", 0.0)
    miss = (any(rng.random() < t["mv"] for _ in range(outer + equip)) or any(rng.random() < t["mu"] for _ in range(under))
            or (dent and rng.random() < t["md"]))
    touch = rng.random() < t["tc"]
    if touch and rng.random() < min(0.5, t["tc"] * 3):
        return T + work * 0.5, "left", True          # 두 번 만져 환자 퇴장
    if vneed:
        if rng.random() < t["sv"]:
            return T + (work if vok else 0), "skip", touch
        T += R.call_sec
        if not vok:
            return T, "refer", touch
        return T + work, ("destroyed" if miss else "ok"), touch
    if refer:
        if rng.random() < t["mr"]:
            return T + work, "destroyed", touch
        return T, "refer", touch
    if rng.random() < t["un"]:
        return T, "unneeded", touch
    return T + work, ("destroyed" if miss else "ok"), touch


def impatient(R, d, out, T, always=False):
    """30초 넘게 붙잡으면 환자가 나감. 붙잡은 시간 = 걸린 시간 - 걸어 들고 나는 시간 - 촬영 연출"""
    if not always and d < R.impatient[0]:
        return out, T
    held = T - WALK - (R.scan_sec if out in ("ok", "destroyed", "skip") else 0.0)
    if out != "left" and held > R.impatient[1]:
        return "impatient", WALK + R.impatient[1]
    return out, T


def career(t, rng, R, data):
    tot = pen = disc = combo = bribes = n_all = 0
    for idx, d in enumerate(R.days):
        rows = data[str(d)]
        learn = 1.0 + 0.3 * max(0, (10 - idx - 1)) / 9        # 첫 2주는 손이 덜 익음
        time = R.rsec(d)
        if R.junk[0] <= d <= R.junk[1]:
            calls = 1 + (rng.random() < 0.5) + (rng.random() < 0.25)
            time -= calls * JUNK_SEC
        exam = R.stage(d) >= R.exam_stage
        refer_all = R.strategy == "refer" or (R.strategy == "refer_exam" and exam)
        un_mult = R.un_mult
        k = 0.5 if idx < R.trainee else 1.0
        cap = R.cap_mult * R.cast[min(idx, len(R.cast) - 1)]
        seen = 0
        disc0 = disc
        while seen < cap:
            row = rng.choice(rows)
            T, out, touch = play_patient(t, rng, row, rng.lognormvariate(0, 0.3) * learn, R, refer_all)
            out, T = impatient(R, d, out, T)
            if T > time:
                break
            u = R.unit(d, row)
            time -= T
            seen += 1
            n_all += 1
            if touch:
                tot -= round(u * k)
                pen += 1
            if out in ("ok", "refer"):
                tot += u
                if not touch:
                    combo += 1
                    if R.combo and R.combo_pays(combo):
                        tot += round(u * R.combo_rate)
                else:
                    combo = 0
            else:
                combo = 0
                if out == "destroyed":
                    tot -= round(2 * u * k); pen += 1; disc += 1
                elif out == "unneeded":
                    tot -= round(un_mult * u * k)
                elif out == "skip":
                    tot -= round(u * k); pen += 1
                elif out == "left":
                    tot -= round(R.left_extra * u * k); disc += 1
                elif out == "impatient":
                    tot -= round(R.impatient[2] * u * k); pen += 1; disc += 1
            if disc >= R.jail_at:
                return dict(end="jail", tot=tot, day=d, pen=pen, bribes=bribes, n=n_all)
        if R.heal and disc == disc0 and disc > 0:
            disc -= 1
        tot -= R.rent(d)
        if d == R.last:
            break
        nxt = R.days[idx + 1]
        while disc > R.bribe_keep and tot >= R.B + R.rent(nxt):
            tot -= R.B; disc -= 1; bribes += 1
        if tot < 0 and idx + 1 > R.grace:
            return dict(end="early", tot=tot, day=d, pen=pen, bribes=bribes, n=n_all)
    if tot < 0:
        e = "volunteer"
    elif tot >= R.HC and pen == 0:
        e = "home"
    elif tot >= R.H:
        e = "luxury"
    elif tot >= R.PR and pen <= R.pen_cap:
        e = "promo"
    elif tot >= R.D and pen <= R.pen_cap:
        e = "decent"
    elif tot >= R.D:
        e = "mom"
    else:
        e = "fired"
    return dict(end=e, tot=tot, day=R.last, pen=pen, bribes=bribes, n=n_all)


def table(R, data, label, N=1500, seed=11):
    print("== " + label)
    out = {}
    for name, t in TYPES.items():
        rng = random.Random(seed)
        c = collections.Counter()
        tots, pens, early_days, jail_days, ns = [], [], [], [], []
        for _ in range(N):
            r = career(t, rng, R, data)
            c[r["end"]] += 1
            if r["end"] == "early":
                early_days.append(r["day"])
            elif r["end"] == "jail":
                jail_days.append(r["day"])
            else:
                tots.append(r["tot"]); pens.append(r["pen"]); ns.append(r["n"])
        med = statistics.median(tots) / 1e4 if tots else 0
        extra = ""
        if early_days:
            extra += "  조기 해고 중앙 %d일차(1~2일차 %.0f%%)" % (statistics.median(early_days), 100 * sum(1 for d in early_days if d <= 2) / N)
        if jail_days:
            extra += "  감옥 중앙 %d일차" % statistics.median(jail_days)
        if pens:
            extra += "  패널티 중앙 %d회, 환자 %d명" % (statistics.median(pens), statistics.median(ns))
        print("%s 완주 %3.0f%% 최종 중앙 %4.0f만 | %s |%s" % (
            name, 100 * len(tots) / N, med, " ".join("%s %.0f%%" % (KO[k], 100 * c[k] / N) for k in ORDER if c[k]), extra))
        out[name] = dict(c=c, med=med)
    return out


def radio(t, rng, data, meta, days=40):
    """방사선사 모드: 징계 1회·불필요 이관 3회에 끝. 5일마다 보수교육비. 돌려주는 값: (총소득, 버틴 일수)"""
    rows = data
    tot = unneeded = 0
    combo = 0
    fee, every = meta["edu"]
    call = meta["vendor_call_sec"] + 1.0
    R = type("R", (), dict(call_sec=call, scan_sec=SCAN_SEC))
    RR = Rules(meta)
    for d in range(1, days + 1):
        time = float(meta.get("radio_sec", 360.0))   # 방사선사 모드 하루 시간 (2026-12-15: 7분 → 5분, 2026-12-17: 6분)
        while True:
            row = rng.choice(rows)
            if row[6] == "robot":
                T, out, touch = WALK + t["R"] + t["D"], "refer", False
            elif row[6] == "coil":
                T, out, touch = WALK + t["R"] + t["D"], ("destroyed" if rng.random() < t["mr"] * 2 else "refer"), False
            else:
                T, out, touch = play_patient(t, rng, row, rng.lognormvariate(0, 0.3), R)
            out, T = impatient(RR, d, out, T, True)
            if T > time:
                break
            time -= T
            u = RR.unit(d, row, True)
            if touch:
                tot -= u
            if out in ("ok", "refer"):
                tot += u
                if not touch:
                    combo += 1
                    if RR.combo_pays(combo):
                        tot += round(u * RR.combo_rate)
                else:
                    combo = 0
            else:
                combo = 0
                if out in ("destroyed", "left", "impatient"):
                    return tot - round(u * {"destroyed": 2.0, "left": RR.left_extra, "impatient": RR.impatient[2]}[out]), d
                if out == "unneeded":
                    tot -= round(RR.un_mult * u); unneeded += 1
                    if unneeded >= 3:
                        return tot, d
                elif out == "skip":
                    tot -= u
        if d % every == 0:
            tot -= fee
            if tot <= 0:
                return tot, d
    return tot, days


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "stats.json"
    j = json.load(open(path, encoding="utf-8"))
    data, meta = j["career"], j["meta"]
    table(Rules(meta), data, "지금 값 (엔딩 %d/%d/%d만, 패널티 상한 %d회, 수습 %d근무일, 임대료 %s, 뇌물 %d만, 감옥 징계 10회)" % (
        meta["end"][0] / 1e4, meta["end"][1] / 1e4, meta["end"][2] / 1e4, meta.get("pen_cap", 10), meta.get("trainee", 0),
        "→".join(str(r // 10000) + "만" for r in meta["rent"]), meta["bribe"] / 1e4))
    print()
    print("---- 종합 시험: 겁나 보이면 다 이관하는 사람과 비교 (같은 손 빠르기·실수율) ----")
    table(Rules(meta, strategy="refer_exam"), data, "종합 시험(24일차)부터 겁나 보이면 다 이관")
    table(Rules(meta, strategy="refer"), data, "처음부터 겁나 보이면 다 이관")
    if "--more" in sys.argv:
        print()
        print("---- 비교·조정안 ----")
        table(Rules(meta, strategy="refer_exam", exam_mult=1.2), data, "다 이관 + 불필요 이관 1.2배 그대로였다면")
        table(Rules(meta, scan_sec=0.0), data, "촬영 중 시계가 멈춘다면 (예전 방식)")
        table(Rules(meta, combo=False), data, "콤보 보너스가 없다면")
        for sc in (0.6, 0.8, 1.2):
            table(Rules(meta, rent_scale=sc), data, "임대료 %.1f배" % sc)
        table(Rules(meta, heal=True), data, "무사고 하루 = 징계 1회 지움")
        table(Rules(meta, jail_at=15), data, "감옥 기준 징계 15회")
        table(Rules(meta, B=50000), data, "원장 뇌물 5만 원")
        table(Rules(meta, trainee=3), data, "수습 기간 차감 절반")
    print()
    print("---- 방사선사 모드 (랭킹 = 총소득) ----")
    for name, t in TYPES.items():
        rng = random.Random(5)
        res = [radio(t, rng, j["radio"], meta) for _ in range(1500)]
        tots = sorted(r[0] for r in res)
        days = [r[1] for r in res]
        print("%s 총소득 중앙 %5.0f만 (상위 10%% %5.0f만)  버틴 일수 중앙 %d일" % (
            name, statistics.median(tots) / 1e4, tots[int(len(tots) * 0.9)] / 1e4, statistics.median(days)))


if __name__ == "__main__":
    main()
