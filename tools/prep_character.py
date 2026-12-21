#!/usr/bin/env python3
"""캐릭터 그림 세트 준비 도구.

사용자가 주는 캐릭터 그림 6장(신체·검사복·일상복 × 정면·후면)을 게임이 바로 쓰는 형태로 정리합니다.
여러 명을 한꺼번에 넣을 때는 이 도구를 직접 부르지 말고 tools/add_characters.py <폴더> 를 쓰세요
(파일 이름으로 캐릭터를 묶고, 이름을 붙이고, 점검표와 보고서까지 만듭니다).

  python3 tools/prep_character.py <그림 폴더> --id 01 --name 서하윤 --sex F --age 22

하는 일
- 반투명 잡티를 지우고 여섯 장을 같은 틀로 자릅니다.
- "<번호>_<이름>_<나이>_<신체|검사복|일상복>_<정면|후면>.png" 로 저장합니다 (원본도 같은 이름으로 art_source 에 보관).
- 신체 그림에서 얼굴·귀·목·손목·손·발목 같은 기준점을 찾아 character.json 에 씁니다.
  액세서리는 이 기준점에 맞춰 크기와 자리를 정하므로 그림마다 자연스러운 곳에 붙습니다.
- 자동으로 찾은 점이 어긋나면 같은 폴더의 landmarks_override.json 에 그 점만 적으면 덮어씁니다.
  {"front": {"lip": [x, y]}, "back": {...}}  (좌표는 잘라 낸 그림의 픽셀)
- 옷이 몸을 가린 곳(cover)을 계산해 액세서리가 옷 밖으로 보이는지 판단할 수 있게 합니다.
- 액세서리 도트 그림을 그림 크기에 맞춰 구워 acc/ 에 넣습니다 (tools/accessories.py).
- --debug <png> : 기준점과 액세서리를 얹은 확인용 그림.
- --review <png> : 액세서리 하나하나를 그림 위에 올린 확대 점검표 (tools/fit_review.py).

자동 맞춤 (그림이 바뀌어도 손대지 않고 맞게 붙도록)
1. 부위 찾기: 눈(흰자), 눈썹, 코, 입, 귀, 목, 어깨, 팔, 손목(가장 가는 줄), 손가락, 손끝, 배꼽, 골반(팔을 뺀 몸통), 발목(가장 가는 줄).
2. 크기 맞추기: 안경은 눈 크기·눈 사이, 시계·팔찌는 손목 폭, 반지는 손가락 폭, 발찌는 발목 폭, 패치는 팔 폭에 맞춰 그립니다.
3. 자리 다듬기 (tools/accessories.py 의 FIT): 패치·패드·센서는 맨살 위로, 핀·집게는 머리카락 위로 가까운 자리에 밀어 맞추고,
   문신은 살 위에만 그려집니다. 옷에 대부분 가린 물건은 옷 속에 있는 것으로 칩니다.
4. 점검: fit_report.json 에 얼마나 밀었는지·몸 밖으로 나갔는지 기록하고, 어긋난 것은 "! 확인 필요" 로 알려 줍니다.
   그래도 어긋나면 landmarks_override.json 의 "accessories": {"glasses@face@front": [dx, dy]} 로 그 물건만 밉니다.

입력 파일 이름에 "신체/검사복/일상복", "정면/후면" 이 들어 있어야 합니다.
"""
import argparse
import json
import os
import shutil
import sys
import unicodedata

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import accessories as ACC  # noqa: E402

OUTFITS = {"신체": "body", "검사복": "gown", "일상복": "street"}
VIEWS = {"정면": "front", "후면": "back"}
MARGIN = 28


def _copy(src, dst):
    """원본 보관용 복사. 보관 폴더(art_source/characters)의 그림으로 다시 구울 때는 제자리라 건너뜀."""
    if os.path.exists(dst) and os.path.samefile(src, dst):
        return
    shutil.copyfile(src, dst)


def classify(path):
    base = unicodedata.normalize("NFC", os.path.basename(path))
    o = next((v for k, v in OUTFITS.items() if k in base), None)
    v = next((vv for k, vv in VIEWS.items() if k in base), None)
    return o, v


def tidy_mask(m, passes=3):
    """누끼 테두리 다듬기: 한 픽셀짜리 돌기(가시)와 한 픽셀짜리 패임을 없앱니다. 도트의 모서리(직각)는 그대로 둡니다."""
    m = m.copy()
    for _ in range(passes):
        up, dn = np.roll(m, 1, 0), np.roll(m, -1, 0)
        lf, rt = np.roll(m, 1, 1), np.roll(m, -1, 1)
        spur = m & ((~up & ~dn) | (~lf & ~rt))
        m2 = m & ~spur
        up, dn = np.roll(m2, 1, 0), np.roll(m2, -1, 0)
        lf, rt = np.roll(m2, 1, 1), np.roll(m2, -1, 1)
        notch = ~m2 & ((up & dn) | (lf & rt))
        m2 = m2 | notch
        if (m2 == m).all():
            break
        m = m2
    return m


def load_layer(path):
    """겹쳐 그리는 조각(날개 등): 알파만 0/255 로 정리. 여러 덩어리여도 그대로 둠."""
    a = np.array(Image.open(path).convert("RGBA"))
    m = a[:, :, 3] >= 128
    a[~m] = 0
    a[:, :, 3] = np.where(m, 255, 0)
    return a


def load_parts(path):
    """여러 덩어리로 된 그림(111번 투명인간: 옷·신발·속옷이 따로 떠 있음): 덩어리를 다 살리고 작은 잡티만 지움."""
    a = np.array(Image.open(path).convert("RGBA"))
    m = a[:, :, 3] >= 128
    lab, k = ndimage.label(m)
    if k > 1:
        sizes = ndimage.sum(m, lab, range(1, k + 1))
        m = np.isin(lab, [i + 1 for i in range(k) if sizes[i] >= 60])
    m = tidy_mask(m)
    a[:, :, 3] = np.where(m, 255, 0)
    a[~m, :3] = 0
    return a


def load_clean(path):
    """알파를 0/255 로 정리하고 가장 큰 덩어리만 남긴 뒤 테두리를 다듬습니다 (가장자리 잡티·가시 제거)."""
    a = np.array(Image.open(path).convert("RGBA"))
    m = a[:, :, 3] >= 128
    lab, k = ndimage.label(m)
    if k > 1:
        sizes = ndimage.sum(m, lab, range(1, k + 1))
        m = lab == (int(np.argmax(sizes)) + 1)
    m = ndimage.binary_fill_holes(m) & (a[:, :, 3] >= 128) | m
    m2 = tidy_mask(m)
    lab, k = ndimage.label(m2)
    if k > 1:
        sizes = ndimage.sum(m2, lab, range(1, k + 1))
        m2 = lab == (int(np.argmax(sizes)) + 1)
    # 새로 메운 픽셀과, 원래 반투명이던 가장자리 픽셀은 가장 가까운 불투명 픽셀 색으로 (배경색이 섞인 테두리 방지)
    solid = m2 & m & (a[:, :, 3] >= 235)
    if solid.any():
        idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
        fix = m2 & ~solid
        a[fix, :3] = a[idx[0][fix], idx[1][fix], :3]
    a[:, :, 3] = np.where(m2, 255, 0)
    a[~m2, :3] = 0
    return a


# ---------------------------------------------------------------- 색 판별

# 캐릭터마다 피부색이 다르므로 신체 그림에서 살색을 배워서 씁니다 (set_tone).
TONE = {"h": 20.0, "s": 0.38, "v": 1.0, "dark": 95.0}
ART_PX = 5.5          # 그림 도트 한 칸의 크기(px). 받는 그림이 모두 같은 틀(941x1672)이라 고정.
CM_PER_PX = 0.107     # 그 틀에서 1px 이 몇 cm 인지 (성인 여성 1525px = 약 163cm)


def _hsv(a):
    rgb = a[:, :, :3].astype(float) / 255.0
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    d = mx - mn
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    h = np.zeros(mx.shape)
    nz = d > 1e-6
    rm = nz & (mx == r)
    gm = nz & (mx == g) & ~rm
    bm = nz & ~rm & ~gm
    h[rm] = ((g - b)[rm] / d[rm]) % 6.0
    h[gm] = (b - r)[gm] / d[gm] + 2.0
    h[bm] = (r - g)[bm] / d[bm] + 4.0
    h *= 60.0
    sat = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0.0)
    return h, sat, mx


