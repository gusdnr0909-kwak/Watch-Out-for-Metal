#!/usr/bin/env python3
"""캐릭터 그림 일괄 적용 도구 (캐릭터가 90명이 되어도 명령 한 번).

  python3 tools/add_characters.py <그림이 든 폴더> [폴더 ...]

폴더 안의 PNG 를 파일 이름으로 묶어 캐릭터마다 처리합니다.

  <번호>_<성별>_<나이>_<일상복|검사복|신체>_<정면|후면>.png      예) 14_남아_08_검사복_정면.png
  성별 자리: 남성·남아·남자·남·M / 여성·여아·여자·여·F  (이미 이름을 붙인 파일 "01_서하윤_22_…" 도 됨)
  같은 그림이 "… 2.png", "… (2).png" 처럼 두 벌이면 번호가 큰 쪽(나중에 받은 것)을 씁니다.

캐릭터마다 하는 일
1. 여섯 장이 다 있는지 확인 (빠지면 그 캐릭터만 건너뛰고 알려 줌)
2. 이름 정하기: art_source/characters/roster.json 에 있으면 그 이름, 없으면 나이·성별에 맞는 이름을 새로 붙여 기록
   (이름을 바꾸고 싶으면 roster.json 의 "name" 만 고치고 다시 실행, 또는 --name 14=한지호)
3. tools/prep_character.py 실행: 누끼 테두리 정리, 공통 틀로 자르기, 부위 찾기, 키·체형 어림,
   액세서리를 그 그림에 맞춰 굽기, 게임 목록(index.json) 갱신, 원본을 이름 붙여 art_source/characters 에 보관
4. 점검표 만들기 (기본: build/character_review/)
   - <번호>_<이름>_<나이>_맞춤.png : 액세서리 하나하나를 얹은 확대 컷
   - _누끼_전체.png : 이번에 처리한 캐릭터 여섯 장씩을 어두운 바탕에 세운 것 (테두리 확인용)
   - report.md : 캐릭터별 결과, 자리 없어 비운 물건, 사람이 봐야 할 물건
5. godot 이 있으면 가져오기(import)와 selftest 까지 실행 (--no-godot 로 생략)

그림이 안 바뀐 캐릭터는 건너뜁니다 (--force 로 전부 다시).
어긋난 곳은 assets/characters/<캐릭터>/landmarks_override.json 으로 고치고 다시 실행하면 됩니다 (prep_character.py 설명 참고).
"""
import argparse
import hashlib
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
CHARS = os.path.join(ROOT, "assets", "characters")
SOURCE = os.path.join(ROOT, "art_source", "characters")
ROSTER = os.path.join(SOURCE, "roster.json")
FONT = os.path.join(ROOT, "assets", "fonts", "Galmuri11.ttf")

SEX_WORDS = {"남성": "M", "남아": "M", "남자": "M", "남": "M", "m": "M", "male": "M",
             "여성": "F", "여아": "F", "여자": "F", "여": "F", "f": "F", "female": "F"}
OUTFITS = ("일상복", "검사복", "신체")
VIEWS = ("정면", "후면")
RX = re.compile(r"^(\d{1,3})_([^_]+)_(\d{1,3})_(%s)_(%s)(?:[ _\-]*\(?(\d+)\)?)?\.png$" % ("|".join(OUTFITS), "|".join(VIEWS)), re.I)

