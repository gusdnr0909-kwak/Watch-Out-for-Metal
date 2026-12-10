#!/usr/bin/env python3
"""한쪽 팔이 없는 캐릭터의 의수(액세서리) 굽기. 2026-12-10 사용자 요청.

"정상 팔처럼 생겼는데 좌우대칭으로, 이음새가 있어서 누르면 액세서리처럼 제거되는" 의수.
- 신체 그림을 몸 중심축으로 좌우 뒤집어, 원래 그림에 없는 쪽 팔(가장 큰 덩어리)을 의수 모양으로 씁니다.
- 옷 그림마다: 소매·옷에 이미 가린 곳은 빼고, 보이는 맨 윗줄에 금속 이음새(어두운 줄 + 은색 띠)를 그립니다.
- 캐릭터 폴더의 landmarks_override.json 에 "prosthesis": true 가 있으면 tools/prep_character.py 가 부릅니다.
결과 항목: item "prosthesis", anchor "arm_stump" (정면·후면). 게임은 이 캐릭터가 나올 때 확률로 끼고 나옵니다 (DB.PROSTHESIS_CHANCE).
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage

DARK = (58, 63, 70, 255)
METAL = (154, 163, 173, 255)
SHINE = (201, 206, 211, 255)


def mirror_axis(mask):
    """좌우로 뒤집었을 때 가장 많이 겹치는 중심축(그림 x, 2배 값)을 찾음."""
    h, w = mask.shape
    best, best_k = -1, w
    flipped = mask[:, ::-1]
    for s in range(-80, 81):
        sh = np.roll(flipped, s, axis=1)
        k = int((mask & sh).sum())
        if k > best:
            best, best_k = k, s
    return best_k


def missing_arm(body):
    m = body[:, :, 3] > 0
    s = mirror_axis(m)
    fl = np.roll(body[:, ::-1], s, axis=1)
    fm = fl[:, :, 3] > 0
    diff = fm & ~ndimage.binary_dilation(m, iterations=2)
    diff = ndimage.binary_opening(diff, iterations=2)
    lab, k = ndimage.label(diff)
    if k == 0:
        return None, None
    sizes = ndimage.sum(diff, lab, range(1, k + 1))
    arm = lab == (int(np.argmax(sizes)) + 1)
    if arm.sum() < 0.01 * m.sum():
        return None, None
    # 팔 덩어리에 붙은 외곽선까지 (뒤집은 그림의 진한 테두리 포함)
    arm = ndimage.binary_dilation(arm, iterations=2) & fm & ~m
    return arm, fl


def _close(a, b, t=40):
    return (np.abs(a[:, :, :3].astype(int) - b[:, :, :3].astype(int)).sum(2) < t) & (a[:, :, 3] > 0) & (b[:, :, 3] > 0)


def _seam(arr, mask):
    """각 세로줄의 맨 윗부분(남은 팔·소매와 만나는 곳)에 이음새."""
    ys, xs = np.where(mask)
    if len(xs) == 0:
        return
    top = {}
    for y, x in zip(ys, xs):
        if x not in top or y < top[x]:
            top[x] = y
    # 너무 아래쪽(손끝 쪽 기울어진 가장자리)은 빼고, 팔 윗선만
    ymin = min(top.values())
    for x, y in top.items():
        if y > ymin + 14:
            continue
        for k, col in enumerate([DARK, DARK, METAL, SHINE, METAL, DARK]):
            if y + k < arr.shape[0] and mask[y + k, x]:
                arr[y + k, x] = col


def build(out_dir, imgs, tag_note=""):
    acc_dir = os.path.join(out_dir, "acc")
    os.makedirs(acc_dir, exist_ok=True)
    entries = []
    for v in ("front", "back"):
        arm, fl = missing_arm(imgs[("body", v)])
        if arm is None:
            continue
        ys, xs = np.where(arm)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        entry = {"item": "prosthesis", "anchor": "arm_stump", "view": v, "pos": [int(x0), int(y0)],
                 "size": [int(x1 - x0), int(y1 - y0)], "shows": {}}
        fm = fl[:, :, 3] > 0
        box = np.zeros_like(arm)
        box[max(0, y0 - 60):y1, x0:x1] = True
        for o in ("body", "street", "gown"):
            out = imgs[(o, v)]
            fig = out[:, :, 3] > 0
            # 그 옷 그림에서 비어 있는 곳까지 채움 (옷마다 남은 팔·소매 길이가 달라 틈이 생기지 않게)
            cand = fm & ~fig & box
            cand = ndimage.binary_opening(cand, iterations=2)
            lab, k = ndimage.label(cand)
            keep = np.zeros_like(cand)
            for i in range(1, k + 1):
                comp = lab == i
                if (comp & arm).sum() > 0.3 * comp.sum():
                    keep |= comp
            if o != "body":
                # 반대쪽 멀쩡한 팔처럼 옷(치마·몸판) '앞'에 오게: 팔 모양 전체를 덮어 그림 (2026-12-10 사용자: 옷 뒤로 숨어 어색).
                # 다만 그 쪽 소매와 남은 팔(이음새 위쪽)은 옷 그림 그대로 둠.
                m = imgs[("body", v)][:, :, 3] > 0
                near = ndimage.binary_dilation(arm, iterations=60)
                stump = m & fig & _close(out, imgs[("body", v)]) & box & near
                cut = fig & near
                if stump.any():
                    cut[np.where(stump)[0].max() + 1:] = False
                else:
                    cut[y0:] = False
                keep |= ndimage.binary_dilation(arm, iterations=2) & fm & ~cut
            vis = keep
            arr = np.zeros((y1 - y0, x1 - x0, 4), np.uint8)
            sub = vis[y0:y1, x0:x1]
            arr[sub] = fl[y0:y1, x0:x1][sub]
            _seam(arr, sub)
            fn = "prosthesis_arm_stump_%s%s.png" % (v, "" if o == "body" else "_" + o)
            Image.fromarray(arr).save(os.path.join(acc_dir, fn), optimize=True)
            if o == "body":
                entry["file"] = "acc/" + fn
            else:
                share = float(sub.sum()) / max(1.0, float(arm.sum()))
                entry["shows"][o] = "part" if share > 0.15 else "none"
                entry["file_" + o] = "acc/" + fn
        entries.append(entry)
    return entries
