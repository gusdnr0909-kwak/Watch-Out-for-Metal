#!/usr/bin/env python3
"""액세서리 맞춤 결과를 캐릭터 전원에 대해 숫자와 그림으로 점검합니다 (2026-12-14).

  python3 tools/fit_audit.py                       # 전원: 허공에 뜬 물건, 옷 그림에서 더 삐져나온 물건 수
  python3 tools/fit_audit.py --only 76 77          # 그 번호만
  python3 tools/fit_audit.py --sheet out.png 58,watch,wrist_r,front,street 83,earring,ear_l,back,gown ...
                                                   # 그 물건 둘레를 확대한 그림표 (번호,물건,자리,면,옷[street|gown|body])
  python3 tools/fit_audit.py --sheet out.png --before <다른 저장소 사본> ...
                                                   # 위아래로 전(그 사본)·후(지금) 비교. 사본은 `git worktree add /tmp/before HEAD` 로 만듦

보는 것 (물건 하나 × 옷 하나마다, 게임이 그리는 것과 같은 그림·같은 자리):
  on_fig   물건 그림이 그 옷 그림의 사람 위에 올라간 비율
  drop     신체 그림에서보다 그 옷 그림에서 얼마나 더 삐져나왔는지 (팔이 옆에 그려진 옷 그림에서 띠가 팔 밖으로 나가면 커짐)
정상인 것: 111번(투명인간이라 전부 허공), 108번 큰 머리의 귀걸이, 머리 가장자리에 걸치는 보청기·머리띠.
"""
import argparse
import collections
import glob
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DANGLING = ("earring", "earring_drop", "earring_chandelier", "earring_heart")
NOT_FITTED = ("prosthesis", "cane", "collar")
KO_CTX = {"street": "일상복", "gown": "검사복", "body": "신체"}
KO_VIEW = {"front": "앞", "back": "뒤"}


def char_dirs(root, only=None):
    out = []
    for base in ("assets/characters", "assets/characters_special"):
        for cj in sorted(glob.glob(os.path.join(root, base, "*", "character.json"))):
            d = os.path.dirname(cj)
            if only and os.path.basename(d).split("_")[0] not in only:
                continue
            out.append(d)
    return out


def _window(m, x, y, shape):
    H, W = m.shape
    h, w = shape
    out = np.zeros((h, w), bool)
    gx0, gy0, gx1, gy1 = max(0, x), max(0, y), min(W, x + w), min(H, y + h)
    if gx1 > gx0 and gy1 > gy0:
        out[gy0 - y:gy1 - y, gx0 - x:gx1 - x] = m[gy0:gy1, gx0:gx1]
    return out


def placed(a, ctx):
    """게임이 그 옷에서 쓰는 그림 파일과 자리 (character_stage._acc_pos, CharLib.acc_image 와 같은 규칙)."""
    if ctx == "body":
        return a["file"], a["pos"]
    return a.get("file_" + ctx, a["file"]), a.get("pos_" + ctx, a["pos"])


def measure(root, only=None):
    rows = []
    for d in char_dirs(root, only):
        info = json.load(open(os.path.join(d, "character.json"), encoding="utf-8"))
        tag = os.path.basename(d)
        fig = {k: np.array(Image.open(os.path.join(d, f)).convert("RGBA"))[:, :, 3] > 0 for k, f in info["files"].items()}
        for a in info["accessories"]:
            for ctx in ("street", "gown", "body"):
                r = dict(tag=tag, item=a["item"], anchor=a["anchor"], view=a["view"], ctx=ctx,
                         mode="full" if ctx == "body" else a["shows"].get(ctx, "full"))
                rows.append(r)
                if r["mode"] == "none":
                    continue
                f, pos = placed(a, ctx)
                fp = os.path.join(d, f)
                if not os.path.exists(fp):
                    r["missing"] = f
                    continue
                al = np.array(Image.open(fp).convert("RGBA"))[:, :, 3] > 76
                r["n"] = int(al.sum())
                if r["n"]:
                    r["on_fig"] = float((al & _window(fig[ctx + "_" + a["view"]], int(pos[0]), int(pos[1]), al.shape)).sum()) / r["n"]
    return rows


def report(rows):
    body = {(r["tag"], r["item"], r["anchor"], r["view"]): r for r in rows if r["ctx"] == "body"}
    missing = [r for r in rows if "missing" in r]
    empty = [r for r in rows if r["mode"] != "none" and "missing" not in r and not r.get("n")]
    print("물건 × 옷 %d 줄, 그림 파일 없음 %d, 빈 그림 %d" % (len(rows), len(missing), len(empty)))
    for r in missing[:20]:
        print("   파일 없음:", r["tag"], r["missing"])
    air = collections.defaultdict(list)
    drop = collections.Counter()
    drop_chars = collections.defaultdict(set)
    total = collections.Counter()
    for r in rows:
        if r["mode"] == "none" or not r.get("n") or r["item"] in NOT_FITTED:
            continue
        if r["on_fig"] < (0.12 if r["item"] in DANGLING else 0.7):
            air[r["tag"]].append(r)
        if r["ctx"] == "body" or r["tag"].startswith("111_"):
            continue
        b = body.get((r["tag"], r["item"], r["anchor"], r["view"]))
        an = r["anchor"][:-2] if r["anchor"].endswith("_b") else r["anchor"]
        cls = an.rsplit("_", 1)[0] if an[-2:] in ("_r", "_l") else an
        total[(cls, r["ctx"])] += 1
        if b and b.get("n") and b["on_fig"] - r["on_fig"] > 0.12:
            drop[(cls, r["ctx"])] += 1
            drop_chars[(cls, r["ctx"])].add(r["tag"].split("_")[0])
    print("\n[허공] 사람 위에 올라간 비율이 낮은 물건 (늘어지는 귀걸이는 12%, 나머지는 70% 미만)")
    for t in sorted(air):
        L = air[t]
        if len(L) >= 40:
            print("  %s %d 개 (%s)" % (t, len(L), ", ".join("%s %d" % (KO_CTX[k], v) for k, v in collections.Counter(r["ctx"] for r in L).items())))
            continue
        print("  %s %d 개" % (t, len(L)))
        for r in L:
            print("      %s @ %s %s %s  %.0f%%" % (r["item"], r["anchor"], KO_VIEW[r["view"]], KO_CTX[r["ctx"]], r["on_fig"] * 100))
    print("\n[옷 그림에서 더 삐져나옴] 신체 그림보다 12%p 넘게 사람 밖으로 나간 물건 수 (자리 종류 × 옷)")
    for k in sorted(total):
        if drop[k]:
            print("  %-12s %-4s %5d 개 중 %4d   캐릭터 %s" % (k[0], KO_CTX[k[1]], total[k], drop[k], " ".join(sorted(drop_chars[k]))[:120]))
    if not drop:
        print("  없음")