SURNAMES = ["김", "김", "김", "이", "이", "박", "박", "최", "정", "강", "조", "윤", "장", "임", "한", "오", "서", "신", "권", "황", "안", "송", "류", "홍", "전", "고", "문", "양", "손", "배", "백", "허", "남", "심", "노", "하", "곽", "성", "차", "주", "우", "구", "민", "진", "나", "엄", "원", "천", "방", "공"]
GIVEN = {
    ("M", 0): ["지호", "서준", "하준", "도윤", "시우", "은우", "예준", "주원", "이준", "건우", "유준", "선우", "로운", "지안", "하람", "태오", "시윤", "준서", "민준", "우주", "도하", "이안"],
    ("F", 0): ["서아", "지안", "하린", "서윤", "지유", "아린", "수아", "예린", "다은", "채원", "나은", "소율", "하은", "유나", "시아", "지아", "서연", "윤서", "다온", "채아", "로아", "이서"],
    ("M", 20): ["도현", "민재", "현우", "지훈", "성민", "준영", "태윤", "승현", "동욱", "재원", "민규", "우진", "정우", "세훈", "진혁", "상우", "준호", "현석", "태민", "지성", "승우", "영민", "준혁", "동훈", "성훈", "재현", "민혁", "한결", "규현", "석진"],
    ("F", 20): ["하윤", "세아", "지민", "수빈", "유진", "예지", "소연", "다인", "혜원", "민서", "지은", "보람", "나연", "아름", "가영", "채린", "수진", "지현", "은비", "서현", "예원", "민지", "하나", "유리", "다솜", "슬기", "주희", "연우", "가은", "소희"],
    ("M", 40): ["태식", "상훈", "정호", "영수", "성호", "재석", "동현", "기철", "창민", "병훈", "용준", "경수", "진수", "철민", "형석", "남규", "대호", "명수", "승철", "종민", "인호", "현철", "봉길", "재훈", "석호", "광민"],
    ("F", 40): ["미란", "은정", "미경", "현주", "지영", "경희", "선영", "혜진", "수정", "은숙", "미숙", "정아", "희정", "윤희", "명희", "소영", "숙희", "영미", "미정", "인숙", "현숙", "은주", "경숙", "혜숙", "선희", "미화"],
    ("M", 60): ["영호", "상철", "병철", "광수", "종수", "만식", "영식", "정수", "갑수", "덕배", "춘식", "봉수", "기태", "성태", "용식", "판석", "칠복", "태호", "만수", "삼식", "길수", "상만"],
    ("F", 60): ["순례", "영희", "순자", "경자", "정숙", "말순", "옥순", "춘자", "영자", "복순", "금순", "정자", "명자", "점순", "분이", "막례", "순덕", "말자", "봉순", "길례", "옥자", "순임"],
}


def nfc(s):
    return unicodedata.normalize("NFC", s)


def load_roster():
    if os.path.exists(ROSTER):
        return json.load(open(ROSTER, encoding="utf-8"))
    # 처음: 이미 들어 있는 캐릭터에서 만들어 둠
    r = {}
    if os.path.isdir(CHARS):
        for d in sorted(os.listdir(CHARS)):
            p = os.path.join(CHARS, d, "character.json")
            if os.path.exists(p):
                c = json.load(open(p, encoding="utf-8"))
                r[c["id"]] = {"name": c["name"], "sex": c["sex"], "age": c["age"]}
    return r


