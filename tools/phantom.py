#!/usr/bin/env python3
"""보이지 않는 몸(111번 투명인간)의 '있을 법한 몸' 만들기 (2026-12-13 사용자).

투명인간 그림은 옷과 속옷만 있고 몸이 없어서, 부위 찾기(얼굴·귀·손목…)와 액세서리 맞춤이 기댈 살이 없습니다.
그래서 체형이 비슷한 다른 캐릭터(기증자)의 신체 그림을 투명인간의 검사복에 맞춰 놓고, 그 몸을 기준으로
액세서리를 굽습니다. 이 몸은 계산에만 쓰고 게임 그림에는 들어가지 않습니다 → 물건만 허공에 떠 보임.

맞추는 법: 기증자의 '검사복이 가린 곳'(…_검사복_*_cover.png)과 투명인간의 검사복 그림을
세로 길이·가로 중심으로 겹침 (앞·뒤 따로).

landmarks_override.json:  "phantom": {"donor": "01_서하윤_22"}
  선택: "scale": 0.95 (자동 대신 직접), "shift": {"front": [dx, dy], "back": [dx, dy]} (그림 픽셀만큼 더 밀기)

직접 실행하면 겹쳐 본 확인 그림을 만듭니다:
  python3 tools/phantom.py <투명인간 그림 폴더> <기증자 태그> out.png
"""
import json
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
CHARS = os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))


def _bbox(m):
    ys = np.where(m.any(axis=1))[0]
    xs = np.where(m.any(axis=0))[0]
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def build(imgs, donor_tag, opt=None):
    """imgs: {(옷, 면): RGBA 배열} (투명인간, 자르기 전 틀). 돌려줌: {"front": RGBA, "back": RGBA} 같은 틀에 놓은 기증자의 몸."""
    opt = opt or {}
    d = os.path.join(CHARS, donor_tag)
    meta = json.load(open(os.path.join(d, "character.json"), encoding="utf-8"))
    out = {}
    scale = opt.get("scale")
    for v in ("front", "back"):
        gown = imgs[("gown", v)][:, :, 3] > 0
        cov = np.array(Image.open(os.path.join(d, meta["files"]["gown_" + v].replace(".png", "_cover.png"))).convert("L")) > 127
        body = Image.open(os.path.join(d, meta["files"]["body_" + v])).convert("RGBA")
        b0, b1 = _bbox(cov), _bbox(gown)
        s = float(scale) if scale else (b1[3] - b1[1]) / float(b0[3] - b0[1])
        if not scale:
            scale = s          # 뒤도 앞과 같은 배율
        w, h = int(round(body.width * s)), int(round(body.height * s))
        small = np.array(body.resize((w, h), Image.NEAREST))
        small[small[:, :, 3] < 128] = 0
        # 기증자 검사복의 위쪽 가운데가 투명인간 검사복의 위쪽 가운데에 오게
        ox = int(round((b1[0] + b1[2]) / 2.0 - (b0[0] + b0[2]) / 2.0 * s))
        oy = int(round(b1[1] - b0[1] * s))
        sh = (opt.get("shift") or {}).get(v, [0, 0])
        ox, oy = ox + int(sh[0]), oy + int(sh[1])
        H, W = gown.shape
        canvas = np.zeros((H, W, 4), dtype=np.uint8)
        x0, y0 = max(0, ox), max(0, oy)
        x1, y1 = min(W, ox + w), min(H, oy + h)
        canvas[y0:y1, x0:x1] = small[y0 - oy:y1 - oy, x0 - ox:x1 - ox]
        out[v] = canvas
    return out


def over(top, under):
    """옷(top)을 몸(under) 위에 얹은 그림. 둘 다 알파가 0/255."""
    o = under.copy()
    m = top[:, :, 3] > 0
    o[m] = top[m]
    return o


if __name__ == "__main__":
    folder, donor, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    sys.path.insert(0, HERE)
    import prep_character as PC
    imgs = {}
    for f in sorted(os.listdir(folder)):
        if f.lower().endswith(".png"):
            o, v = PC.classify(f)
            if o and v:
                imgs[(o, v)] = PC.load_parts(os.path.join(folder, f))
    ph = build(imgs, donor, json.loads(sys.argv[4]) if len(sys.argv) > 4 else None)
    tiles = []
    for v in ("front", "back"):
        for o in ("street", "gown", "body"):
            base = Image.new("RGBA", (imgs[(o, v)].shape[1], imgs[(o, v)].shape[0]), (60, 70, 84, 255))
            g = Image.fromarray(ph[v])
            g.putalpha(g.getchannel("A").point(lambda a: 110 if a else 0))
            base.alpha_composite(g)
            base.alpha_composite(Image.fromarray(imgs[(o, v)]))
            tiles.append(base)
    sheet = Image.new("RGB", (tiles[0].width * 6 // 2, tiles[0].height // 2))
    for i, t in enumerate(tiles):
        sheet.paste(t.resize((t.width // 2, t.height // 2), Image.NEAREST).convert("RGB"), (i * t.width // 2, 0))
    sheet.save(dst)