def set_tone(body):
    """신체 그림(정면)의 팔다리·몸통에서 가장 흔한 따뜻한 색 = 기본 살색. 그늘·하이라이트 범위도 여기서 정합니다."""
    al = body[:, :, 3] > 0
    ys = np.where(al.any(axis=1))[0]
    top, bot = int(ys.min()), int(ys.max())
    y0 = top + int((bot - top) * 0.22)
    h, sat, v = _hsv(body)
    warm = al & ((h < 40) | (h > 350)) & (sat > 0.2) & (sat < 0.8) & (v > 0.5)
    warm[:y0] = False
    if warm.sum() < 500:
        return
    reg = body[warm][:, :3].astype(int) // 8
    key = reg[:, 0] * 4096 + reg[:, 1] * 64 + reg[:, 2]
    u, c = np.unique(key, return_counts=True)
    k = int(u[np.argmax(c)])
    base = np.array([[[(k // 4096) * 8 + 4, ((k // 64) % 64) * 8 + 4, (k % 64) * 8 + 4, 255]]], dtype=np.uint8)
    bh, bs, bv = _hsv(base)
    TONE["h"], TONE["s"], TONE["v"] = float(bh[0, 0]), float(bs[0, 0]), float(bv[0, 0])
    base_lum = float(base[0, 0, :3].astype(int).sum()) / 3.0
    TONE["dark"] = float(min(95.0, max(60.0, base_lum * 0.42)))


def lum(a):
    return a[:, :, :3].astype(int).sum(axis=2) / 3.0


# 온몸이 털로 덮인 캐릭터(109번, landmarks_override.json 의 "fur": true): 털도 몸 표면으로 침.
# 털 색은 머리카락과 같아서 턱 아래(top)부터만 털로 봄.
FUR = {"on": False, "h": 0.0, "top": 0}


def fur_mask(a):
    """털로 덮인 몸 (109번). 털 색(짙은 무늬·테두리 포함)이고 턱 아래인 곳."""
    if not FUR["on"]:
        return np.zeros(a.shape[:2], dtype=bool)
    h, sat, v = _hsv(a)
    dh = np.abs(((h - FUR["h"] + 180.0) % 360.0) - 180.0)
    fm = (dh < 11.0) & (sat > 0.5) & (v > 0.2) & (a[:, :, 3] > 0)
    fm[:int(FUR["top"])] = False
    return ndimage.binary_closing(fm, iterations=2) & (a[:, :, 3] > 0)


def skin_mask(a):
    """그 캐릭터의 살색: 기본색 + 그늘 + 하이라이트. 머리카락·속옷·외곽선·입술은 빠집니다."""
    h, sat, v = _hsv(a)
    dh = np.abs(((h - TONE["h"] + 180.0) % 360.0) - 180.0)
    sk = (dh < 13.0) & (sat > TONE["s"] - 0.17) & (sat < TONE["s"] + 0.19) & (v > TONE["v"] * 0.66) & (v > 0.4)
    sk = sk & (a[:, :, 3] > 0) & (lum(a) > TONE["dark"])
    if FUR["on"]:
        sk = sk | fur_mask(a)
    return sk


def bare_skin(a):
    """털을 뺀 맨살만 (털 캐릭터의 패치 자국용)."""
    on = FUR["on"]
    FUR["on"] = False
    try:
        return skin_mask(a)
    finally:
        FUR["on"] = on


def dark_mask(a):
    return (lum(a) < TONE["dark"]) & (a[:, :, 3] > 0)


def spans(row):
    xs = np.where(row)[0]
    if len(xs) == 0:
        return []
    cut = np.where(np.diff(xs) > 1)[0]
    starts = np.concatenate(([xs[0]], xs[cut + 1]))
    ends = np.concatenate((xs[cut], [xs[-1]]))
    return list(zip(starts.tolist(), ends.tolist()))


# ---------------------------------------------------------------- 기준점 찾기

def _central_span(mask_row, cx, half):
    """가운데(cx) 근처에서 가장 긴 연속 구간."""
    x0, x1 = max(0, int(cx - half)), int(cx + half)
    sp = spans(mask_row[x0:x1])
    if not sp:
        return None
    s = max(sp, key=lambda t: t[1] - t[0])
    return (s[0] + x0, s[1] + x0)


def _face_component(sk, cx, top, h):
    """얼굴 살색 덩어리: 머리 쪽에 있고 가로 중심에 걸친 가장 큰 살색 덩어리 (몸통과는 턱선으로 떨어져 있음)."""
    lab, k = ndimage.label(sk)
    if k == 0:
        return None
    cands = []
    objs = ndimage.find_objects(lab)
    for i, sl in enumerate(objs, start=1):
        if sl is None:
            continue
        y0, y1, x0, x1 = sl[0].start, sl[0].stop, sl[1].start, sl[1].stop
        if y1 > top + h * 0.42 or not (x0 < cx < x1):
            continue
        area = int((lab[sl] == i).sum())
        if area < (h * 0.03) ** 2:
            continue
        cands.append((y0, area, i))
    if not cands:
        return None
    # 가장 위쪽 덩어리들 가운데 가장 큰 것 (목·가슴 살 덩어리가 더 커도 얼굴을 고름)
    t0 = min(c[0] for c in cands)
    best = max((c for c in cands if c[0] <= t0 + h * 0.05), key=lambda c: c[1])
    return lab == best[2]


def _span_at(mask_row, cx, tol=3):
    """cx 를 지나는 연속 구간 (없으면 None)."""
    for s0, s1 in spans(mask_row):
        if s0 - tol <= cx <= s1 + tol:
            return (s0, s1)
    return None


def detect(a, view, ref=None, hint=None):
    """신체 그림 한 장에서 기준점을 찾습니다. 좌우는 화면 기준(sl/sr)으로 찾은 뒤 캐릭터 기준(l/r)으로 바꿉니다.
    hint {"chin_y": y}: 얼굴 살색이 머리카락·목과 붙어 자동으로 턱을 못 찾는 캐릭터용 (landmarks_override.json 의 "hint")."""
    hint = hint or {}
    beard_chin = None       # 짙은 턱수염이면 수염 아래 끝 (진짜 턱)
    beard_lip = None
    H, W = a.shape[:2]
    m = a[:, :, 3] > 0
    sk = skin_mask(a)
    dk = dark_mask(a)
    ys, xs = np.where(m)
    top, bot = int(ys.min()), int(ys.max())
    h = bot - top
    L = {}

    def edge(y):
        r = np.where(m[int(y)])[0]
        return (int(r.min()), int(r.max())) if len(r) else (W // 2, W // 2)

    def sil_w(y):
        e = edge(y)
        return e[1] - e[0]

    # 가로 중심: 다리 사이와 몸통 줄들의 중앙값
    mids = [sum(edge(y)) / 2 for y in range(top + int(h * 0.3), top + int(h * 0.5))]
    cx = float(np.median(mids))

    # ---- 머리·목
    face = _face_component(sk, cx, top, h) if view == "front" else None
    if view == "front" and hint.get("chin_y"):
        # 턱 높이를 알려 준 경우: 턱 바로 위 가운데 살색이 속한 덩어리를 얼굴로, 턱 아래는 잘라 냄
        cy_ = int(hint["chin_y"])
        lab_, _k = ndimage.label(sk)
        pick = 0
        for dy in range(4, 60, 2):
            for dx in (0, -6, 6, -12, 12):
                v_ = lab_[cy_ - dy, int(cx) + dx]
                if v_:
                    pick = v_
                    break
            if pick:
                break
        if pick:
            face = lab_ == pick
            face[cy_:, :] = False
            face[:top, :] = False
    face_span = None
    if face is not None:
        # 정면: 얼굴 살색 덩어리(턱선·머리카락으로 둘러싸인 곳)를 기준으로 턱과 목을 찾음 → 키·체형·머리 크기와 무관
        fy, fx = np.where(face)
        f_top, f_bot = int(fy.min()), int(fy.max())
        rows_w = {}
        for y in range(int(f_top + (f_bot - f_top) * 0.45), int(f_top + (f_bot - f_top) * 0.82) + 1):
            xs_ = np.where(face[y])[0]
            if len(xs_):
                rows_w[y] = (int(xs_.max() - xs_.min()), (int(xs_.min()), int(xs_.max())))
        y_cheek = max(rows_w, key=lambda y: rows_w[y][0])
        w_cheek, face_span = rows_w[y_cheek]
        chin_line = f_bot + 1
        chin_y = chin_line
        # 짙은 턱수염 (2026-12-12): 얼굴 살색 덩어리가 수염 위에서 끝나 목걸이가 수염 위에 걸리던 문제.
        # 가운데 세로줄을 따라 내려가며 살색이 길게 이어지는 첫 구간(목·가슴)을 찾고, 그 위가 두껍게 어두우면 수염으로 봄.
        # 눈·입 같은 얼굴 특징은 지금처럼 수염 위 기준(chin_y)으로 찾고, 턱·목 기준점만 수염 아래로 내림.
        bw_ = max(2, int(w_cheek * 0.05))
        runs_ = []
        y = chin_line
        lim_b = min(H - 2, chin_line + int(w_cheek * 1.0))
        while y < lim_b:
            if sk[y, int(cx) - bw_:int(cx) + bw_ + 1].mean() > 0.5:
                y0_ = y
                while y < H - 2 and y - y0_ < w_cheek and sk[y, int(cx) - bw_:int(cx) + bw_ + 1].mean() > 0.5:
                    y += 1
                runs_.append((y0_, y))
            else:
                y += 1
        long_ = [r for r in runs_ if r[1] - r[0] >= w_cheek * 0.22]
        if long_ and long_[0][0] - chin_line >= w_cheek * 0.12:
            beard_chin = long_[0][0] - 1
            short_ = [r for r in runs_ if r[1] <= long_[0][0] and r[1] - r[0] >= 2]
            if short_:
                beard_lip = short_[0][0] + w_cheek * 0.02     # 수염 속에 드러난 아랫입술 살
            chin_line = long_[0][0]
        # 목: 턱선 바로 아래 살색 줄들
        cand = []
        y = chin_line
        lim = min(H - 1, chin_line + int(w_cheek * 0.9))
        while y < lim:
            sp = _span_at(sk[y], cx)
            if sp and sp[1] - sp[0] > w_cheek * 0.2:
                cand.append((sp[1] - sp[0], y, sp))
            elif cand:
                break
            y += 1
        n0 = max(3, int(w_cheek * 0.06))
        if cand:
            w0 = float(np.median([c[0] for c in cand[:n0]]))
            if w0 > w_cheek * 1.5:
                # 목이 드러나지 않는 체형(턱 밑이 바로 가슴): 턱 바로 아래를 목으로
                neck_rows = [(w_cheek * 0.85, c[1], (cx - w_cheek * 0.425, cx + w_cheek * 0.425)) for c in cand[:n0 * 2]]
            else:
                neck_rows = []
                for c in cand:
                    if not (w0 * 0.5 < c[0] < w0 * 1.45) or len(neck_rows) > w_cheek * 0.55:
                        break
                    neck_rows.append(c)
        else:
            neck_rows = [(w_cheek * 0.6, chin_line + 2 + i, (cx - w_cheek * 0.3, cx + w_cheek * 0.3)) for i in range(n0)]
        if not neck_rows:
            neck_rows = cand[:n0]
        if beard_chin is not None:
            # 수염이 목을 덮은 얼굴: 수염 바로 아래 몇 줄만 목으로 (어깨까지 내려가지 않게)
            neck_rows = neck_rows[:max(n0, int(w_cheek * 0.18))]
            if neck_rows[len(neck_rows) // 2][0] > w_cheek * 0.75:
                # 수염 밑이 바로 가슴(목이 수염 뒤에 다 숨음): 목걸이 줄이 가슴 한가운데서 끊겨 보이지 않게 수염 끝에 바짝 붙임
                neck_rows = neck_rows[:max(4, int(w_cheek * 0.08))]
        neck_w = float(np.median([r[0] for r in neck_rows]))
        mid_row = neck_rows[len(neck_rows) // 2]
        neck_y = int(mid_row[1])
        neck_base = int(max(r[1] for r in neck_rows))
        ns = mid_row[2]
        if beard_chin is not None and ns[1] - ns[0] > w_cheek * 0.75:
            # 수염 밑은 살이 어깨까지 한 줄로 이어져 보임 → 목 폭은 얼굴 폭에 맞춰 줄임
            ns = (cx - w_cheek * 0.375, cx + w_cheek * 0.375)
        neck_w = ns[1] - ns[0]
        neck_x = (ns[0] + ns[1]) / 2.0
        head_h = chin_y - top
    elif view == "back" and ref is not None:
        # 후면: 정면과 같은 틀이므로 턱·목 높이는 정면에서 가져옴 (뒷머리에 가려 안 보여도 됨)
        chin_y = int(ref.get("face_chin", ref["chin"])[1])
        if "face_chin" in ref:
            beard_chin = int(ref["chin"][1])
        neck_y = int(ref["neck_mid"][1])
        neck_base = int(ref["neck"][1])
        rw = float(ref["neck_w"][0])
        ns = _central_span(sk[neck_y], cx, h * 0.14)
        # 끈·척추 그림자에 살색이 갈리면 어깨 쪽 긴 줄이 잡힘 → 가운데에서 벗어난 줄은 버리고 정면 목 폭을 씀
        if not ns or not (rw * 0.5 < ns[1] - ns[0] < rw * 1.7) or abs((ns[0] + ns[1]) / 2.0 - cx) > rw * 0.3:
            ns = (cx - rw / 2.0, cx + rw / 2.0)
        neck_w = ns[1] - ns[0]
        neck_x = (ns[0] + ns[1]) / 2.0
        head_h = chin_y - top
        y_cheek = int(ref["face_l"][1])
    else:
        # ---- 목: 머리(가장 넓은 줄) 아래에서 가장 좁아지는 구간
        if view == "front":
            prof = {}
            for y in range(top, top + int(h * 0.36)):
                s = _central_span(sk[y], cx, h * 0.12)
                prof[y] = (s[1] - s[0], s) if s else (0, None)
            y_cheek = max(range(top, top + int(h * 0.24)), key=lambda y: prof[y][0])
            w_cheek = prof[y_cheek][0]
        else:
            prof = {y: (sil_w(y), edge(y)) for y in range(top, top + int(h * 0.36))}
            y_cheek = max(range(top, top + int(h * 0.2)), key=lambda y: prof[y][0])
            w_cheek = prof[y_cheek][0]
        rows = []
        for y in range(y_cheek, top + int(h * 0.36)):
            w = prof[y][0]
            if w > w_cheek * 1.25 and rows:
                break
            rows.append((w, y))
        # 턱선: 볼 아래에서 처음으로 가운데를 가로지르는 어두운 외곽선 (정면)
        chin_line = None
        if view == "front":
            for w, y in rows:
                if y > y_cheek + w_cheek * 0.2 and dk[y, int(cx - h * 0.006):int(cx + h * 0.006)].mean() > 0.6:
                    chin_line = y
                elif chin_line is not None:
                    break
        if chin_line is not None:
            below = [r for r in rows if r[1] > chin_line + h * 0.003]
            w0 = float(np.median([r[0] for r in below[:max(3, int(h * 0.012))]])) if below else 0
            neck_rows = []
            for r in below:
                if not (w0 * 0.5 < r[0] < w0 * 1.45):
                    break
                neck_rows.append(r)
        else:
            pos = [r for r in rows if r[0] > w_cheek * 0.2]
            wmin = min(r[0] for r in pos)
            neck_rows = [r for r in pos if r[0] <= wmin * 1.2]
        if not neck_rows:
            neck_rows = rows[-3:]
        neck_w = float(np.median([r[0] for r in neck_rows]))
        neck_rows = [r for r in neck_rows if r[0] <= neck_w * 1.35]
        neck_y = int(np.median([r[1] for r in neck_rows]))
        neck_base = int(max(r[1] for r in neck_rows))
        if view == "front":
            ns = prof[neck_y][1] or (int(cx - neck_w / 2), int(cx + neck_w / 2))
        else:
            ns = _central_span(sk[neck_y], cx, h * 0.1) or prof[neck_y][1]
        neck_w = ns[1] - ns[0]
        neck_x = (ns[0] + ns[1]) / 2

        # ---- 턱
        chin_y = int(min(r[1] for r in neck_rows)) - int(h * 0.004)
        if chin_line is not None:
            chin_y = chin_line
        head_h = chin_y - top

    # ---- 얼굴 (정면): 살색이 아닌 덩어리 가운데 머리카락과 떨어진 것 = 눈, 눈썹, 입
    if face_span is not None:
        face_l, face_r = face_span
    elif view == "front":
        face_l, face_r = prof[y_cheek][1]
    elif ref is not None:
        hw = float(ref["face_w"][0]) / 2.0
        face_l, face_r = int(cx - hw), int(cx + hw)
    else:
        face_l, face_r = int(cx - h * 0.05), int(cx + h * 0.05)
    face_w = face_r - face_l
    face_cx = (face_l + face_r) / 2
    eye_y = int(chin_y - face_w * 0.62)
    if view == "back" and ref is not None:
        eye_y = int(ref["eyes"][1])
    eye_xl, eye_xr = face_cx - face_w * 0.24, face_cx + face_w * 0.24
    mouth = [face_cx, chin_y - face_w * 0.16, face_w * 0.09]
    eye_w = face_w * 0.2
    eye_h = face_w * 0.14
    brow_feat = None
    if view == "front":
        y0, y1 = max(top, int(chin_y - face_w * 1.25)), chin_y
        x0, x1 = int(face_l - face_w * 0.1), int(face_r + face_w * 0.1)
        box = (~sk[y0:y1, x0:x1]) & m[y0:y1, x0:x1]
        lab, k = ndimage.label(box)
        feats = []
        for i in range(1, k + 1):
            yy, xx = np.where(lab == i)
            area = len(yy)
            if area < (h * 0.004) ** 2:
                continue
            touches = yy.min() == 0 or xx.min() == 0 or xx.max() == box.shape[1] - 1 or yy.max() == box.shape[0] - 1
            if touches or area > (face_w * 0.5) ** 2:
                continue            # 머리카락, 목선
            feats.append({"x": x0 + xx.mean(), "y": y0 + yy.mean(), "area": area,
                          "x0": x0 + xx.min(), "x1": x0 + xx.max(), "y0": y0 + yy.min(), "y1": y0 + yy.max()})
        def side_eye(sign):
            c = [f for f in feats if sign * (f["x"] - face_cx) > face_w * 0.08 and f["y"] < chin_y - face_w * 0.3]
            return max(c, key=lambda f: f["area"]) if c else None
        e_l, e_r = side_eye(-1), side_eye(1)
        if e_l and e_r and abs(e_l["y"] - e_r["y"]) < face_w * 0.15:
            eye_y = int((e_l["y"] + e_r["y"]) / 2)
            eye_xl, eye_xr = e_l["x"], e_r["x"]
            eye_w = ((e_l["x1"] - e_l["x0"]) + (e_r["x1"] - e_r["x0"])) / 2
            eye_h = ((e_l["y1"] - e_l["y0"]) + (e_r["y1"] - e_r["y0"])) / 2
        # 흰자(밝은 무채색)가 보이면 그쪽이 더 정확함: 속눈썹이 머리카락과 붙어 있어도 눈 한가운데를 잡음
        rgb = a[:, :, :3].astype(int)
        white = (rgb.min(axis=2) > 200) & (rgb.max(axis=2) - rgb.min(axis=2) < 36) & m
        wy0, wy1 = int(chin_y - face_w * 0.95), int(chin_y - face_w * 0.42)
        white[:wy0] = False
        white[wy1:] = False
        white[:, :int(face_l)] = False
        white[:, int(face_r):] = False
        wlab, wk = ndimage.label(white)
        def white_eye(sign):
            # 흰자는 눈동자 때문에 둘로 갈라져 있음 → 가장 큰 조각을 기준으로 같은 눈의 조각을 모두 합침
            parts = []
            for i in range(1, wk + 1):
                yy, xx = np.where(wlab == i)
                if len(yy) < 3 or sign * (xx.mean() - face_cx) < face_w * 0.06:
                    continue
                parts.append((len(yy), xx.min(), xx.max() + 1, yy.min(), yy.max() + 1, xx.mean(), yy.mean()))
            if not parts:
                return None
            big = max(parts)
            if big[0] < max(6, (face_w * 0.03) ** 2):
                return None
            same = [q for q in parts if abs(q[6] - big[6]) < face_w * 0.11 and abs(q[5] - big[5]) < face_w * 0.3]
            return (sum(q[0] for q in same), min(q[1] for q in same), max(q[2] for q in same),
                    min(q[3] for q in same), max(q[4] for q in same))
        w_l, w_r = white_eye(-1), white_eye(1)
        if w_l and w_r and abs((w_l[3] + w_l[4]) - (w_r[3] + w_r[4])) / 2 < face_w * 0.12:
            eye_xl, eye_xr = (w_l[1] + w_l[2]) / 2.0, (w_r[1] + w_r[2]) / 2.0
            eye_y = (w_l[3] + w_l[4] + w_r[3] + w_r[4]) / 4.0
            eye_w = ((w_l[2] - w_l[1]) + (w_r[2] - w_r[1])) / 2.0
            eye_h = ((w_l[4] - w_l[3]) + (w_r[4] - w_r[3])) / 2.0
        # 입: 눈 아래로 눈 사이 거리의 0.45~1.3배 내려온 곳, 가운데에 있는 가로로 긴 덩어리
        ed = max(eye_xr - eye_xl, face_w * 0.3)
        c = [f for f in feats if abs(f["x"] - face_cx) < face_w * 0.16
             and eye_y + ed * 0.45 < f["y"] < min(chin_y, eye_y + ed * 1.3)
             and (f["x1"] - f["x0"]) >= (f["y1"] - f["y0"])]
        if not c:
            c = [f for f in feats if abs(f["x"] - face_cx) < face_w * 0.14 and f["y"] > eye_y + (chin_y - eye_y) * 0.45]
        if c:
            f = max(c, key=lambda f: f["area"])
            mouth = [f["x"], f["y"], (f["x1"] - f["x0"]) / 2.0 + 1]
            # 입 덩어리에 팔자 주름·입꼬리 그림자가 한쪽만 붙으면 가운데가 옆으로 밀림 (08·42번: 입술 피어싱이 볼에 찍힘).
            # 입은 두 눈 한가운데 아래에 있으므로 많이 벗어나면 눈 가운데로 되돌림
            eyes_mid = (eye_xl + eye_xr) / 2.0
            if abs(mouth[0] - eyes_mid) > face_w * 0.03:
                mouth[0] = eyes_mid
        # 눈썹: 화면 오른쪽 눈 바로 위의 가로로 긴 덩어리
        c = [f for f in feats if abs(f["x"] - eye_xr) < eye_w * 0.8 and f["y1"] < eye_y - eye_h * 0.3
             and f["y"] > eye_y - eye_h * 2.2 and (f["x1"] - f["x0"]) > (f["y1"] - f["y0"]) * 1.5]
        if c:
            brow_feat = max(c, key=lambda f: f["area"])
    mouth_x, mouth_y, mouth_w = mouth
    if beard_lip is not None:
        mouth_x, mouth_y = cx, beard_lip
    eye_cx = (eye_xl + eye_xr) / 2
    nose_y = eye_y + (mouth_y - eye_y) * 0.66
    brow_x, brow_y = eye_xr + eye_w * 0.2, eye_y - max(eye_h * 1.05, face_w * 0.26)
    if brow_feat:
        brow_x = brow_feat["x0"] + (brow_feat["x1"] - brow_feat["x0"]) * 0.72
        brow_y = (brow_feat["y0"] + brow_feat["y1"]) / 2.0
    elif view == "front":
        # 눈에서 위로 올라가며: 속눈썹(어두움) → 눈두덩(살) → 눈썹(어두운 얇은 띠)
        found = []
        for bx in range(int(eye_xr - eye_w * 0.2), int(eye_xr + eye_w * 0.45), 2):
            y = int(eye_y - eye_h * 0.5)
            lim = int(eye_y - face_w * 0.6)
            while y > lim and not sk[y, bx]:
                y -= 1
            while y > lim and sk[y, bx]:
                y -= 1
            y_b1 = y
            while y > lim and not sk[y, bx] and m[y, bx]:
                y -= 1
            thick = y_b1 - y
            if 0 < thick < face_w * 0.09 and y > lim:
                found.append((bx, (y_b1 + y + 1) / 2.0))
        if len(found) >= 2:
            brow_y = float(np.median([f[1] for f in found]))
            brow_x = float(found[int(len(found) * 0.7)][0])

    # ---- 귀: 눈~입 높이에서 가장 바깥쪽 살색 덩어리
    def ear(side):
        ya, yb = int(eye_y - (mouth_y - eye_y) * 0.35), int(mouth_y + (chin_y - mouth_y) * 0.3)
        if view == "back" and ref is None:
            ya, yb = int(top + head_h * 0.5), int(chin_y)

        def region(cut_neck):
            reg = sk[ya:yb].copy()
            if view == "back" and cut_neck:
                # 뒷목이 승모근까지 넓게 잡힌 체형은 귀까지 지워져서, 정면 목 폭보다 많이 넓게는 안 지움
                nw = min(neck_w, float(ref["neck_w"][0]) * 1.1) if ref is not None else neck_w
                xa, xb = int(neck_x - nw * 0.6), int(neck_x + nw * 0.6)
                if ref is not None:
                    # 목이 얼굴만큼 굵어도 얼굴 폭 바깥(귀 자리)까지는 안 지움
                    xa, xb = max(xa, int(ref["face_l"][0]) + 2), min(xb, int(ref["face_r"][0]) - 2)
                reg[:, xa:max(xa, xb)] = False
            reach = max(face_w * 0.95, h * 0.07)
            reg[:, :max(0, int(cx - reach))] = False
            reg[:, int(cx + reach):] = False
            if side == "l":
                reg[:, int(cx):] = False
            else:
                reg[:, :int(cx)] = False
            if view == "back" and ref is not None:
                # 어깨·승모근이 귀 높이까지 올라온 뒷모습(목이 짧거나 어깨가 솟은 체형)에서는 가장 바깥쪽 살색이 귀가 아니라 어깨였음
                # (83번: 귀걸이가 어깨 위 허공에 뜸, 2026-12-13 점검). 귀는 귓불에서 끝나지만 목·어깨 살은 아래로 계속 이어지므로,
                # 세로줄마다 이 구간 아래까지 이어지는 살색 줄은 몸으로 보고 뺌
                deeper = max(2, int(h * 0.01))
                for x_ in (np.where(reg[-1])[0] if reg.shape[0] else []):      # 얼굴이 없는 그림(120번 괴물)은 구간이 비어 있음
                    if yb >= H or not sk[yb:min(H, yb + deeper), x_].any():
                        continue
                    y_ = reg.shape[0] - 1
                    while y_ >= 0 and reg[y_, x_]:
                        y_ -= 1
                    reg[y_ + 1:, x_] = False
            return reg
        reg = region(True)
        if view == "back" and ref is not None and not reg.any():
            # 목이 굵어 귀가 '목 자리'로 지워진 체형(61번): 목 기둥을 지우지 않고, 아래로 이어지는 살색만 빼고 다시 찾음
            reg = region(False)
        yy, xx = np.where(reg)
        if not len(yy):
            return None
        ext = xx.min() if side == "l" else xx.max()
        sel = np.abs(xx - ext) < h * 0.012
        return [float(ext), ya + float(yy[sel].min()), ya + float(yy[sel].max())]
    el, er = ear("l"), ear("r")
    if el is None:
        el = [face_l, eye_y, mouth_y]
    if er is None:
        er = [face_r, eye_y, mouth_y]
    inset = h * 0.005

    L["top"] = [cx, top]
    L["foot_bottom"] = [cx, bot]
    L["head"] = [cx, top + head_h * 0.5]
    # 머리띠: 눈 위로 얼굴 폭만큼 올라간 줄 (올림머리가 있어도 두상 위쪽에 오게)
    hb_y = int(max(top + head_h * 0.08, eye_y - face_w * 0.52)) if view == "front" else int(top + head_h * 0.42)
    hbl, hbr = edge(hb_y)
    L["head_top"] = [(hbl + hbr) / 2, hb_y]
    L["headband_w"] = [hbr - hbl, 0]
    hm_y = int(top + head_h * 0.62)
    head_l, head_r = edge(hm_y)
    L["head_w"] = [head_r - head_l, 0]
    L["hair_back"] = [cx, top + head_h * (0.52 if view == "back" else 0.2)]
    sy = int(eye_y - face_w * 0.34) if view == "front" else int(top + head_h * 0.55)
    sl, sr = edge(sy)
    if view == "front":
        # 실핀·똑딱핀: 관자놀이 옆 머리카락 위 (머리 가장자리 말고 얼굴 쪽으로)
        L["hair_side_sl"] = [sl + (face_l - sl) * 0.72, sy]
        L["hair_side_sr"] = [sr - (sr - face_r) * 0.72, sy]
    else:
        L["hair_side_sl"] = [sl + (sr - sl) * 0.22, sy]
        L["hair_side_sr"] = [sr - (sr - sl) * 0.22, sy]
    L["face"] = [eye_cx, eye_y]
    L["eyes"] = [eye_cx, eye_y]
    L["eye_sl"] = [eye_xl, eye_y]
    L["eye_sr"] = [eye_xr, eye_y]
    L["eye_w"] = [eye_w, 0]
    L["eye_h"] = [eye_h, 0]
    L["brow"] = [brow_x, brow_y]
    L["nose"] = [eye_cx + face_w * 0.045, nose_y]
    L["lip"] = [mouth_x, mouth_y]
    L["mouth_w"] = [mouth_w, 0]
    L["face_w"] = [face_w, 0]
    L["face_l"] = [face_l, eye_y]
    L["face_r"] = [face_r, eye_y]
    L["chin"] = [neck_x, chin_y if beard_chin is None else beard_chin]
    if beard_chin is not None:
        L["face_chin"] = [neck_x, chin_y]      # 수염 위 턱선 (얼굴 특징 기준)
    L["ear_sl"] = [el[0] + inset, el[1] + (el[2] - el[1]) * 0.8]
    L["ear_sr"] = [er[0] - inset, er[1] + (er[2] - er[1]) * 0.8]
    L["ear_back_sl"] = [el[0] + inset * 0.5, el[1] + (el[2] - el[1]) * 0.15]
    L["ear_back_sr"] = [er[0] - inset * 0.5, er[1] + (er[2] - er[1]) * 0.15]
    L["neck"] = [neck_x, neck_base]
    L["neck_mid"] = [neck_x, neck_y]
    L["neck_w"] = [neck_w, 0]
    # 목 옆 (장미 문신 자리): 목 가운데 높이, 목 폭의 바깥쪽
    L["neck_side_sl"] = [neck_x - neck_w * 0.31, neck_y + (neck_base - neck_y) * 0.25]
    L["neck_side_sr"] = [neck_x + neck_w * 0.31, neck_y + (neck_base - neck_y) * 0.25]

    # ---- 어깨: 목 아래에서 실루엣이 거의 다 넓어진 첫 줄
    ymax = neck_base + int(h * 0.14)
    wmax = max(sil_w(y) for y in range(neck_base, ymax))
    sh_y = neck_base
    for y in range(neck_base, ymax):
        if sil_w(y) >= wmax * 0.9:
            sh_y = y
            break
    shl, shr = edge(sh_y + int(h * 0.02))
    L["shoulder_y"] = [cx, sh_y]
    L["shoulder_sl"] = [shl, sh_y]
    L["shoulder_sr"] = [shr, sh_y]

    # ---- 팔: 바깥 윤곽에서 안쪽으로, 외곽선을 지나 살색이 끝날 때까지
    cell = ART_PX                    # 그림 도트 한 칸

    def arm_parts(y, side):
        """바깥 윤곽에서 안쪽으로: (바깥 외곽선 시작, 살 시작, 살 끝, 안쪽 외곽선 끝). 화면 왼쪽 → 오른쪽 순서로 돌려줌."""
        row_m, row_d = m[int(y)], dk[int(y)]
        xs_ = np.where(row_m)[0]
        if not len(xs_):
            return None
        step = 1 if side == "l" else -1
        x = int(xs_.min() if side == "l" else xs_.max())
        x0 = x
        n = 0
        while 0 <= x < W and row_m[x] and row_d[x] and n < h * 0.02:
            x += step
            n += 1
        s0 = x
        n = 0
        while 0 <= x < W and row_m[x] and not row_d[x] and n < h * 0.13:
            x += step
            n += 1
        s1 = x - step
        n = 0
        while 0 <= x < W and row_m[x] and row_d[x] and n < h * 0.012:
            x += step
            n += 1
        x1 = x - step
        if side == "l":
            return (x0, s0, s1, x1)
        return (x1, s1, s0, x0)

    def arm_span(y, side):
        """팔(손목)의 살 부분: 띠·패치를 살 한가운데에 맞추기 위한 구간."""
        q = arm_parts(y, side)
        if q is None:
            return None
        return (q[1], q[2])

    def band_w(y, side, s):
        """팔찌·시계 띠 폭: 살 폭 + 양쪽 외곽선을 한 칸씩 덮음."""
        return (s[1] - s[0]) + 2.0 * cell

    def soft_spans(y, xa, xb):
        """외곽선이 아닌(살·그늘) 구간들."""
        xa, xb = max(0, int(xa)), min(W, int(xb))
        row = m[int(y), xa:xb] & ~dk[int(y), xa:xb]
        return [(a_ + xa, b_ + xa) for a_, b_ in spans(row)]

    hand_len = h * 0.068
    for side in ("l", "r"):
        # 손끝: 허리 아래에서 바깥 윤곽이 안쪽으로 크게 꺾이는 줄
        y0 = top + int(h * 0.50)
        prev = edge(y0)[0] if side == "l" else edge(y0)[1]
        tip = None
        for y in range(y0, top + int(h * 0.78)):
            o = edge(y)[0] if side == "l" else edge(y)[1]
            jump = (o - prev) if side == "l" else (prev - o)
            if jump > h * 0.014:
                tip = y
                break
            prev = o
        if tip is None:
            tip = top + int(h * 0.63)
        wy = int(tip - hand_len * 1.16)
        ws = arm_span(wy, side)
        if ws is None or ws[1] - ws[0] < h * 0.008:
            e = edge(wy)
            ws = (e[0], e[0] + int(h * 0.03)) if side == "l" else (e[1] - int(h * 0.03), e[1])
        # 손목은 그 근처에서 가장 가는 줄
        best = (ws[1] - ws[0], wy, ws)
        for yy in range(int(wy - hand_len * 0.25), int(wy + hand_len * 0.2)):
            q = arm_span(yy, side)
            if q and h * 0.008 < q[1] - q[0] < best[0]:
                best = (q[1] - q[0], yy, q)
        _, wy, ws = best
        L["wrist_s" + side] = [(ws[0] + ws[1]) / 2.0, wy]
        L["wrist_w_s" + side] = [band_w(wy, side, ws), 0]
        hy = tip - hand_len * 0.5
        hq = arm_parts(hy, side)
        hs = arm_span(hy, side) or ws
        # 손 전체 폭: 바깥 윤곽에서 손가락이 끝나는 곳까지 (허벅지 살은 넓어서 제외)
        o_edge = edge(hy)[0] if side == "l" else edge(hy)[1]
        reach = h * 0.062
        def near_spans(y, o):
            # 바깥 윤곽에서 reach 안에서 시작하는 좁은 구간만 (넓은 허벅지 살은 빠짐)
            if side == "l":
                return [q for q in soft_spans(y, o, o + reach * 2.2) if q[0] <= o + reach and q[1] - q[0] <= h * 0.036]
            return [q for q in soft_spans(y, o - reach * 2.2, o + 1) if q[1] >= o - reach and q[1] - q[0] <= h * 0.036]
        fingers = [q for q in near_spans(hy, o_edge) if q[1] - q[0] >= cell * 1.2]
        if fingers:
            hs = (min(q[0] for q in fingers), max(q[1] for q in fingers))
        L["hand_s" + side] = [(hs[0] + hs[1]) / 2.0, hy]
        L["hand_w_s" + side] = [hs[1] - hs[0], 0]
        L["hand_tip_s" + side] = [(hs[0] + hs[1]) / 2.0, tip]
        # 손끝(손톱 자리): 손끝 바로 위 줄의 살 구간
        ny = tip - h * 0.012
        o2 = edge(ny)[0] if side == "l" else edge(ny)[1]
        tips = [q for q in near_spans(ny, o2) if q[1] - q[0] >= cell * 1.2]
        ts = max(tips, key=lambda q: q[1] - q[0]) if tips else hs
        L["nail_s" + side] = [(ts[0] + ts[1]) / 2.0, ny]
        L["nail_w_s" + side] = [ts[1] - ts[0], 0]
        # 반지 낄 손가락: 손 가운데 높이에서 손끝으로 이어지는 손가락 한 줄
        wide = [q for q in fingers if q[1] - q[0] >= cell * 2.2] or fingers
        fs = min(wide, key=lambda q: abs((q[0] + q[1]) / 2.0 - (ts[0] + ts[1]) / 2.0)) if wide else hs
        L["finger_s" + side] = [(fs[0] + fs[1]) / 2.0, hy]
        L["finger_w_s" + side] = [fs[1] - fs[0], 0]
        for key, f in (("arm_upper", 0.30), ("forearm", 0.74)):
            y = sh_y + (wy - sh_y) * f
            sp_ = arm_span(y, side) or ws
            L[key + "_s" + side] = [(sp_[0] + sp_[1]) / 2.0, y]
            L[key + "_w_s" + side] = [sp_[1] - sp_[0], 0]

    # ---- 다리와 발목
    def leg_spans(y):
        sp = [q for q in spans(m[int(y)]) if q[1] - q[0] > h * 0.012]
        if len(sp) < 2:
            e_ = edge(y)
            sp = [(e_[0], int(cx) - 2), (int(cx) + 2, e_[1])]
        return sp
    for side in ("l", "r"):
        # 발목: 발 위에서 다리가 가장 가늘어지는 줄
        best = None
        for yy in range(int(bot - h * 0.105), int(bot - h * 0.05)):
            sp = leg_spans(yy)
            q = sp[0] if side == "l" else sp[-1]
            wq = q[1] - q[0]
            if best is None or wq <= best[0]:
                best = (wq, yy, q)
        wq, ay, q = best
        L["ankle_s" + side] = [(q[0] + q[1]) / 2.0, ay]
        L["ankle_w_s" + side] = [wq, 0]
        # 종아리: 무릎과 발목 사이에서 다리가 가장 두꺼운 줄 (종아리 문신 자리, 2026-12-10)
        kn = top + h * 0.735
        bestc = None
        for yy in range(int(kn + (ay - kn) * 0.18), int(kn + (ay - kn) * 0.6), 2):
            sp = leg_spans(yy)
            qq = sp[0] if side == "l" else sp[-1]
            if bestc is None or qq[1] - qq[0] > bestc[0]:
                bestc = (qq[1] - qq[0], yy, qq)
        if bestc:
            cw, cy, qq = bestc
            L["calf_s" + side] = [(qq[0] + qq[1]) / 2.0, cy + h * 0.02]
            L["calf_w_s" + side] = [cw, 0]

    # ---- 몸통
    crotch = top + h * 0.535
    L["chest"] = [cx, sh_y + (crotch - sh_y) * 0.17]
    L["back_upper"] = [cx, sh_y + (crotch - sh_y) * 0.2]
    L["spine"] = [cx, sh_y + (crotch - sh_y) * 0.62]
    navel = [cx, sh_y + (crotch - sh_y) * 0.68]
    if view == "front":
        y0, y1 = int(sh_y + (crotch - sh_y) * 0.5), int(sh_y + (crotch - sh_y) * 1.02)
        x0, x1 = int(cx - h * 0.02), int(cx + h * 0.02)
        box = (~sk[y0:y1, x0:x1]) & m[y0:y1, x0:x1]
        lab, k = ndimage.label(box)
        best = None
        for i in range(1, k + 1):
            yy, xx = np.where(lab == i)
            if yy.min() == 0 or yy.max() == box.shape[0] - 1 or xx.min() == 0 or xx.max() == box.shape[1] - 1:
                continue
            if best is None or len(yy) > best[0]:
                best = (len(yy), x0 + float(xx.mean()), y0 + float(yy.mean()))
        if best:
            navel = [best[1], best[2]]
    L["belly"] = navel
    e = edge(top + h * 0.56)
    # 골반: 팔·손을 뺀 몸통 폭 (가운데에서 바깥으로 가다 처음 만나는 외곽선까지)
    def torso_half(y, step):
        x = int(cx)
        n = 0
        while 0 < x < W - 1 and m[int(y), x] and not (dk[int(y), x] and n > h * 0.04) and n < h * 0.14:
            x += step
            n += 1
        return n
    hy = top + h * 0.50
    halves_l = [torso_half(hy + d, -1) for d in range(-int(h * 0.01), int(h * 0.01) + 1, 2)]
    halves_r = [torso_half(hy + d, 1) for d in range(-int(h * 0.01), int(h * 0.01) + 1, 2)]
    hl, hr = float(np.median(halves_l)), float(np.median(halves_r))
    L["hip_w"] = [hl + hr, 0]
    L["hip_sl"] = [cx - hl * 0.66, hy]
    L["hip_sr"] = [cx + hr * 0.66, hy]
    L["thigh"] = [cx - (cx - e[0]) * 0.5, top + h * 0.62]
    L["knee"] = [cx - (cx - e[0]) * 0.5, top + h * 0.735]
    L["foot"] = [cx, bot - h * 0.02]
    L["bbox"] = [int(xs.min()), top, int(xs.max()), bot]
    L["cx"] = [cx, 0]

    # 화면 좌우(sl/sr) -> 캐릭터 좌우. 정면에서는 화면 왼쪽이 캐릭터 오른쪽.
    out = {}
    for k, v in L.items():
        k2 = k
        if k.endswith("_sl"):
            k2 = k[:-3] + ("_r" if view == "front" else "_l")
        elif k.endswith("_sr"):
            k2 = k[:-3] + ("_l" if view == "front" else "_r")
        out[k2] = [round(float(x), 1) for x in v]
    return out


# ---------------------------------------------------------------- 옷 입은 그림의 손

def outfit_hands(a, view, top, h):
    """옷 입은 그림(일상복·검사복)에서 손목·손·손가락·손끝을 다시 찾습니다 (2026-12-12).
    신체 그림과 손 자세가 다른 캐릭터의 반지·네일·시계를 그 옷 그림의 손에 따로 맞추려고 씀.
    detect() 의 손 찾기와 같은 방법(바깥 윤곽이 안쪽으로 꺾이는 줄 = 손끝). 못 찾은 쪽은 빠짐. 키는 캐릭터 기준 l/r."""
    H, W = a.shape[:2]
    top, h = int(top), float(h)
    m = a[:, :, 3] > 0
    dk = dark_mask(a)
    cell = ART_PX
    out = {}

    def edge(y):
        r = np.where(m[int(y)])[0]
        return (int(r.min()), int(r.max())) if len(r) else None

    def arm_span(y, side):
        row_m, row_d = m[int(y)], dk[int(y)]
        xs_ = np.where(row_m)[0]
        if not len(xs_):
            return None
        step = 1 if side == "l" else -1
        x = int(xs_.min() if side == "l" else xs_.max())
        n = 0
        while 0 <= x < W and row_m[x] and row_d[x] and n < h * 0.02:
            x += step
            n += 1
        s0 = x
        n = 0
        while 0 <= x < W and row_m[x] and not row_d[x] and n < h * 0.13:
            x += step
            n += 1
        s1 = x - step
        return (s0, s1) if side == "l" else (s1, s0)

    def soft_spans(y, xa, xb):
        xa, xb = max(0, int(xa)), min(W, int(xb))
        row = m[int(y), xa:xb] & ~dk[int(y), xa:xb]
        return [(a_ + xa, b_ + xa) for a_, b_ in spans(row)]

    hand_len = h * 0.068
    for side in ("l", "r"):
        try:
            y0 = top + int(h * 0.50)
            e0 = edge(y0)
            if e0 is None:
                continue
            prev = e0[0] if side == "l" else e0[1]
            tip = None
            for y in range(y0, min(H - 1, top + int(h * 0.78))):
                e = edge(y)
                if e is None:
                    break
                o = e[0] if side == "l" else e[1]
                jump = (o - prev) if side == "l" else (prev - o)
                if jump > h * 0.014:
                    tip = y
                    break
                prev = o
            if tip is None:
                continue
            wy = int(tip - hand_len * 1.16)
            ws = arm_span(wy, side)
            if ws is None or ws[1] - ws[0] < h * 0.008:
                continue
            best = (ws[1] - ws[0], wy, ws)
            for yy in range(int(wy - hand_len * 0.25), int(wy + hand_len * 0.2)):
                q = arm_span(yy, side)
                if q and h * 0.008 < q[1] - q[0] < best[0]:
                    best = (q[1] - q[0], yy, q)
            _, wy, ws = best
            hy = tip - hand_len * 0.5
            hs = arm_span(hy, side) or ws
            eh = edge(hy)
            o_edge = eh[0] if side == "l" else eh[1]
            reach = h * 0.062

            def near_spans(y, o):
                if side == "l":
                    return [q for q in soft_spans(y, o, o + reach * 2.2) if q[0] <= o + reach and q[1] - q[0] <= h * 0.036]
                return [q for q in soft_spans(y, o - reach * 2.2, o + 1) if q[1] >= o - reach and q[1] - q[0] <= h * 0.036]
            fingers = [q for q in near_spans(hy, o_edge) if q[1] - q[0] >= cell * 1.2]
            if fingers:
                hs = (min(q[0] for q in fingers), max(q[1] for q in fingers))
            ny = tip - h * 0.012
            en = edge(ny)
            o2 = en[0] if side == "l" else en[1]
            tips = [q for q in near_spans(ny, o2) if q[1] - q[0] >= cell * 1.2]
            ts = max(tips, key=lambda q: q[1] - q[0]) if tips else hs
            wide = [q for q in fingers if q[1] - q[0] >= cell * 2.2] or fingers
            fs = min(wide, key=lambda q: abs((q[0] + q[1]) / 2.0 - (ts[0] + ts[1]) / 2.0)) if wide else hs
            k = ("_r" if side == "l" else "_l") if view == "front" else ("_l" if side == "l" else "_r")
            out["wrist" + k] = [(ws[0] + ws[1]) / 2.0, float(wy)]
            out["hand" + k] = [(hs[0] + hs[1]) / 2.0, float(hy)]
            out["nail" + k] = [(ts[0] + ts[1]) / 2.0, float(ny)]
            out["finger" + k] = [(fs[0] + fs[1]) / 2.0, float(hy)]
        except Exception:
            continue
    return out


# ---------------------------------------------------------------- 옷이 가린 곳

def cover_mask(outfit, body, neck_y):
    """옷이 몸을 가린 픽셀 (턱 아래).

    1. 살색이 아니고 신체 그림과 색이 다른 곳 (기본)
    2. 신체 그림의 속옷과 색이 비슷한 어두운 옷: 색은 같아도 옷 (머리카락·외곽선은 제외)
    3. 살색과 비슷한 옷(크림색 셔츠 등): 신체 그림에서 그 자리가 속옷이거나 색 차이가 큰 넓은 면
    """
    al = outfit[:, :, 3] > 0
    bo = body[:, :, 3] > 0
    d = np.abs(outfit[:, :, :3].astype(int) - body[:, :, :3].astype(int)).sum(axis=2)
    so, sb = skin_mask(outfit), skin_mask(body)
    cov = al & ~so & ((d > 60) | ~bo)
    # 2. 두 그림에서 색이 같은 살 아닌 면: 턱 위(머리)와 이어지면 머리카락, 아니면 속옷 위에 겹친 옷
    same = al & bo & ~so & (d <= 60)
    core = ndimage.binary_erosion(same, iterations=6)
    lab, n = ndimage.label(core)
    if n:
        sizes = ndimage.sum(core, lab, range(1, n + 1))
        # 팔·다리 외곽선 조각(가늘고 작음)은 빼고, 넓은 면만 속옷 위 옷으로 봄
        under = [i + 1 for i, sl in enumerate(ndimage.find_objects(lab))
                 if sl[0].start >= int(neck_y) and sizes[i] >= 200
                 and min(sl[0].stop - sl[0].start, sl[1].stop - sl[1].start) >= 8]
        cov |= ndimage.binary_dilation(np.isin(lab, under), iterations=8) & same
    # 3. 살색 옷: 신체 그림에서 속옷인 자리이거나, 살과 색이 다르면서 다른 옷에 둘러싸인 면
    #    (맨팔의 명암이 조금 다른 것은 옷이 아니므로 둘레를 봄)
    cand = ndimage.binary_opening(so & bo & ((sb & (d > 60)) | (~sb & ~dark_mask(body))), iterations=2)
    lab, n = ndimage.label(cand)
    for i, sl in enumerate(ndimage.find_objects(lab)):
        y0, y1 = max(0, sl[0].start - 6), min(al.shape[0], sl[0].stop + 6)
        x0, x1 = max(0, sl[1].start - 6), min(al.shape[1], sl[1].stop + 6)
        comp = lab[y0:y1, x0:x1] == i + 1
        if comp.sum() < 400:
            continue
        ring = ndimage.binary_dilation(comp, iterations=5) & ~comp
        if float((ring & cov[y0:y1, x0:x1]).sum()) >= 0.5 * float(ring.sum()):
            cov[y0:y1, x0:x1] |= comp
    # 맨살 바로 옆의 어두운 줄은 팔·다리 외곽선 (옷 입은 그림의 팔 위치가 신체 그림과 조금 달라도 옷으로 치지 않음)
    bare = ndimage.binary_opening(so & ~cov, iterations=2)       # 살색 옷으로 판정된 면은 맨살이 아님
    cov &= ~(dark_mask(outfit) & ndimage.binary_dilation(bare, iterations=int(round(ART_PX * 1.5))))
    cov[:int(neck_y)] = False
    cov = ndimage.binary_opening(cov, iterations=5)     # 외곽선처럼 가는 것은 옷으로 보지 않음
    cov = ndimage.binary_closing(cov, iterations=5)
    return cov & al


# ---------------------------------------------------------------- 확인용 그림

DEMO = {("watch", "wrist_r"), ("bracelet", "wrist_l"), ("ring", "hand_l"), ("earring", "ear_r"), ("glasses", "face"),
        ("headband", "head_top"), ("anklet", "ankle_r"), ("necklace", "neck"), ("hairclaw", "hair_back"), ("tattoo_arm", "forearm_l")}


def debug_png(imgs, lms, placed, path):
    tiles = []
    for view in ("front", "back"):
        for outfit in ("body", "gown"):
            a = imgs[(outfit, view)]
            im = Image.new("RGBA", (a.shape[1], a.shape[0]), (112, 120, 128, 255))
            im.alpha_composite(Image.fromarray(a))
            if outfit == "body":
                d = ImageDraw.Draw(im)
                for k, v in lms[view].items():
                    if k.endswith("_w") or "_w_" in k or k in ("bbox", "cx", "shoulder_y", "face_w", "mouth_w", "headband_w", "head_w", "eye_w", "face", "head", "neck_mid", "top"):
                        continue
                    x, y = v
                    d.ellipse((x - 5, y - 5, x + 5, y + 5), outline=(0, 255, 200, 255), width=2)
                    d.text((x + 7, y - 6), k, fill=(255, 255, 0, 255))
            else:
                for acc in placed:
                    if acc["view"] != view or acc["shows"]["gown"] == "none" or (acc["item"], acc["anchor"]) not in DEMO:
                        continue
                    im.alpha_composite(acc["img"], (int(acc["pos"][0]), int(acc["pos"][1])))
            tiles.append(im)
    w = sum(t.width for t in tiles)
    out = Image.new("RGBA", (w, tiles[0].height))
    x = 0
    for t in tiles:
        out.paste(t, (x, 0))
        x += t.width
    out.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("inputs", nargs="+")
    ap.add_argument("--id", required=True, help="캐릭터 번호 (예: 01)")
    ap.add_argument("--name", required=True)
    ap.add_argument("--sex", required=True, choices=["F", "M"])
    ap.add_argument("--age", required=True, type=int)
    ap.add_argument("--out", default=None)
    ap.add_argument("--keep-source", default=None, help="원본을 새 이름으로 복사해 둘 폴더")
    ap.add_argument("--height", type=int, nargs=2, default=None, help="차트 키 범위(cm) 직접 지정")
    ap.add_argument("--bmi", type=float, default=None, help="차트 체질량지수 기준 직접 지정")
    ap.add_argument("--debug", default=None)
    ap.add_argument("--review", default=None, help="액세서리 맞춤 점검표(확대 컷 모음) PNG 를 여기에 저장")
    ap.add_argument("--tag", default=None, help="폴더·파일 이름 (기본: 번호_이름_나이)")
    ap.add_argument("--frame-with", default=None, nargs="*", help="이 폴더(들)의 그림까지 포함한 틀로 자름 (두 벌을 같은 자리에 겹치려고)")
    ap.add_argument("--alien", default=None,
                    help="거죽 속 본모습 6장 폴더 (112번). 같은 틀로 잘라 assets/characters_special/<태그>_외계인 세트를 따로 만듦")
    ap.add_argument("--landmarks-from", default=None,
                    help="부위를 찾지 않고 이 JSON({front, back})의 기준점을 그대로 씀 (사람과 생김새가 다른 본모습 세트: 같은 틀의 사람 그림 것을 물려받음)")
    ap.add_argument("--skin", default=None,
                    help="벗겨져 바닥에 놓인 거죽 2장(정면·후면) 폴더 (112번). 따로 잘라 <태그>_거죽_정면/후면.png 로 저장하고 몸 그림 틀 기준 자리를 적어 둠")
    ap.add_argument("--cane-free", default=None,
                    help="지팡이 없는 6장 폴더. 지팡이를 물건(cane)으로 굽고, 지팡이 없는 세트를 assets/characters_special 에 따로 만듦 (tools/cane.py)")
    ap.add_argument("--collar-free", default=None,
                    help="목걸이(금속 버클 목줄) 없는 6장 폴더. 목걸이를 물건(collar)으로 굽고, 목걸이 없는 세트를 따로 만듦 (tools/collar.py)")
    ap.add_argument("--wings", default=None,
                    help="날개 두 프레임(A, B) PNG 가 든 폴더 (102번 요정). 몸 그림과 같은 틀로 잘라 <태그>_날개_A/B.png 로 저장, 게임이 번갈아 그림")
    args = ap.parse_args()
    files = []
    for i in args.inputs:
        if os.path.isdir(i):
            files += [os.path.join(i, f) for f in sorted(os.listdir(i)) if f.lower().endswith(".png")]
        else:
            files.append(i)
    tag = args.tag or "%s_%s_%d" % (args.id, args.name.replace(" ", ""), args.age)   # 외국 이름의 띄어쓰기는 폴더 이름에서만 뺌
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    out_dir = args.out or os.path.join(root, "assets", "characters", tag)
    os.makedirs(out_dir, exist_ok=True)
    ov_pre = {}
    if os.path.exists(os.path.join(out_dir, "landmarks_override.json")):
        ov_pre = json.load(open(os.path.join(out_dir, "landmarks_override.json"), encoding="utf-8"))
    # "phantom": {"donor": 태그} = 몸이 안 보이는 캐릭터(111번 투명인간). 옷·속옷이 여러 덩어리로 떠 있으므로 덩어리를 다 살려 읽음
    phantom_opt = ov_pre.get("phantom")
    loader = load_parts if phantom_opt else load_clean
    imgs, srcs = {}, {}
    for f in files:
        o, v = classify(f)
        if o and v:
            imgs[(o, v)] = loader(f)
            srcs[(o, v)] = f
    need = [(o, v) for o in OUTFITS.values() for v in VIEWS.values()]
    miss = [k for k in need if k not in imgs]
    if miss:
        sys.exit("빠진 그림: %s" % miss)

    # 함께 겹칠 다른 한 벌 (지팡이 있는/없는 그림): 같은 틀로 잘라야 바꿔 끼워도 자리가 안 움직임
    extra = {}
    frame_only = []          # 틀을 정할 때만 보는 그림들
    fw = list(args.frame_with or [])
    for d_ in fw[1:] + [x for x in (args.alien,) if x]:
        for f in sorted(os.listdir(d_)):
            if f.lower().endswith(".png"):
                frame_only.append(load_layer(os.path.join(d_, f)))
    # 투명인간: 기증자의 몸을 같은 틀에 맞춰 놓음 (tools/phantom.py). 계산에만 쓰고 저장하지 않음
    ghost = {}
    if phantom_opt:
        import phantom
        ghost = phantom.build(imgs, str(phantom_opt["donor"]), phantom_opt)
    other_dir = args.cane_free or args.collar_free or (fw[0] if fw else None)
    if other_dir:
        for f in sorted(os.listdir(other_dir)):
            if f.lower().endswith(".png"):
                o, v = classify(f)
                if o and v:
                    extra[(o, v)] = load_clean(os.path.join(other_dir, f))
        miss = [k for k in need if k not in extra]
        if miss:
            sys.exit("함께 쓸 그림 폴더에 빠진 그림: %s" % miss)

    # 날개 (2026-12-12 사용자, 102번 요정): 몸과 따로 그린 두 프레임. 같은 틀에 넣어야 몸에 붙음
    wings = []
    if args.wings:
        for f in sorted(os.listdir(args.wings)):
            if f.lower().endswith(".png"):
                wings.append(load_layer(os.path.join(args.wings, f)))
        if len(wings) < 2:
            sys.exit("날개 폴더에 PNG 두 장(A, B)이 있어야 합니다")
    # 공통 틀로 자르기
    every = list(imgs.values()) + list(extra.values()) + wings + frame_only + list(ghost.values())
    x0 = min(np.where(a[:, :, 3] > 0)[1].min() for a in every)
    x1 = max(np.where(a[:, :, 3] > 0)[1].max() for a in every)
    y0 = min(np.where(a[:, :, 3] > 0)[0].min() for a in every)
    y1 = max(np.where(a[:, :, 3] > 0)[0].max() for a in every)

    def crop(a):
        pad = np.zeros((y1 - y0 + 1 + MARGIN * 2, x1 - x0 + 1 + MARGIN * 2, 4), dtype=np.uint8)
        pad[MARGIN:MARGIN + y1 - y0 + 1, MARGIN:MARGIN + x1 - x0 + 1] = a[y0:y1 + 1, x0:x1 + 1]
        return pad
    for k in imgs:
        imgs[k] = crop(imgs[k])
    for k in extra:
        extra[k] = crop(extra[k])
    wings = [crop(w) for w in wings]
    ghost = {k: crop(a) for k, a in ghost.items()}

    inv_o = {v: k for k, v in OUTFITS.items()}
    inv_v = {v: k for k, v in VIEWS.items()}

    def fname(o, v):
        return "%s_%s_%s.png" % (tag, inv_o[o], inv_v[v])

    for (o, v), a in imgs.items():
        Image.fromarray(a).save(os.path.join(out_dir, fname(o, v)), optimize=True)
        if args.keep_source:
            os.makedirs(args.keep_source, exist_ok=True)
            dst = os.path.join(args.keep_source, fname(o, v))
            if os.path.abspath(srcs[(o, v)]) != os.path.abspath(dst):
                _copy(srcs[(o, v)], dst)

    if ghost:
        # 여기서부터의 계산(부위 찾기·옷이 가린 곳·액세서리 맞춤)은 '있을 법한 몸'에 옷을 입힌 그림으로 함
        fit = {}
        for (o, v), a in imgs.items():
            fit[(o, v)] = ghost[v] if o == "body" else phantom.over(a, ghost[v])
        imgs = fit
    set_tone(imgs[("body", "front")])
    ov_path = os.path.join(out_dir, "landmarks_override.json")
    hint = {}
    FUR["on"] = False
    if os.path.exists(ov_path):
        ov0 = json.load(open(ov_path, encoding="utf-8"))
        hint = ov0.get("hint", {})
        if ov0.get("fur"):
            # 몸에서 가장 흔한 따뜻한 색이 털이므로 방금 배운 색은 털 색으로 쓰고, 살색은 기본값(또는 "tone")으로 되돌림
            FUR["h"] = TONE["h"]
            FUR["top"] = int(ov0.get("front", {}).get("chin", [0, 0])[1] + ART_PX * 2)
            TONE.update({"h": 20.0, "s": 0.38, "v": 1.0, "dark": 95.0})
            TONE.update(ov0.get("tone", {}))
            FUR["on"] = True
    if args.landmarks_from:
        lms = json.load(open(args.landmarks_from, encoding="utf-8"))
        # 키(정수리·발바닥)만은 이 그림에서 다시 잼
        for v in ("front", "back"):
            ys_ = np.where((imgs[("body", v)][:, :, 3] > 0).any(axis=1))[0]
            lms[v]["top"] = [lms[v]["cx"][0], float(ys_.min())]
            lms[v]["foot_bottom"] = [lms[v]["cx"][0], float(ys_.max())]
    else:
        lms = {"front": detect(imgs[("body", "front")], "front", hint=hint)}
        # 후면은 정면에서 찾은 턱·목·눈 높이를 이어받음 (화면 기준 좌표 그대로)
        lms["back"] = detect(imgs[("body", "back")], "back", ref=lms["front"])
    ov_path = os.path.join(out_dir, "landmarks_override.json")
    acc_ov = {}
    want_prosthesis = False
    opt = {}
    if os.path.exists(ov_path):
        ov = json.load(open(ov_path, encoding="utf-8"))
        for v in ov:
            if v in lms:
                lms[v].update(ov[v])
        # "accessories": {"glasses@face@front": [dx, dy]} = 그 액세서리만 그림 픽셀 단위로 더 밀기
        acc_ov = ov.get("accessories", {})
        # "prosthesis": true = 한쪽 팔이 없는 캐릭터. 반대쪽 팔을 뒤집은 의수를 액세서리로 구움 (tools/prosthesis.py)
        want_prosthesis = bool(ov.get("prosthesis", False))
        # 특이 캐릭터 (2026-12-12 사용자, 102~105번)
        #   "no_accessories": true  = 액세서리를 굽지 않음 (103번 로봇: 몸 전체가 금속이라 따로 붙일 물건이 없음)
        #   "twin": {"split": x}     = 샴쌍둥이. 가운데(x, 없으면 그림 한가운데)에서 갈라 두 사람을 따로 찾고, 둘째의 자리는 이름 뒤에 _b
        #   "skip_anchors": [...]    = 이 자리에는 아무것도 굽지 않음 (105번: 머리카락에 묻힌 발목 등). "ear_r@back" 처럼 한쪽 면만도 가능
        #   "lens_only": [...]       = 수염·머리카락에 덮인 자리: 물건은 있지만 돋보기로만 보임 (105번, 2026-12-12 사용자). "ear_r@back" 꼴도 가능
        #   "height": [a, b]         = 차트 키 범위 직접 지정 (102번 요정)
        #   "fur": true              = 쇄골 아래가 전부 털 (109번): 털도 몸으로 보고 물건을 맞추고, 떼는 물건은 뗀 자리에 맨살 자국 그림(after)을 같이 구움
        #   skip_anchors 에 "item:tattoo_arm" 꼴로 쓰면 그 물건은 어느 자리에도 굽지 않음
        #   "no_wax": true           = 털 캐릭터지만 뗀 자국 그림은 굽지 않음 (114번 여우 수인: 온몸이 털이라 털도 몸으로 보되, 왁싱 장난은 109번만의 것)
        #   "only": ["shuri_", …]    = 이 말로 시작하는 자리(손으로 찍은 점)에만 굽고 나머지는 전부 비움 (116번: 신체 그림이 통나무라 사람 몸 자리가 없음)
        opt = {k: ov[k] for k in ("no_accessories", "twin", "skip_anchors", "lens_only", "height", "fur", "no_wax", "only") if k in ov}
    h = lms["front"]["foot_bottom"][1] - lms["front"]["top"][1]
    art_px = float(lms["front"].get("art_px", [ART_PX])[0])
    # 키·체형: 그림 크기에서 어림 (같은 틀이라 캐릭터끼리 키 차이가 그대로 살아남)
    fig_cm = h * CM_PER_PX * (1.07 if args.sex == "M" and args.age >= 15 else 1.0)
    height_range = [int(round(fig_cm - 4)), int(round(fig_cm + 4))]
    if args.height:
        height_range = [args.height[0], args.height[1]]
    if opt.get("height"):
        height_range = [int(opt["height"][0]), int(opt["height"][1])]
    area = float((imgs[("body", "front")][:, :, 3] > 0).sum()) / (h * h)
    bmi = 20.0 * (area / 0.166) ** 1.25
    if args.age < 13:
        bmi *= 0.82
    bmi = float(min(45.0, max(15.0, bmi)))
    if args.bmi:
        bmi = args.bmi
    if os.path.exists(ov_path):
        # landmarks_override.json 의 "bmi": 사람과 비율이 다른 캐릭터(101번 강아지 수인처럼 머리·귀가 큰 그림)의 차트 체형 직접 지정
        ov_bmi = json.load(open(ov_path, encoding="utf-8")).get("bmi")
        if ov_bmi:
            bmi = float(ov_bmi)

    # 옷이 가린 곳
    covers = {}
    for (o, v), a in imgs.items():
        if o == "body":
            continue
        cov = cover_mask(a, imgs[("body", v)], lms[v]["chin"][1])
        if o in ov_pre.get("cover_full", []):
            # landmarks_override.json 의 "cover_full": ["street"] = 턱 아래가 전부 옷인 그림 (113번: 살색과 비슷한 코트가 온몸을 덮음).
            # 색으로는 옷과 살을 못 가르므로 턱 아래 실루엣 전체를 옷이 가린 곳으로 침
            cov = a[:, :, 3] > 0
            cov[:int(lms[v]["chin"][1])] = False
        if o in ov_pre.get("bare_below", {}):
            # landmarks_override.json 의 "bare_below": {"street": y, "gown": y} = 이 높이 아래는 옷이 없음 (117번: 치마·검사복 자락 아래는 맨 꼬리.
            # 옷 그림마다 꼬리 무늬가 조금씩 달라 색으로는 옷이 가린 것처럼 보임)
            cov[int(ov_pre["bare_below"][o]):] = False
        covers[(o, v)] = cov
        Image.fromarray(np.where(cov, 255, 0).astype(np.uint8)).save(os.path.join(out_dir, fname(o, v).replace(".png", "_cover.png")), optimize=True)

    # 옷 입은 그림의 손 자리 (신체 그림과 자세가 다를 때 반지·네일·시계를 그 그림에 따로 맞춤)
    olms = {}
    for (o, v), a in imgs.items():
        if o != "body":
            olms[(o, v)] = outfit_hands(a, v, lms[v]["top"][1], lms[v]["foot_bottom"][1] - lms[v]["top"][1])
    # 날개: 뒷모습에서는 날개가 등을 덮음 → 옷처럼 가린 곳으로 쳐서 그 밑의 물건을 잘라 내거나 숨김
    wing_files = []
    if wings:
        wu = np.zeros(wings[0].shape[:2], dtype=bool)
        for i, w in enumerate(wings):
            wf = "%s_날개_%s.png" % (tag, "AB"[i] if i < 2 else str(i))
            Image.fromarray(w).save(os.path.join(out_dir, wf), optimize=True)
            wing_files.append(wf)
            wu |= w[:, :, 3] > 0
            if args.keep_source:
                os.makedirs(os.path.join(args.keep_source, tag + "_날개"), exist_ok=True)
                src_w = sorted(f for f in os.listdir(args.wings) if f.lower().endswith(".png"))[i]
                _copy(os.path.join(args.wings, src_w), os.path.join(args.keep_source, tag + "_날개", src_w))
        for o in ("street", "gown"):
            covers[(o, "back")] = covers[(o, "back")] | wu
    skip_set = set(opt.get("skip_anchors", []))
    skip_fn = (lambda an: an in skip_set) if skip_set else None
    if opt.get("only"):
        only_pre = tuple(opt["only"])
        skip_fn = lambda an: not an.startswith("item:") and not an.startswith(only_pre)
    lens_set = set(opt.get("lens_only", []))
    lens_fn = (lambda an: an in lens_set) if lens_set else None
    twin_b = None
    if opt.get("no_accessories"):
        # 굽지 않아도 틀니 그림(acc/denture.png)과 빈 보고서는 남김
        placed = ACC.build_all(out_dir, lms, art_px, imgs, covers, acc_ov, skin_mask, olms, skip=lambda an: True)
    elif opt.get("twin") is not None:
        W_ = imgs[("body", "front")].shape[1]
        sx = int((opt["twin"] or {}).get("split", W_ // 2))
        halves = []
        for lo, hi in ((0, sx), (sx, W_)):
            fa = imgs[("body", "front")].copy()
            fa[:, :lo] = 0
            fa[:, hi:] = 0
            fb = imgs[("body", "back")].copy()      # 뒷모습은 좌우가 바뀜
            fb[:, :W_ - hi] = 0
            fb[:, W_ - lo:] = 0
            lf = detect(fa, "front", hint=hint)
            halves.append({"front": lf, "back": detect(fb, "back", ref=lf)})
        A, twin_b = halves
        # 배꼽은 하나(가운데): 첫째의 배 자리는 몸 전체 기준, 둘째는 배 물건 없음. 안쪽 팔은 없으므로 그쪽 자리도 뺌
        arm = ("wrist_", "hand_", "arm_upper_", "forearm_", "hip_")
        for v in ("front", "back"):
            A[v]["belly"] = lms[v]["belly"]
        skip_a = lambda an: an in skip_set or (an.startswith(arm) and an.endswith("_l"))
        skip_b = lambda an: an in skip_set or an == "belly" or (an.startswith(arm) and an.endswith("_r"))
        placed = ACC.build_all(out_dir, A, art_px, imgs, covers, acc_ov, skin_mask, olms, skip=skip_a, lens=lens_fn)
        rep_a = (list(ACC.build_all.report), list(ACC.build_all.skipped), dict(ACC.build_all.stats))
        placed += ACC.build_all(out_dir, twin_b, art_px, imgs, covers, acc_ov, skin_mask, olms, suffix="_b", skip=skip_b, clear=False, lens=lens_fn)
        ACC.build_all.report = rep_a[0] + ACC.build_all.report
        ACC.build_all.skipped = rep_a[1] + ACC.build_all.skipped
        ACC.build_all.stats = {k: rep_a[2].get(k, 0) + ACC.build_all.stats.get(k, 0) for k in ACC.build_all.stats}
        # 게임이 쓰는 기준점: 얼굴·목·팔다리는 첫째 것, 둘째 것은 이름 뒤에 _b (몸 전체의 가운데·키는 그대로)
        keep = ("cx", "top", "foot", "foot_bottom", "bbox", "belly", "spine", "thigh", "knee")
        for v in ("front", "back"):
            whole = dict(lms[v])
            lms[v] = dict(A[v])
            for k in keep:
                if k in whole:
                    lms[v][k] = whole[k]
            for k, val in twin_b[v].items():
                if k not in keep:
                    lms[v][k + "_b"] = val
    else:
        placed = ACC.build_all(out_dir, lms, art_px, imgs, covers, acc_ov, skin_mask, olms, skip=skip_fn, lens=lens_fn,
                               bald=({"fur": fur_mask, "skin": bare_skin} if opt.get("fur") and not opt.get("no_wax") else None))
    st_ = getattr(ACC.build_all, "stats", {})
    print("  크기 줄여 맞춤 %d, 옷 그림에 따로 맞춤 %d, 일상복에서는 가려짐 %d" % (st_.get("scaled", 0), st_.get("refit", 0), st_.get("hidden_street", 0)))
    if want_prosthesis:
        import prosthesis
        pe = prosthesis.build(out_dir, imgs)
        placed += pe
        print("  의수:", ", ".join("%s %s" % (e["view"], e["shows"]) for e in pe) or "팔 없는 쪽을 못 찾음")
    cane_meta = {}
    if args.cane_free:
        import cane
        free_tag = tag + "_지팡이없음"
        free_out = os.path.join(root, "assets", "characters_special", free_tag)
        cmd = [sys.executable, os.path.abspath(__file__), args.cane_free, "--id", args.id, "--name", args.name,
               "--sex", args.sex, "--age", str(args.age), "--tag", free_tag, "--out", free_out,
               "--frame-with", os.path.dirname(srcs[("body", "front")])]
        if args.height:
            cmd += ["--height", str(args.height[0]), str(args.height[1])]
        if args.keep_source:
            cmd += ["--keep-source", os.path.join(args.keep_source, tag + "_지팡이 미사용")]
        import subprocess
        pr = subprocess.run(cmd, capture_output=True, text=True)
        if pr.returncode != 0 or "OK " not in pr.stdout:
            sys.exit("지팡이 없는 그림 처리 실패: " + (pr.stdout + pr.stderr).strip()[-400:])
        free_meta = json.load(open(os.path.join(free_out, "character.json"), encoding="utf-8"))
        ce = cane.build(out_dir, imgs, extra)
        placed += ce
        cane_meta = {"cane_free": free_tag, "cane_ok": cane.shared_items(placed, free_meta["accessories"])}
        print("  지팡이:", ", ".join("%s %dx%d" % (e["view"], e["size"][0], e["size"][1]) for e in ce) or "못 찾음",
              "/ 두 벌 모두 같은 자리에 맞는 물건 %d 개" % len(cane_meta["cane_ok"]))
    meta = {
        "id": args.id, "name": args.name, "sex": args.sex, "age": args.age, "tag": tag,
        "size": [int(imgs[("body", "front")].shape[1]), int(imgs[("body", "front")].shape[0])],
        "art_px": round(art_px, 2),
        "height_range": height_range, "bmi": round(bmi, 1),
        "tone": {k: round(v, 3) for k, v in TONE.items()},
        "files": {o + "_" + v: fname(o, v) for (o, v) in imgs},
        "landmarks": lms,
        "accessories": [{k: v for k, v in acc.items() if k not in ("img", "demo")} for acc in placed],
    }
    if getattr(ACC.build_all, "face_shift", None):
        # 모자·후드·마스크를 쓴 옷 그림은 얼굴이 몇 칸 옮겨 그려져 있음: {"street": [dx, dy]}
        meta["face_shift"] = ACC.build_all.face_shift
    if wing_files:
        # 정면은 날개 → 몸, 뒷모습은 몸 → 날개 순서로 그림
        meta["wings"] = wing_files
    if twin_b is not None:
        meta["twin"] = True
    if args.collar_free:
        # 목걸이 (2026-12-12 사용자, 101번): 지팡이와 같은 방식. 누르면 목걸이 없는 세트로 통째로 바뀜
        import collar
        free_tag = tag + "_목걸이없음"
        free_out = os.path.join(root, "assets", "characters_special", free_tag)
        cmd = [sys.executable, os.path.abspath(__file__), args.collar_free, "--id", args.id, "--name", args.name,
               "--sex", args.sex, "--age", str(args.age), "--tag", free_tag, "--out", free_out,
               "--frame-with", os.path.dirname(srcs[("body", "front")])]
        if args.height:
            cmd += ["--height", str(args.height[0]), str(args.height[1])]
        if args.keep_source:
            cmd += ["--keep-source", os.path.join(args.keep_source, tag + "_목걸이 미착용")]
        # 두 벌은 목 둘레만 다른 같은 그림: 손으로 잡은 보정(landmarks_override.json)도 그대로 물려줌
        if os.path.exists(ov_path):
            os.makedirs(free_out, exist_ok=True)
            _copy(ov_path, os.path.join(free_out, "landmarks_override.json"))
        import subprocess
        pr = subprocess.run(cmd, capture_output=True, text=True)
        if pr.returncode != 0 or "OK " not in pr.stdout:
            sys.exit("목걸이 없는 그림 처리 실패: " + (pr.stdout + pr.stderr).strip()[-400:])
        free_meta = json.load(open(os.path.join(free_out, "character.json"), encoding="utf-8"))
        ce = collar.build(out_dir, imgs, extra)
        placed += ce
        cane_meta = {"collar_free": free_tag, "collar_ok": collar.shared_items(placed, free_meta["accessories"])}
        print("  목걸이:", ", ".join("%s %dx%d" % (e["view"], e["size"][0], e["size"][1]) for e in ce) or "못 찾음",
              "/ 목걸이를 한 채로 붙일 수 있는 물건 %d 개" % len(cane_meta["collar_ok"]))
        meta["accessories"] = [{k: v for k, v in acc.items() if k not in ("img", "demo")} for acc in placed]
    meta.update(cane_meta)
    if phantom_opt:
        meta["invisible"] = True      # 몸이 안 보임: 물건은 '있을 법한 자리'에 떠 있음 (tools/phantom.py)
    # 게임이 따로 읽는 손으로 잰 값 (112번 지퍼 자리 등): landmarks_override.json 의 "extra" 를 그대로 옮김
    meta.update(ov_pre.get("extra", {}))
    if ov_pre.get("model"):
        # 3D 모델 캐릭터 (115번 집주인): 그림 여섯 장은 모델을 구워 낸 것(tools/bake_poly.gd). 게임이 돌릴 때 모델을 그림에 딱 맞춰 겹칠 수 있게
        # 구운 틀에서 잘라 낸 자리(crop)와, 모델 원점(가로 가운데·발바닥)이 잘라 낸 그림의 어느 픽셀인지(origin)를 적어 둠
        mo = dict(ov_pre["model"])
        fo = mo.pop("frame_origin", [469, 1624])
        mo["crop"] = [int(x0) - MARGIN, int(y0) - MARGIN]
        mo["origin"] = [float(fo[0]) - mo["crop"][0], float(fo[1]) - mo["crop"][1]]
        meta["model"] = mo
    if args.skin:
        # 벗겨진 거죽 (112번): 본모습과 같은 틀로 잘라 둠. 정면은 본모습 위에, 뒷면은 본모습 아래에 그림 (게임 쪽에서)
        sk_files = {}
        for f in sorted(os.listdir(args.skin)):
            if not f.lower().endswith(".png"):
                continue
            v = next((vv for k, vv in VIEWS.items() if k in unicodedata.normalize("NFC", f)), None)
            if v:
                name = "%s_거죽_%s.png" % (tag, inv_v[v])
                # 거죽은 발 옆으로 넓게 퍼져 있어 몸 그림 틀에 넣으면 틀이 쓸데없이 넓어짐 → 따로 자르고 몸 그림 틀 기준 자리(pos)만 적어 둠
                la = load_layer(os.path.join(args.skin, f))
                sy_, sx_ = np.where(la[:, :, 3] > 0)
                bx0, bx1, by0, by1 = int(sx_.min()), int(sx_.max()), int(sy_.min()), int(sy_.max())
                Image.fromarray(la[by0:by1 + 1, bx0:bx1 + 1]).save(os.path.join(out_dir, name), optimize=True)
                sk_files[v] = {"file": name, "pos": [bx0 - int(x0) + MARGIN, by0 - int(y0) + MARGIN], "size": [bx1 - bx0 + 1, by1 - by0 + 1]}
                if args.keep_source:
                    os.makedirs(os.path.join(args.keep_source, tag + "_거죽"), exist_ok=True)
                    _copy(os.path.join(args.skin, f), os.path.join(args.keep_source, tag + "_거죽", f))
        if len(sk_files) < 2:
            sys.exit("거죽 폴더에 정면·후면 PNG 두 장이 있어야 합니다")
        meta["skin"] = sk_files
    if args.alien:
        # 본모습 한 벌 (112번): 사람 그림·거죽과 같은 틀로 잘라야 바꿔 끼워도 자리가 안 움직임
        alien_tag = tag + "_외계인"
        alien_out = os.path.join(root, "assets", "characters_special", alien_tag)
        cmd = [sys.executable, os.path.abspath(__file__), args.alien, "--id", args.id, "--name", args.name,
               "--sex", args.sex, "--age", str(args.age), "--tag", alien_tag, "--out", alien_out,
               "--frame-with", os.path.dirname(srcs[("body", "front")])]
        if args.keep_source:
            cmd += ["--keep-source", os.path.join(args.keep_source, tag + "_외계인")]
        import tempfile
        lf = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8")
        json.dump(lms, lf)
        lf.close()
        cmd += ["--landmarks-from", lf.name]
        import subprocess
        pr = subprocess.run(cmd, capture_output=True, text=True)
        if pr.returncode != 0 or "OK " not in pr.stdout:
            sys.exit("본모습 그림 처리 실패: " + (pr.stdout + pr.stderr).strip()[-600:])
        meta["alien"] = alien_tag
        print("  본모습 세트:", alien_tag)
    json.dump(meta, open(os.path.join(out_dir, "character.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    # 게임이 읽는 캐릭터 목록
    chars_dir = os.path.dirname(os.path.abspath(out_dir))
    tags = [] if os.path.basename(chars_dir) != "characters" else sorted(d for d in os.listdir(chars_dir) if os.path.exists(os.path.join(chars_dir, d, "character.json")))
    if tags:      # 특별 세트(characters_special)는 목록에 안 넣음
        json.dump({"characters": tags}, open(os.path.join(chars_dir, "index.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    if args.debug:
        debug_png(imgs, lms, placed, args.debug)
    rep = getattr(ACC.build_all, "report", [])
    json.dump({"placed": rep, "skipped": getattr(ACC.build_all, "skipped", []), "stats": getattr(ACC.build_all, "stats", {})},
              open(os.path.join(out_dir, "fit_report.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    for r in getattr(ACC.build_all, "skipped", []):
        print("  - 비움:", r["key"], r["note"])
    for r in rep:
        if r["warn"]:
            print("  ! 확인 필요:", r["key"], "몸 밖 %.0f%%" % (r["off_body"] * 100), r["note"])
    if args.review:
        import subprocess
        subprocess.call([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "fit_review.py"), out_dir, args.review])
    print("OK", out_dir, meta["size"], "키", height_range, "bmi", meta["bmi"], "tone", meta["tone"], "accessories", len(placed))


if __name__ == "__main__":
    main()
