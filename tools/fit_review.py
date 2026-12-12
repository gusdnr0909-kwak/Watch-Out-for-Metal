#!/usr/bin/env python3
"""액세서리 맞춤 점검표.

prep_character.py 가 만든 캐릭터 폴더를 읽어, 액세서리 하나하나를 그 그림 위에 올린 확대 컷을 한 장에 모읍니다.
새 캐릭터 세트를 넣은 뒤 위치가 잘 맞았는지 한눈에 확인하는 용도입니다.

  python3 tools/fit_review.py assets/characters/01_서하윤_22 /tmp/fit.png [--group head|arm|body|all] [--marks]
"""
import argparse
import json
import os

from PIL import Image, ImageDraw, ImageFont

GROUPS = {
    "head": ("face", "eyes", "nose", "brow", "lip", "ear_", "ear_back_", "hair_side_", "head_top", "hair_back", "neck"),
    "arm": ("wrist_", "hand_", "forearm_", "arm_upper_"),
    "body": ("belly", "chest", "hip_", "ankle_", "back_upper"),
}
FONT = os.path.join(os.path.dirname(__file__), "..", "assets", "fonts", "Galmuri11.ttf")


def _font(sz):
    try:
        return ImageFont.truetype(FONT, sz)
    except Exception:
        return ImageFont.load_default()


def item_names():
    """게임 데이터(scripts/data/db.gd)에서 아이템 한글 이름을 읽어 옵니다."""
    import re
    path = os.path.join(os.path.dirname(__file__), "..", "scripts", "data", "db.gd")
    try:
        src = open(path, encoding="utf-8").read()
    except OSError:
        return {}
    return dict(re.findall(r'"id": "(\w+)",(?: "(?:min_age|male_rate|female_boost)": [\d.]+,)* "name": "([^"]+)"', src))


def group_of(anchor):
    for g, keys in GROUPS.items():
        for k in keys:
            if anchor == k or (k.endswith("_") and anchor.startswith(k)):
                return g
    return "body"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("char_dir")
    ap.add_argument("out")
    ap.add_argument("--group", default="all")
    ap.add_argument("--outfit", default="all", help="street / gown / body / all")
    ap.add_argument("--only", default="", help="쉼표로 나눈 아이템 id 만 보기")
    ap.add_argument("--first", action="store_true", help="아이템마다 첫 자리 하나만 (요약용)")
    ap.add_argument("--zoom", type=int, default=3)
    ap.add_argument("--cols", type=int, default=8)
    ap.add_argument("--marks", action="store_true", help="기준점(랜드마크)도 찍어 보기")
    a = ap.parse_args()

    info = json.load(open(os.path.join(a.char_dir, "character.json"), encoding="utf-8"))
    base = {}
    for key, f in info["files"].items():
        base[key] = Image.open(os.path.join(a.char_dir, f)).convert("RGBA")
    tiles = []
    names = item_names()
    seen = set()
    for acc in info["accessories"]:
        g = group_of(acc["anchor"])
        if a.group != "all" and g != a.group:
            continue
        if a.only and acc["item"] not in a.only.split(","):
            continue
        if a.first:
            if acc["item"] in seen:
                continue
            seen.add(acc["item"])
        outfits = [o for o in ("street", "gown") if acc["shows"].get(o, "none") != "none"] or ["body"]
        if a.outfit != "all":
            outfits = [o for o in outfits if o == a.outfit]
        if a.first:
            outfits = outfits[-1:]
        for outfit in outfits:
            im = base[outfit + "_" + acc["view"]].copy()
            f = acc.get("file_" + outfit, acc["file"]) if outfit != "body" else acc["file"]
            spr = Image.open(os.path.join(a.char_dir, f)).convert("RGBA")
            x, y = acc.get("pos_" + outfit, acc["pos"]) if outfit != "body" else acc["pos"]
            im.alpha_composite(spr, (max(0, int(x)), max(0, int(y))))
            w, h = spr.size
            half = {"head": 80, "arm": 60, "body": 90}[g]
            if acc["anchor"] in ("face", "eyes", "head_top"):
                half = 130
            cx, cy = x + w / 2, y + h / 2
            box = (int(cx - half), int(cy - half), int(cx + half), int(cy + half))
            crop = Image.new("RGBA", (half * 2, half * 2), (176, 186, 194, 255))
            part = im.crop(box)
            crop.alpha_composite(part)
            if a.marks:
                d = ImageDraw.Draw(crop)
                for k, v in info["landmarks"][acc["view"]].items():
                    if len(v) == 2 and v[1] != 0 and box[0] <= v[0] < box[2] and box[1] <= v[1] < box[3]:
                        d.point((v[0] - box[0], v[1] - box[1]), fill=(0, 255, 255, 255))
            z = a.zoom if half * 2 * a.zoom <= 420 else max(1, 420 // (half * 2))
            crop = crop.resize((crop.width * z, crop.height * z), Image.NEAREST)
            view_ko = {"front": "앞", "back": "뒤"}[acc["view"]]
            tiles.append((crop, "%s  (%s·%s)" % (names.get(acc["item"], acc["item"]), acc["anchor"], view_ko)))
    if not tiles:
        raise SystemExit("no accessories in group")
    tw = max(t[0].width for t in tiles)
    th = max(t[0].height for t in tiles) + 18
    cols = min(a.cols, len(tiles))
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * (tw + 6) + 6, rows * (th + 6) + 6), (40, 46, 52, 255))
    d = ImageDraw.Draw(sheet)
    ft = _font(12)
    for i, (im, label) in enumerate(tiles):
        x = 6 + (i % cols) * (tw + 6)
        y = 6 + (i // cols) * (th + 6)
        sheet.alpha_composite(im, (x, y + 18))
        d.text((x + 2, y + 2), label, fill=(230, 240, 240, 255), font=ft)
    sheet.convert("RGB").save(a.out)
    print("fit review:", a.out, len(tiles), "tiles")


if __name__ == "__main__":
    main()
