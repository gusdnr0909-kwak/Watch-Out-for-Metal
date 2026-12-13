#!/usr/bin/env python3
"""목걸이(금속 버클 목줄)를 한 캐릭터: 목걸이 물건 + 목걸이 없는 그림 세트 (2026-12-12 사용자, 101번 방사선사 모드 전용).

사용자가 준 그림은 두 벌입니다: 목걸이를 한 6장과, 하위 폴더 "목걸이 미착용" 의 6장.
두 벌은 목 둘레만 다르고 나머지는 같은 그림이라,
- 두 벌을 같은 틀로 자르고(prep_character.py --collar-free), 목걸이 없는 벌은 assets/characters_special/<태그>_목걸이없음 에 따로 맞춤,
- 두 그림이 서로 다른 곳(= 목걸이)을 "collar" 물건으로 굽고 (앞에선 띠만, 뒤에선 금속 버클이 보임),
- 목걸이를 누르면 게임이 목걸이 없는 세트로 통째로 바꿉니다 (character_stage.gd, 지팡이와 같은 방식).
- 목걸이를 한 채로는 목 자리 물건(다른 목걸이·초커·목 문신)을 붙이지 않습니다.
add_characters.py 가 캐릭터 그림 옆에 "목걸이" 가 들어간 하위 폴더를 보면 알아서 --collar-free 로 넘깁니다.
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

import cane

NECK_ANCHORS = ("neck", "neck_side_r", "neck_side_l", "neck_mid")


def collar_mask(base, free):
    """기본 그림에서 목걸이 픽셀: 목걸이 없는 그림과 색이 다른 곳 가운데 가장 큰 덩어리(들)."""
    diff = np.abs(base.astype(int) - free.astype(int)).max(2) > 24
    diff &= base[:, :, 3] > 0
    diff = ndimage.binary_closing(diff, iterations=1) & (base[:, :, 3] > 0)
    lab, k = ndimage.label(diff)
    if k == 0:
        return diff
    sizes = ndimage.sum(diff, lab, range(1, k + 1))
    keep = np.zeros_like(diff)
    for i, s in enumerate(sizes):
        if s >= max(60, sizes.max() * 0.03):       # 자잘한 점은 버림
            keep |= lab == i + 1
    return keep


def build(out_dir, imgs, free_imgs):
    """imgs/free_imgs: {(outfit, view): RGBA 배열} 같은 틀로 잘린 두 벌. 목걸이 물건 항목(앞·뒤)을 굽고 돌려줌."""
    acc_dir = os.path.join(out_dir, "acc")
    os.makedirs(acc_dir, exist_ok=True)
    entries = []
    for v in ("front", "back"):
        masks = {o: collar_mask(imgs[(o, v)], free_imgs[(o, v)]) for o in ("body", "street", "gown")}
        union = masks["body"] | masks["street"] | masks["gown"]
        if union.sum() < 200:
            continue
        ys, xs = np.where(union)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        entry = {"item": "collar", "anchor": "collar", "view": v, "pos": [int(x0), int(y0)],
                 "size": [int(x1 - x0), int(y1 - y0)], "shows": {}}
        for o, m in masks.items():
            arr = np.zeros((y1 - y0, x1 - x0, 4), np.uint8)
            sub = m[y0:y1, x0:x1]
            arr[sub] = imgs[(o, v)][y0:y1, x0:x1][sub]
            fn = "collar_collar_%s%s.png" % (v, "" if o == "body" else "_" + o)
            Image.fromarray(arr).save(os.path.join(acc_dir, fn), optimize=True)
            if o == "body":
                entry["file"] = "acc/" + fn
            else:
                entry["file_" + o] = "acc/" + fn
                entry["shows"][o] = "full" if m.sum() > 150 else "none"
        entries.append(entry)
    return entries


def shared_items(placed, free_acc):
    """목걸이를 한 채로 붙일 수 있는 물건: 두 벌에서 같은 자리에 놓이고, 목 자리가 아닌 것."""
    ok = cane.shared_items([a for a in placed if a["item"] != "collar"], free_acc)
    return [k for k in ok if k.split(":", 1)[1] not in NECK_ANCHORS]
