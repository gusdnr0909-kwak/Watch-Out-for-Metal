#!/usr/bin/env python3
"""캐릭터 그림 세트 준비 도구.

사용자가 주는 캐릭터 그림 6장(신체·검사복·일상복 × 정면·후면)을 게임이 바로 쓰는 형태로 정리합니다.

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


def classify(path):
    base = unicodedata.normalize("NFC", os.path.basename(path))
    o = next((v for k, v in OUTFITS.items() if k in base), None)
    v = next((vv for k, vv in VIEWS.items() if k in base), None)
    return o, v


def load_clean(path):
    """알파를 0/255 로 정리하고 가장 큰 덩어리만 남깁니다 (가장자리 잡티 제거)."""
    a = np.array(Image.open(path).convert("RGBA"))
    m = a[:, :, 3] >= 128
    lab, k = ndimage.label(m)
    if k > 1:
        sizes = ndimage.sum(m, lab, range(1, k + 1))
        m = lab == (int(np.argmax(sizes)) + 1)
    m = ndimage.binary_fill_holes(m) & (a[:, :, 3] >= 128) | m
    a[:, :, 3] = np.where(m, 255, 0)
    a[~m, :3] = 0
    return a


# ---------------------------------------------------------------- 색 판별

def lum(a):
    return a[:, :, :3].astype(int).sum(axis=2) / 3.0


def skin_mask(a):
    """밝은 살색 + 그늘진 살색."""
    rgb = a[:, :, :3].astype(int)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    sk = (r > 170) & (r - b > 35) & (r >= g) & (g >= b - 5) & (g > 110)
    return sk & (a[:, :, 3] > 0)


def dark_mask(a):
    return (lum(a) < 95) & (a[:, :, 3] > 0)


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


def detect(a, view):
    """신체 그림 한 장에서 기준점을 찾습니다. 좌우는 화면 기준(sl/sr)으로 찾은 뒤 캐릭터 기준(l/r)으로 바꿉니다."""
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
    face_l, face_r = prof[y_cheek][1] if view == "front" else (int(cx - h * 0.05), int(cx + h * 0.05))
    face_w = face_r - face_l
    face_cx = (face_l + face_r) / 2
    eye_y = int(chin_y - face_w * 0.62)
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
        c = [f for f in feats if abs(f["x"] - face_cx) < face_w * 0.14 and f["y"] > eye_y + (chin_y - eye_y) * 0.45]
        if c:
            f = max(c, key=lambda f: f["area"])
            mouth = [f["x"], f["y"], (f["x1"] - f["x0"]) / 2.0 + 1]
        # 눈썹: 화면 오른쪽 눈 바로 위의 가로로 긴 덩어리
        c = [f for f in feats if abs(f["x"] - eye_xr) < eye_w * 0.8 and f["y1"] < eye_y - eye_h * 0.3
             and f["y"] > eye_y - eye_h * 2.2 and (f["x1"] - f["x0"]) > (f["y1"] - f["y0"]) * 1.5]
        if c:
            brow_feat = max(c, key=lambda f: f["area"])
    mouth_x, mouth_y, mouth_w = mouth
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
        if view == "back":
            ya, yb = int(top + head_h * 0.5), int(chin_y)
        reg = sk[ya:yb].copy()
        if view == "back":
            reg[:, int(neck_x - neck_w * 0.6):int(neck_x + neck_w * 0.6)] = False
        reg[:, :max(0, int(cx - h * 0.13))] = False
        reg[:, int(cx + h * 0.13):] = False
        if side == "l":
            reg[:, int(cx):] = False
        else:
            reg[:, :int(cx)] = False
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
    L["chin"] = [neck_x, chin_y]
    L["ear_sl"] = [el[0] + inset, el[1] + (el[2] - el[1]) * 0.8]
    L["ear_sr"] = [er[0] - inset, er[1] + (er[2] - er[1]) * 0.8]
    L["ear_back_sl"] = [el[0] + inset * 0.5, el[1] + (el[2] - el[1]) * 0.15]
    L["ear_back_sr"] = [er[0] - inset * 0.5, er[1] + (er[2] - er[1]) * 0.15]
    L["neck"] = [neck_x, neck_base]
    L["neck_mid"] = [neck_x, neck_y]
    L["neck_w"] = [neck_w, 0]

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
    cell = h / 277.0                 # 그림 도트 한 칸 (대략)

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
        while 0 <= x < W and row_m[x] and not row_d[x] and n < h * 0.075:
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

    # ---- 몸통
    crotch = top + h * 0.535
    L["chest"] = [cx, sh_y + (crotch - sh_y) * 0.17]
    L["back_upper"] = [cx, sh_y + (crotch - sh_y) * 0.2]
    L["spine"] = [cx, sh_y + (crotch - sh_y) * 0.62]
    navel = [cx, sh_y + (crotch - sh_y) * 0.68]
    if view == "front":
        y0, y1 = int(sh_y + (crotch - sh_y) * 0.5), int(sh_y + (crotch - sh_y) * 0.85)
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


# ---------------------------------------------------------------- 옷이 가린 곳

def cover_mask(outfit, body, neck_y):
    """옷이 몸을 가린 픽셀. 살색이 아니고, 턱 아래이며, 신체 그림과 색이 다른 곳."""
    al = outfit[:, :, 3] > 0
    diff = np.abs(outfit[:, :, :3].astype(int) - body[:, :, :3].astype(int)).sum(axis=2) > 60
    cov = al & ~skin_mask(outfit) & (diff | (body[:, :, 3] == 0))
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
    ap.add_argument("--debug", default=None)
    ap.add_argument("--review", default=None, help="액세서리 맞춤 점검표(확대 컷 모음) PNG 를 여기에 저장")
    args = ap.parse_args()
    files = []
    for i in args.inputs:
        if os.path.isdir(i):
            files += [os.path.join(i, f) for f in sorted(os.listdir(i)) if f.lower().endswith(".png")]
        else:
            files.append(i)
    imgs, srcs = {}, {}
    for f in files:
        o, v = classify(f)
        if o and v:
            imgs[(o, v)] = load_clean(f)
            srcs[(o, v)] = f
    need = [(o, v) for o in OUTFITS.values() for v in VIEWS.values()]
    miss = [k for k in need if k not in imgs]
    if miss:
        sys.exit("빠진 그림: %s" % miss)

    # 공통 틀로 자르기
    x0 = min(np.where(a[:, :, 3] > 0)[1].min() for a in imgs.values())
    x1 = max(np.where(a[:, :, 3] > 0)[1].max() for a in imgs.values())
    y0 = min(np.where(a[:, :, 3] > 0)[0].min() for a in imgs.values())
    y1 = max(np.where(a[:, :, 3] > 0)[0].max() for a in imgs.values())
    for k in imgs:
        a = imgs[k]
        ih, iw = a.shape[:2]
        pad = np.zeros((y1 - y0 + 1 + MARGIN * 2, x1 - x0 + 1 + MARGIN * 2, 4), dtype=np.uint8)
        pad[MARGIN:MARGIN + y1 - y0 + 1, MARGIN:MARGIN + x1 - x0 + 1] = a[y0:y1 + 1, x0:x1 + 1]
        imgs[k] = pad

    tag = "%s_%s_%d" % (args.id, args.name, args.age)
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    out_dir = args.out or os.path.join(root, "assets", "characters", tag)
    os.makedirs(out_dir, exist_ok=True)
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
                shutil.copyfile(srcs[(o, v)], dst)

    lms = {v: detect(imgs[("body", v)], v) for v in VIEWS.values()}
    ov_path = os.path.join(out_dir, "landmarks_override.json")
    acc_ov = {}
    if os.path.exists(ov_path):
        ov = json.load(open(ov_path, encoding="utf-8"))
        for v in ov:
            if v in lms:
                lms[v].update(ov[v])
        # "accessories": {"glasses@face@front": [dx, dy]} = 그 액세서리만 그림 픽셀 단위로 더 밀기
        acc_ov = ov.get("accessories", {})
    h = lms["front"]["foot_bottom"][1] - lms["front"]["top"][1]
    art_px = float(lms["front"].get("art_px", [h / 277.0])[0])

    # 옷이 가린 곳
    covers = {}
    for (o, v), a in imgs.items():
        if o == "body":
            continue
        cov = cover_mask(a, imgs[("body", v)], lms[v]["chin"][1])
        covers[(o, v)] = cov
        Image.fromarray(np.where(cov, 255, 0).astype(np.uint8)).save(os.path.join(out_dir, fname(o, v).replace(".png", "_cover.png")), optimize=True)

    placed = ACC.build_all(out_dir, lms, art_px, imgs, covers, acc_ov)
    meta = {
        "id": args.id, "name": args.name, "sex": args.sex, "age": args.age, "tag": tag,
        "size": [int(imgs[("body", "front")].shape[1]), int(imgs[("body", "front")].shape[0])],
        "art_px": round(art_px, 2),
        "files": {o + "_" + v: fname(o, v) for (o, v) in imgs},
        "landmarks": lms,
        "accessories": [{k: v for k, v in acc.items() if k not in ("img", "demo")} for acc in placed],
    }
    json.dump(meta, open(os.path.join(out_dir, "character.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    # 게임이 읽는 캐릭터 목록
    chars_dir = os.path.dirname(os.path.abspath(out_dir))
    tags = sorted(d for d in os.listdir(chars_dir) if os.path.exists(os.path.join(chars_dir, d, "character.json")))
    json.dump({"characters": tags}, open(os.path.join(chars_dir, "index.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    if args.debug:
        debug_png(imgs, lms, placed, args.debug)
    rep = getattr(ACC.build_all, "report", [])
    json.dump(rep, open(os.path.join(out_dir, "fit_report.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    for r in rep:
        if r["warn"]:
            print("  ! 확인 필요:", r["key"], "몸 밖 %.0f%%" % (r["off_body"] * 100), r["note"])
    if args.review:
        import subprocess
        subprocess.call([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "fit_review.py"), out_dir, args.review])
    print("OK", out_dir, meta["size"], "art_px", meta["art_px"], "accessories", len(placed))


if __name__ == "__main__":
    main()