_font = None
_names = None


def item_name(item):
    """게임에 나오는 물건 이름 (scripts/data/db.gd 의 ITEMS). 없으면 id 그대로."""
    global _names
    if _names is None:
        import re
        src = open(os.path.join(ROOT, "scripts/data/db.gd"), encoding="utf-8").read()
        _names = dict(re.findall(r'\{"id": "([a-z_0-9]+)",[^\n]*?"name": "([^"]+)"', src))
    return _names.get(item, item)


def tile(root, num, item, anchor, view, ctx, half=70, zoom=3):
    """그 물건 둘레를 확대한 그림 조각과 설명. 그 옷에서 안 보이는 물건은 물건 없이, 아예 빠진 물건은 붉은 빈 칸."""
    global _font
    if _font is None:
        _font = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/Galmuri11.ttf"), 12)
    side = " 오른쪽" if anchor.endswith("_r") else (" 왼쪽" if anchor.endswith("_l") else "")
    lab = "%s번 %s%s (%s·%s)" % (num, item_name(item), side, KO_VIEW[view], KO_CTX[ctx])
    ds = char_dirs(root, {num})
    info = json.load(open(os.path.join(ds[0], "character.json"), encoding="utf-8")) if ds else {"accessories": []}
    a = next((e for e in info["accessories"] if (e["item"], e["anchor"], e["view"]) == (item, anchor, view)), None)
    if a is None:
        return Image.new("RGBA", (half * 2 * zoom, half * 2 * zoom), (90, 60, 60, 255)), lab + " [안 나옴]"
    d = ds[0]
    im = Image.open(os.path.join(d, info["files"][ctx + "_" + view])).convert("RGBA")
    f, pos = placed(a, ctx)
    spr = Image.open(os.path.join(d, f)).convert("RGBA")
    x, y = int(pos[0]), int(pos[1])
    if ctx != "body" and a["shows"].get(ctx, "full") == "none":
        lab += " [옷에 가림]"
    else:
        tmp = Image.new("RGBA", im.size, (0, 0, 0, 0))
        tmp.paste(spr, (x, y))
        im = Image.alpha_composite(im, tmp)
    cx, cy = x + spr.width // 2, y + spr.height // 2
    half = max(half, int(max(spr.size) * 0.75))
    bg = Image.new("RGBA", (half * 2, half * 2), (176, 186, 194, 255))
    bg.alpha_composite(im.crop((cx - half, cy - half, cx + half, cy + half)))
    z = max(1, min(zoom, 330 // (half * 2)))
    return bg.resize((bg.width * z, bg.height * z), Image.NEAREST), lab


def sheet(path, specs, before=None, cols=6):
    roots = ([before] if before else []) + [ROOT]
    rows_ = [[tile(r, *s) for s in specs] for r in roots]
    tw = max(t[0].width for row in rows_ for t in row)
    th = max(t[0].height for row in rows_ for t in row) + 16
    cols = min(cols, len(specs))
    k = len(roots)
    lines = (len(specs) + cols - 1) // cols
    sh = Image.new("RGBA", (cols * (tw + 4) + 4, lines * (k * th + 10) + 4), (40, 46, 52, 255))
    dr = ImageDraw.Draw(sh)
    for i in range(len(specs)):
        for j in range(k):
            im, lab = rows_[j][i]
            x = 4 + (i % cols) * (tw + 4)
            y = 4 + (i // cols) * (k * th + 10) + j * th
            sh.alpha_composite(im, (x, y + 16))
            head = "" if k == 1 else ("전 " if j == 0 else "후 ")
            dr.text((x + 1, y + 1), head + lab, fill=(255, 230, 120, 255) if (k == 2 and j == 0) else (140, 255, 200, 255), font=_font)
    sh.convert("RGB").save(path)
    print(path, sh.size)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", nargs="*", help="캐릭터 번호")
    ap.add_argument("--sheet", help="그림표를 저장할 경로")
    ap.add_argument("--before", help="비교할 예전 저장소 사본의 경로")
    ap.add_argument("--cols", type=int, default=6)
    ap.add_argument("specs", nargs="*", help="번호,물건,자리,면,옷")
    args = ap.parse_args()
    if args.sheet:
        if not args.specs:
            sys.exit("그림표에 넣을 물건을 번호,물건,자리,면,옷 으로 적어 주세요")
        sheet(args.sheet, [s.split(",") for s in args.specs], args.before, args.cols)
    else:
        report(measure(ROOT, set(args.only) if args.only else None))
