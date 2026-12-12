#!/usr/bin/env python3
"""지팡이를 든 캐릭터: 지팡이 물건 + 지팡이 없는 그림 세트 (2026-12-10 사용자 요청, 86번).

사용자가 준 그림은 두 벌입니다: 지팡이를 든 6장과, 하위 폴더 "지팡이 미사용" 의 6장.
두 벌은 팔 자세가 달라서 지팡이만 오려 붙일 수 없습니다. 그래서
- 두 벌을 같은 틀로 자르고(prep_character.py --cane-free), 지팡이 없는 벌은 assets/characters_special/<태그>_지팡이없음 에 따로 맞춤,
- 지팡이 그림(밝은 회색 막대 + 빨간 띠 + 끝 고무)을 "지팡이 없는 그림엔 없는 곳"에서 찾아 "cane" 물건으로 굽고,
- 지팡이를 치우면 게임이 지팡이 없는 세트로 통째로 바꿉니다 (character_stage.gd).
- 지팡이를 든 채로 붙일 물건은 두 벌에서 거의 같은 자리에 놓이는 것만 (cane_ok).
add_characters.py 가 캐릭터 그림 옆에 "지팡이" 가 들어간 하위 폴더를 보면 알아서 --cane-free 로 넘깁니다.
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage


def cane_mask(base, free):
    """기본 그림에서 지팡이 픽셀: 무채색(밝은 막대·윤곽)이나 빨간 띠, 지팡이 없는 그림엔 없는 곳, 세로로 긴 덩어리."""
    rgb = base[:, :, :3].astype(int)
    al = base[:, :, 3] > 0
    sat = rgb.max(2) - rgb.min(2)
    grey = (sat < 40) & al
    red = (rgb[:, :, 0] > 150) & (rgb[:, :, 1] < 90) & (rgb[:, :, 2] < 90) & al
    cand = (grey | red) & (free[:, :, 3] == 0)
    cand = ndimage.binary_closing(cand, iterations=2) & al
    core = ndimage.binary_opening(cand, iterations=2)     # 가는 윤곽선 찌꺼기는 버림
    lab, k = ndimage.label(core)
    keep = np.zeros_like(cand)
    for i in range(1, k + 1):
        comp = lab == i
        ys, xs = np.where(comp)
        bright = (rgb[comp].max(1) > 180).sum()
        if ys.max() - ys.min() > 200 and bright > 300:
            keep |= comp
    keep = ndimage.binary_dilation(keep, iterations=3) & cand   # 테두리까지 다시
    return keep


def build(out_dir, imgs, free_imgs):
    """imgs/free_imgs: {(outfit, view): RGBA 배열} 같은 틀로 잘린 두 벌. 지팡이 물건 항목(앞·뒤)을 굽고 돌려줌."""
    acc_dir = os.path.join(out_dir, "acc")
    os.makedirs(acc_dir, exist_ok=True)
    entries = []
    for v in ("front", "back"):
        masks = {o: cane_mask(imgs[(o, v)], free_imgs[(o, v)]) for o in ("body", "street", "gown")}
        union = masks["body"] | masks["street"] | masks["gown"]
        if union.sum() < 500:
            continue
        ys, xs = np.where(union)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        entry = {"item": "cane", "anchor": "cane", "view": v, "pos": [int(x0), int(y0)],
                 "size": [int(x1 - x0), int(y1 - y0)], "shows": {}}
        for o, m in masks.items():
            arr = np.zeros((y1 - y0, x1 - x0, 4), np.uint8)
            sub = m[y0:y1, x0:x1]
            arr[sub] = imgs[(o, v)][y0:y1, x0:x1][sub]
            fn = "cane_cane_%s%s.png" % (v, "" if o == "body" else "_" + o)
            Image.fromarray(arr).save(os.path.join(acc_dir, fn), optimize=True)
            if o == "body":
                entry["file"] = "acc/" + fn
            else:
                entry["file_" + o] = "acc/" + fn
                entry["shows"][o] = "full" if m.sum() > 300 else "none"
        entries.append(entry)
    return entries


def shared_items(placed, free_acc, tol=24):
    """지팡이를 든 채로 붙일 수 있는 물건: 지팡이 없는 그림에도 같은 물건·자리가 있고, 앞·뒤 모두 거의 같은 곳에 놓이는 것.
    (지팡이를 치우면 그림이 통째로 바뀌므로, 자리가 크게 다르면 물건이 튀어 보임 — 지팡이 쥔 손·팔 쪽이 여기서 빠짐)"""
    def index(lst):
        d = {}
        for a in lst:
            d.setdefault("%s:%s" % (a["item"], a["anchor"]), {})[a["view"]] = a
        return d
    A, B = index(placed), index(free_acc)
    ok = []
    for key, pa in A.items():
        if key.startswith("cane:") or key not in B:
            continue
        pb = B[key]
        if set(pa) != set(pb):
            continue
        good = True
        for v in pa:
            ca = (pa[v]["pos"][0] + pa[v]["size"][0] / 2, pa[v]["pos"][1] + pa[v]["size"][1] / 2)
            cb = (pb[v]["pos"][0] + pb[v]["size"][0] / 2, pb[v]["pos"][1] + pb[v]["size"][1] / 2)
            if abs(ca[0] - cb[0]) > tol or abs(ca[1] - cb[1]) > tol:
                good = False
            # 옷 그림에 따로 맞춘 자리(pos_<옷>)·보임 여부도 두 벌이 같아야 함 (그림을 바꿀 때 물건이 튀지 않게)
            for o in ("street", "gown"):
                qa, qb = pa[v].get("pos_" + o, pa[v]["pos"]), pb[v].get("pos_" + o, pb[v]["pos"])
                if abs(qa[0] - qb[0]) > tol or abs(qa[1] - qb[1]) > tol:
                    good = False
                if (pa[v]["shows"].get(o) == "none") != (pb[v]["shows"].get(o) == "none"):
                    good = False
        if good:
            ok.append(key)
    return sorted(ok)