def save_roster(r, only=None):
    """only 를 주면 그 번호만 디스크의 기록에 합쳐 씀 (여러 개를 --only 로 나눠 동시에 돌려도 서로 덮어쓰지 않게)."""
    import fcntl
    os.makedirs(SOURCE, exist_ok=True)
    with open(ROSTER + ".lock", "w") as lk:
        fcntl.flock(lk, fcntl.LOCK_EX)
        cur = json.load(open(ROSTER, encoding="utf-8")) if (only is not None and os.path.exists(ROSTER)) else {}
        if only is None:
            cur = r
        else:
            for k in only:
                cur[k] = r[k]
        tmp = ROSTER + ".tmp"
        json.dump(dict(sorted(cur.items())), open(tmp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        os.replace(tmp, ROSTER)


def make_name(cid, sex, age, roster):
    """나이대·성별에 맞는 이름. 같은 번호면 언제나 같은 이름이 나오고, 이미 쓴 이름과 겹치지 않게 고름."""
    bucket = 0 if age < 20 else 20 if age < 40 else 40 if age < 60 else 60
    used_full = {v["name"] for v in roster.values()}
    used_given = {v["name"][1:] for v in roster.values()}
    rng = random.Random("wofm-name-%s" % cid)
    pool = GIVEN[(sex, bucket)][:]
    rng.shuffle(pool)
    fresh = [g for g in pool if g not in used_given] or pool
    for g in fresh:
        for _ in range(40):
            name = rng.choice(SURNAMES) + g
            if name not in used_full:
                return name
    raise SystemExit("이름을 더 만들 수 없습니다. tools/add_characters.py 의 이름 목록을 늘려 주세요.")


def scan(folders):
    """{id: {"sex","age","name","files": {(옷,면): path}, "notes": []}}"""
    found = {}
    for folder in folders:
        if not os.path.isdir(folder):
            print("폴더 없음:", folder)
            continue
        for f in sorted(os.listdir(folder)):
            m = RX.match(nfc(f))
            if not m:
                continue
            cid, who, age, outfit, view, copy = m.groups()
            cid = "%02d" % int(cid)
            e = found.setdefault(cid, {"sex": set(), "age": set(), "name": set(), "files": {}, "notes": []})
            if who.lower() in SEX_WORDS:
                e["sex"].add(SEX_WORDS[who.lower()])
            else:
                e["name"].add(who)
            e["age"].add(int(age))
            e["files"].setdefault((outfit, view), []).append((int(copy or 0), os.path.join(folder, f)))
        # "지팡이" 가 들어간 하위 폴더 = 지팡이 없는 6장 (86번처럼 지팡이를 든 캐릭터, tools/cane.py)
        for d in sorted(os.listdir(folder)):
            sub = os.path.join(folder, d)
            # "목걸이" 가 들어간 하위 폴더 = 목걸이(금속 버클 목줄) 없는 6장 (101번, tools/collar.py)
            kind = "cane_free" if "지팡이" in nfc(d) else ("collar_free" if "목걸이" in nfc(d) else "")
            # "날개" 하위 폴더 = 몸과 따로 그린 날개 두 프레임 (102번 요정). 번호는 파일 이름 맨 앞에서 읽음
            if os.path.isdir(sub) and "날개" in nfc(d):
                kind = "wings"
            # "외계인" 하위 폴더 = 거죽 속 본모습 6장, "거죽" 하위 폴더 = 벗겨진 거죽 2장 (112번)
            if os.path.isdir(sub) and "외계인" in nfc(d):
                kind = "alien"
            elif os.path.isdir(sub) and "거죽" in nfc(d):
                kind = "skin"
            if not (os.path.isdir(sub) and kind):
                continue
            pngs = [nfc(f) for f in os.listdir(sub) if f.lower().endswith(".png")]
            ids = {"%02d" % int(f.split("_")[0]) for f in pngs if f.split("_")[0].isdigit()}
            for cid in ids:
                if cid in found:
                    found[cid][kind] = sub
    for cid, e in found.items():
        picked = {}
        for key, cands in e["files"].items():
            cands.sort()
            digests = {hashlib.sha1(open(p, "rb").read()).hexdigest() for _, p in cands}
            if len(digests) > 1:
                e["notes"].append("%s_%s 그림이 서로 다른 %d벌 → '%s' 사용" % (key[0], key[1], len(cands), os.path.basename(cands[-1][1])))
            picked[key] = cands[-1][1]
        e["files"] = picked
    return found


def digest(paths):
    h = hashlib.sha1()
    for p in sorted(paths):
        h.update(open(p, "rb").read())
    for t in ("prep_character.py", "accessories.py"):
        h.update(open(os.path.join(HERE, t), "rb").read())
    return h.hexdigest()[:16]


def lineup(tags, out):
    """캐릭터마다 여섯 장을 어두운 바탕에 세워 누끼 테두리를 한눈에 봅니다."""
    rows = []
    for tag in tags:
        d = os.path.join(CHARS, tag)
        info = json.load(open(os.path.join(d, "character.json"), encoding="utf-8"))
        ims = [Image.open(os.path.join(d, info["files"][k])).convert("RGBA")
               for k in ("street_front", "street_back", "gown_front", "gown_back", "body_front", "body_back")]
        rows.append((tag, ims))
    if not rows:
        return
    sc = 0.5
    cw = int(max(im.width for _, ims in rows for im in ims) * sc) + 12
    ch = int(max(im.height for _, ims in rows for im in ims) * sc) + 30
    try:
        ft = ImageFont.truetype(FONT, 12)
    except Exception:
        ft = ImageFont.load_default()
    per = 2  # 한 줄에 캐릭터 2명
    lines = (len(rows) + per - 1) // per
    sheet = Image.new("RGBA", (cw * 6 * per + 8, ch * lines + 8), (38, 30, 46, 255))
    dr = ImageDraw.Draw(sheet)
    for i, (tag, ims) in enumerate(rows):
        ox = 4 + (i % per) * cw * 6
        oy = 4 + (i // per) * ch
        dr.text((ox + 4, oy + 2), tag, fill=(240, 240, 240, 255), font=ft)
        for k, im in enumerate(ims):
            s = im.resize((int(im.width * sc), int(im.height * sc)), Image.NEAREST)
            sheet.alpha_composite(s, (ox + k * cw + (cw - s.width) // 2, oy + ch - s.height - 4))
    sheet.convert("RGB").save(out)


def main():
    ap = argparse.ArgumentParser(description="캐릭터 그림 폴더를 한 번에 게임에 적용")
    ap.add_argument("folders", nargs="+", help="그림이 든 폴더 (하위 폴더는 보지 않음)")
    ap.add_argument("--only", nargs="*", default=None, help="이 번호만 (예: --only 02 14)")
    ap.add_argument("--name", nargs="*", default=[], help="이름 지정 (예: --name 14=한지호 80=김순례)")
    ap.add_argument("--force", action="store_true", help="그림이 안 바뀐 캐릭터도 다시 처리")
    ap.add_argument("--review-dir", default=os.path.join(ROOT, "build", "character_review"))
    ap.add_argument("--no-godot", action="store_true", help="godot 가져오기·selftest 생략")
    ap.add_argument("--dry-run", action="store_true", help="무엇을 할지만 보여 주고 끝")
    a = ap.parse_args()

    roster = load_roster()
    forced = dict(x.split("=", 1) for x in a.name)
    found = scan(a.folders)
    if a.only is not None:
        only = {"%02d" % int(x) for x in a.only}
        found = {k: v for k, v in found.items() if k in only}
    if not found:
        raise SystemExit("파일 이름 규칙(<번호>_<성별>_<나이>_<일상복|검사복|신체>_<정면|후면>.png)에 맞는 그림이 없습니다.")
    os.makedirs(a.review_dir, exist_ok=True)

    results = []
    done_tags = []
    for cid in sorted(found):
        e = found[cid]
        res = {"id": cid, "status": "", "notes": list(e["notes"]), "skipped": [], "warn": []}
        results.append(res)
        old = roster.get(cid, {})
        miss = ["%s_%s" % (o, v) for o in OUTFITS for v in VIEWS if (o, v) not in e["files"]]
        if miss:
            res["status"] = "건너뜀: 빠진 그림 " + ", ".join(miss)
            continue
        if len(e["age"]) != 1 or len(e["sex"]) > 1:
            res["status"] = "건너뜀: 파일마다 나이·성별이 다름 (%s / %s)" % (sorted(e["age"]), sorted(e["sex"]))
            continue
        age = e["age"].pop()
        sex = e["sex"].pop() if e["sex"] else old.get("sex")
        if not sex:
            res["status"] = "건너뜀: 성별을 알 수 없음 (파일 이름에 남성/여성을 넣거나 roster.json 에 적어 주세요)"
            continue
        if old and (old.get("sex") != sex or old.get("age") != age):
            res["notes"].append("기록과 다름: %s %s세 → %s %s세 (파일 이름을 따름)" % (old.get("sex"), old.get("age"), sex, age))
        name = forced.get(cid) or forced.get(str(int(cid))) or old.get("name") or (e["name"].pop() if e["name"] else None)
        if not name:
            name = make_name(cid, sex, age, roster)
            res["notes"].append("새 이름을 붙임")
        tag = "%s_%s_%d" % (cid, name.replace(" ", ""), age)   # 외국 이름의 띄어쓰기는 폴더 이름에서만 뺌
        res.update(name=name, sex=sex, age=age, tag=tag)
        dg = digest(e["files"].values())
        out_dir = os.path.join(CHARS, tag)
        if not a.force and old.get("built") == dg and old.get("name") == name and os.path.exists(os.path.join(out_dir, "character.json")):
            res["status"] = "변경 없음"
            continue
        if a.dry_run:
            res["status"] = "처리 예정"
            continue
        # 이름·나이가 바뀌어 폴더 이름이 달라졌으면 예전 결과물을 치움 (손으로 쓴 보정 파일은 옮겨 둠)
        for d in os.listdir(CHARS) if os.path.isdir(CHARS) else []:
            if d.startswith(cid + "_") and d != tag and os.path.isdir(os.path.join(CHARS, d)):
                ov = os.path.join(CHARS, d, "landmarks_override.json")
                if os.path.exists(ov):
                    os.makedirs(out_dir, exist_ok=True)
                    shutil.copyfile(ov, os.path.join(out_dir, "landmarks_override.json"))
                shutil.rmtree(os.path.join(CHARS, d))
                for f in os.listdir(SOURCE):
                    if f.startswith(d + "_"):
                        fp = os.path.join(SOURCE, f)
                        shutil.rmtree(fp) if os.path.isdir(fp) else os.remove(fp)
                res["notes"].append("예전 폴더 %s 정리" % d)
        with tempfile.TemporaryDirectory() as tmp:
            for (o, v), p in e["files"].items():
                shutil.copyfile(p, os.path.join(tmp, "%s_%s.png" % (o, v)))
            cmd = [sys.executable, os.path.join(HERE, "prep_character.py"), tmp, "--id", cid, "--name", name,
                   "--sex", sex, "--age", str(age), "--keep-source", SOURCE]
            if e.get("cane_free"):
                cmd += ["--cane-free", e["cane_free"]]
                res["notes"].append("지팡이 없는 그림 세트도 함께 (지팡이를 치우면 바뀜)")
            if e.get("wings"):
                cmd += ["--wings", e["wings"]]
                res["notes"].append("날개 두 프레임도 함께 (게임에서 번갈아 그려 날갯짓)")
            if e.get("alien"):
                cmd += ["--alien", e["alien"]]
                res["notes"].append("거죽 속 본모습 세트도 함께 (지퍼를 내리면 바뀜)")
            if e.get("skin"):
                cmd += ["--skin", e["skin"]]
            if e.get("collar_free"):
                cmd += ["--collar-free", e["collar_free"]]
                res["notes"].append("목걸이 없는 그림 세트도 함께 (목걸이를 빼면 바뀜)")
            pr = subprocess.run(cmd, capture_output=True, text=True)
        log = pr.stdout + pr.stderr
        if pr.returncode != 0 or "OK " not in pr.stdout:
            res["status"] = "실패: " + (log.strip().splitlines() or ["알 수 없는 오류"])[-1]
            continue
        for line in pr.stdout.splitlines():
            line = line.strip()
            if line.startswith("- 비움:"):
                res["skipped"].append(line[6:].strip())
            elif line.startswith("! 확인 필요:"):
                res["warn"].append(line[9:].strip())
        subprocess.run([sys.executable, os.path.join(HERE, "fit_review.py"), out_dir,
                        os.path.join(a.review_dir, tag + "_맞춤.png"), "--first", "--cols", "9"], capture_output=True, text=True)
        info = json.load(open(os.path.join(out_dir, "character.json"), encoding="utf-8"))
        res.update(height=info["height_range"], bmi=info["bmi"], acc=len(info["accessories"]))
        res["status"] = "적용" if not res["warn"] else "적용 (확인 필요 %d)" % len(res["warn"])
        roster[cid] = {"name": name, "sex": sex, "age": age, "built": dg}
        if old.get("foreign"):
            roster[cid]["foreign"] = True     # 외모가 외국인이라 외국 이름을 붙인 캐릭터 (2026-12-10 사용자 지적)
        save_roster(roster, [cid])
        done_tags.append(tag)

    if done_tags:
        lineup(done_tags, os.path.join(a.review_dir, "_누끼_전체.png"))

    godot = ""
    if done_tags and not a.no_godot and shutil.which("godot"):
        # 지워진 그림의 가져오기 찌꺼기(.import) 정리 후 가져오기 + 자체 점검
        for base, _, files in os.walk(CHARS):
            for f in files:
                if f.endswith(".import") and not os.path.exists(os.path.join(base, f[:-7])):
                    os.remove(os.path.join(base, f))
        subprocess.run(["godot", "--headless", "--import"], cwd=ROOT, capture_output=True, text=True, timeout=1200)
        # 옷 그림은 손실 압축으로 (용량: 한 명 약 3MB → 0.3MB). 설정이 바뀐 게 있으면 한 번 더 가져오기
        cs = subprocess.run([sys.executable, os.path.join(HERE, "char_import_settings.py")], capture_output=True, text=True)
        if "바꾼 설정: 0" not in cs.stdout:
            subprocess.run(["godot", "--headless", "--import"], cwd=ROOT, capture_output=True, text=True, timeout=1200)
        st = subprocess.run(["godot", "--headless", "--", "--selftest"], cwd=ROOT, capture_output=True, text=True, timeout=600)
        lines = [ln for ln in st.stdout.splitlines() if ln.startswith("SELFTEST") or "없음" in ln or "안 맞는" in ln or "태어나기 전" in ln]
        godot = "\n".join(lines) or "selftest 결과를 읽지 못했습니다"

    # 보고서
    md = ["# 캐릭터 일괄 적용 결과", "", "| 번호 | 이름 | 성별·나이 | 키(cm) | BMI | 액세서리 | 결과 |", "|---|---|---|---|---|---|---|"]
    for r in results:
        md.append("| %s | %s | %s %s | %s | %s | %s | %s |" % (
            r["id"], r.get("name", "-"), r.get("sex", "-"), r.get("age", "-"),
            "~".join(map(str, r["height"])) if "height" in r else "-", r.get("bmi", "-"), r.get("acc", "-"), r["status"]))
    for r in results:
        if r["notes"] or r["skipped"] or r["warn"]:
            md += ["", "## %s %s" % (r["id"], r.get("name", ""))]
            md += ["- 참고: " + n for n in r["notes"]]
            md += ["- 확인 필요(몸 밖으로 나감): " + n for n in r["warn"]]
            if r["skipped"]:
                md.append("- 자리 없어 비운 물건 %d개 (이 캐릭터에게는 나오지 않음): %s" % (len(r["skipped"]), "; ".join(r["skipped"])))
    if godot:
        md += ["", "## 게임 자체 점검", "```", godot, "```"]
    md += ["", "점검표 그림: `<캐릭터>_맞춤.png` (액세서리), `_누끼_전체.png` (테두리)"]
    open(os.path.join(a.review_dir, "report.md"), "w", encoding="utf-8").write("\n".join(md) + "\n")

    for r in results:
        print("%s %-6s %s %s  %s" % (r["id"], r.get("name", "-"), r.get("sex", "-"), r.get("age", "-"), r["status"]))
        for n in r["notes"]:
            print("     ·", n)
        for n in r["warn"]:
            print("     ! 확인 필요:", n)
        if r["skipped"]:
            print("     - 자리 없어 비운 물건 %d개" % len(r["skipped"]))
    if godot:
        print(godot)
    print("점검표:", a.review_dir)
    bad = [r for r in results if r["status"].startswith(("건너뜀", "실패"))]
    sys.exit(1 if bad or "FAIL" in godot else 0)


if __name__ == "__main__":
    main()
