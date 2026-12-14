#!/usr/bin/env python3
"""115번 집주인: 로우 폴리 3D 모델을 코드로 빚어 .glb 로 저장합니다.

  python3 tools/make_landlord.py                    # assets/characters/115_집주인_39/model.glb 와 model_depth.json 을 다시 만듦
  python3 tools/make_landlord.py --preview out.png  # 받은 그림 틀(941x1672)에 앞·옆·뒤를 그려 확인
  python3 tools/make_landlord.py --check            # 맨몸이 옷을 뚫고 나오는 곳이 없는지
  python3 tools/make_landlord.py --apply            # 모델 + 게임 그림 6장(tools/bake_poly.gd) + 액세서리 맞춤까지 한 번에

사용자가 준 그림 12장(신체·검사복·일상복 × 정면·우향·후면·좌향)을 보고 치수를 옮겼습니다.
좌표는 그 그림의 픽셀 그대로: 가로 가운데 x=469 가 X=0, 발바닥 y=1624 가 Y=0, 옆모습 x=470 이 Z=0.

.glb 안의 덩어리 (게임이 옷에 따라 켜고 끔):
  head   머리·눈·코·입          (언제나)
  nude   맨몸 + 속옷            (언제나. 옷 속에 그대로 들어 있어 돋보기로 검사복을 걷으면 보임)
  gown   검사복                 (환복 뒤)
  street 일상복                 (환복 전)
"""
import argparse
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from poly_kit import (Mesh, _hash3, box, decal_line, decal_poly, depth_cells, drape, icosphere, loft, ray_hit, render,  # noqa: E402
                      rgb, ring, wobble, write_glb, z_surface)

TAG = "115_집주인_39"
FRAME = (941, 1672)          # 받은 그림의 틀
DEPTH_CELL = 10              # 깊이 표 한 칸 (px)
DEPTH_STEP = 2.0             # 깊이 표 값 1 = 몇 px
CX, FOOT = 469.0, 1624.0     # 그 틀에서 모델 원점(가로 가운데, 발바닥)이 놓이는 픽셀


def Y(yi):
    """그림의 y 픽셀 -> 모델 높이."""
    return FOOT - yi


def X(xi):
    return xi - CX


# ---------------------------------------------------------------- 색

SKIN = rgb(250, 198, 147)
BOXER = rgb(78, 71, 76)
BOXER_BAND = rgb(62, 56, 61)
EYE = rgb(22, 18, 16)
EYE_HI = rgb(250, 250, 250)
NOSE = rgb(244, 124, 100)
MOUTH = rgb(50, 34, 24)
TOE_LINE = rgb(196, 140, 98)

HEAD_C = np.array([1.5, Y(304.0), -4.0])
HEAD_R = 208.0


# ---------------------------------------------------------------- 머리

def _on_head(head_tris, x, y, lift):
    """머리 앞면의 (x, y) (머리 중심 기준 px) 자리를 실제 각진 면 위로 옮기고 lift 만큼 띄움."""
    z = math.sqrt(max(1.0, HEAD_R * HEAD_R - x * x - y * y))
    d = np.array([x, y, z])
    d = d / np.linalg.norm(d)
    t = ray_hit(HEAD_C, d, head_tris)
    if t is None:
        t = HEAD_R
    return HEAD_C + d * (t + lift)


def _patch(head_tris, cx, cy, a, b, col, lift, seg=14, rings_n=3, tilt=0.0):
    """머리 면에 달라붙은 타원 조각 (눈·눈빛)."""
    m = Mesh()
    ct, st = math.cos(tilt), math.sin(tilt)

    def at(k, f):
        ang = 2.0 * math.pi * k / seg
        ex, ey = a * f * math.cos(ang), b * f * math.sin(ang)
        return _on_head(head_tris, cx + ex * ct - ey * st, cy + ex * st + ey * ct, lift)
    cen = _on_head(head_tris, cx, cy, lift)
    for r in range(rings_n):
        f0, f1 = r / rings_n, (r + 1) / rings_n
        for k in range(seg):
            if r == 0:
                m.tri(cen, at(k, f1), at(k + 1, f1), col)
            else:
                m.tri(at(k, f0), at(k, f1), at(k + 1, f1), col)
                m.tri(at(k, f0), at(k + 1, f1), at(k + 1, f0), col)
    m.outward(HEAD_C)
    return m


def _stroke(head_tris, pts, widths, col, lift):
    """머리 면을 따라가는 띠 (입)."""
    m = Mesh()
    left, right = [], []
    for i, (x, y) in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        d = np.array([b[0] - a[0], b[1] - a[1]])
        d = d / max(1e-6, np.linalg.norm(d))
        nx, ny = -d[1], d[0]
        w = widths[i]
        left.append(_on_head(head_tris, x + nx * w, y + ny * w, lift))
        right.append(_on_head(head_tris, x - nx * w, y - ny * w, lift))
    for i in range(len(pts) - 1):
        m.tri(left[i], right[i], right[i + 1], col)
        m.tri(left[i], right[i + 1], left[i + 1], col)
    m.outward(HEAD_C)
    return m


def build_head():
    skull = icosphere(2, HEAD_R, HEAD_C, SKIN, scale=(1.0, 1.0, 0.985))
    wobble(skull, 7.0)
    tris, _ = skull.arrays()
    m = Mesh().add(skull)
    hx, hy = HEAD_C[0] + CX, FOOT - HEAD_C[1]      # 머리 중심의 그림 픽셀

    def rel(xi, yi):
        return xi - hx, hy - yi
    # 눈: 세로로 긴 검은 타원 + 위쪽의 흰 눈빛
    for ex in (434.0, 507.0):
        x, y = rel(ex, 311.5)
        m.add(_patch(tris, x, y, 15.5, 32.0, EYE, 2.6))
        m.add(_patch(tris, x - 0.5, y + 14.0, 4.8, 10.5, EYE_HI, 4.4, seg=10, rings_n=2))
    # 입: 오른쪽이 살짝 올라간 미소 + 입꼬리
    pts = [rel(*q) for q in ((455, 407), (463, 410.5), (473, 412.5), (484, 412.5), (495, 410), (505, 405), (513, 398.5))]
    m.add(_stroke(tris, pts, [1.6, 2.6, 3.0, 3.0, 2.8, 2.6, 2.0], MOUTH, 2.4))
    tick = [rel(*q) for q in ((509.5, 391.5), (512, 395.5), (516.5, 401))]
    m.add(_stroke(tris, tick, [1.6, 2.4, 1.6], MOUTH, 2.4))
    # 코: 작고 빨간 공
    nx, ny = rel(471.0, 365.0)
    nose_c = _on_head(tris, nx, ny, 4.0)
    nose = icosphere(2, 22.0, nose_c, NOSE)
    wobble(nose, 0.8)
    m.add(nose)
    return m


# ---------------------------------------------------------------- 맨몸

def _torso_rings():
    # (그림 y, 가로 반지름, 뒤 z, 앞 z)
    spec = [
        (500, 70, -62, 50), (530, 82, -74, 62), (543, 140, -86, 80), (572, 174, -100, 104), (608, 178, -114, 132), (664, 156, -108, 158),
        (716, 138, -92, 146), (752, 132, -85, 158), (806, 137, -91, 181), (842, 144, -99, 190), (893, 151, -92, 178),
        (950, 162, -106, 166), (1000, 171, -118, 164), (1050, 173, -100, 154), (1086, 150, -78, 128),
    ]
    return spec


def build_nude():
    m = Mesh()
    # 몸통 (목부터 속옷 아래까지). 허리띠선 아래는 속옷 색
    spec = _torso_rings()
    rs = [ring(Y(y), 0.0, rx, zb, zf, n=10, sq=2.5) for (y, rx, zb, zf) in spec]
    cols = []
    for i in range(len(spec) - 1):
        top = spec[i][0]
        cols.append(BOXER_BAND if top == 893 else (BOXER if top > 893 else SKIN))
    # 허리 밴드: 속옷이 시작하는 고리 바로 아래에 얇은 띠
    band_at = [i for i, s in enumerate(spec) if s[0] == 893][0]
    y0, rx0, zb0, zf0 = spec[band_at]
    y1, rx1, zb1, zf1 = spec[band_at + 1]
    k = 22.0 / (y1 - y0)
    mid = ring(Y(y0 + 22), 0.0, rx0 + (rx1 - rx0) * k, zb0 + (zb1 - zb0) * k, zf0 + (zf1 - zf0) * k, n=10, sq=2.5)
    rs.insert(band_at + 1, mid)
    cols.insert(band_at + 1, BOXER)
    torso = loft(rs, SKIN, cols=cols)
    m.add(torso)
    # 다리·발·팔·주먹은 왼쪽(그림 왼쪽)을 만들고 뒤집어 붙임
    side = Mesh()
    leg_spec = [
        (1040, 381, 84, -96, 148, BOXER), (1092, 381, 87, -80, 136, BOXER), (1093, 381, 82, -72, 130, SKIN), (1112, 380, 81, -67, 126, SKIN),
        (1172, 379, 74, -58, 118, SKIN), (1232, 379, 62, -46, 104, SKIN), (1258, 376, 59, -49, 95, SKIN),
        (1292, 373, 69, -64, 90, SKIN), (1322, 371, 78, -77, 92, SKIN), (1382, 373, 69, -64, 88, SKIN),
        (1442, 373, 56, -54, 76, SKIN), (1502, 375, 50, -46, 70, SKIN), (1560, 373, 52, -50, 74, SKIN),
    ]
    lr = [ring(Y(y), X(cx), rx, zb, zf, n=8, sq=2.4) for (y, cx, rx, zb, zf, _c) in leg_spec]
    side.add(loft(lr, SKIN, cols=[leg_spec[i][5] for i in range(len(leg_spec) - 1)]))
    side.add(_foot())
    arm_spec = [
        (566, 312, 30, -40, 46), (590, 297, 53, -60, 68), (630, 288, 57, -64, 74), (668, 274, 55, -60, 70), (748, 272, 53, -56, 68),
        (808, 255, 60, -48, 70), (868, 250, 52, -34, 70), (930, 240.5, 40, -22, 66), (962, 238, 40, -22, 66),
    ]
    ar = [ring(Y(y), X(cx), rx, zb, zf, n=8, sq=2.3) for (y, cx, rx, zb, zf) in arm_spec]
    side.add(loft(ar, SKIN))
    fist_spec = [(952, 239, 40, -24, 68, 2.6), (984, 240, 58, -32, 96, 3.2), (1046, 240, 60, -32, 98, 3.4), (1084, 242, 51, -24, 88, 3.0), (1106, 244, 34, -8, 66, 2.6)]
    fr = [ring(Y(y), X(cx), rx, zb, zf, n=8, sq=sq) for (y, cx, rx, zb, zf, sq) in fist_spec]
    side.add(loft(fr, SKIN))
    m.add(side)
    m.add(side.mirrored())
    wobble(m, 1.6)
    toes = _toes()
    m.add(toes)
    m.add(toes.mirrored())
    return m


def _foot():
    """왼발: 뒤꿈치에서 발가락까지 앞으로 뻗은 덩어리 + 발가락 다섯."""
    m = Mesh()
    cx = X(364.0)
    # 단면 (z, 가로 반지름, 발등 높이): 옆으로 누운 통
    spec = [(-74, 36, 34), (-64, 48, 56), (-36, 54, 76), (10, 58, 88), (70, 66, 74), (128, 74, 52), (160, 76, 34)]
    rs = []
    for (z, rx, top) in spec:
        pts = []
        for (fx, fy) in ((-1, 0), (-1, 0.6), (-0.72, 1), (0.72, 1), (1, 0.6), (1, 0)):
            pts.append([cx + fx * rx, fy * top, z])
        rs.append(np.array(pts))
    m.add(loft(rs, SKIN))
    return m


def _toes():
    """왼발 발가락 다섯 (작은 덩어리라 꼭짓점을 흩지 않음)."""
    m = Mesh()
    cx = X(364.0)
    w = 152.0 / 5.0
    for i in range(5):
        x0 = cx - 76.0 + i * w
        h = 41.0 - abs(i - 1.5) * 2.0
        toe = box((x0 + 0.8, 0.0, 140.0), (x0 + w - 0.8, h, 179.0 - abs(i - 1.2) * 2.5), SKIN, bevel=8.0, flat_bottom=True)
        m.add(toe)
    return m


# ---------------------------------------------------------------- 옷 공통

def _torso_at(yi):
    """맨몸 몸통의 그 높이 치수 (가로 반지름, 뒤 z, 앞 z). 옷이 몸보다 작아지지 않게 하는 데 씀."""
    spec = _torso_rings()
    if yi <= spec[0][0]:
        return spec[0][1:]
    for a, b in zip(spec, spec[1:]):
        if a[0] <= yi <= b[0]:
            f = (yi - a[0]) / float(b[0] - a[0])
            return tuple(a[i] + (b[i] - a[i]) * f for i in (1, 2, 3))
    return spec[-1][1:]


def _shell_ring(yi, rx, zb, zf, pad=5.0, n=10, sq=2.5):
    """몸통을 감싸는 옷의 단면: 받은 그림 치수를 쓰되 맨몸보다는 항상 pad 만큼 큼."""
    brx, bzb, bzf = _torso_at(yi)
    return ring(Y(yi), 0.0, max(rx, brx + pad), min(zb, bzb - pad), max(zf, bzf + pad), n=n, sq=sq)


def _shell_loft(spec, col, pad=7.0, bands=None, **kw):
    """몸통 옷 한 벌: spec = [(그림 y, 가로 반지름, 뒤 z, 앞 z)]. bands = {시작 y: 색} 은 그 고리부터 다음 고리까지의 띠 색.
    고리 사이는 곧게 이어지므로 몸이 불룩한 높이(가슴·배·엉덩이)에는 고리를 하나 둬야 몸이 옷을 뚫지 않음 (--check 로 확인)."""
    rs = [_shell_ring(*q, pad=pad, **kw) for q in spec]
    cols = [(bands or {}).get(q[0], col) for q in spec[:-1]]
    return loft(rs, col, cols=cols)


def _folds(mesh, dark, share=0.26, only=None):
    """옷 주름 느낌: 면 몇 개를 조금 어두운 색으로 (자리로 정해져 언제나 같은 무늬)."""
    def pick(cen, col):
        if only is not None and not np.allclose(col, only):
            return None
        return dark if (_hash3(cen * 0.37)[0] * 0.5 + 0.5) < share else None
    return mesh.recolor(pick)


def P2(xi, yi):
    """그림 픽셀 -> 모델의 (X, Y)."""
    return (X(xi), Y(yi))


def slab(tris, poly, col, thick, front=True, base=0.6, side=None, step=22.0):
    """겉면 위에 얹은 도톰한 조각 (옷깃·버클 같은 것). poly 는 볼록한 2D 다각형(모델 좌표), thick 는 두께."""
    m = decal_poly(tris, poly, col, front, base + thick, step)
    side = col if side is None else side
    poly = [np.array(q, float) for q in poly]
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        k = max(1, int(math.ceil(np.linalg.norm(b - a) / step)))
        pts = [a + (b - a) * (j / k) for j in range(k + 1)]
        lo = drape(tris, pts, front, base - 2.0)
        hi = drape(tris, pts, front, base + thick)
        cen = np.array([sum(q[0] for q in poly) / len(poly), sum(q[1] for q in poly) / len(poly), 0.0])
        for j in range(k):
            wall = Mesh()
            wall.tri(lo[j], lo[j + 1], hi[j + 1], side)
            wall.tri(lo[j], hi[j + 1], hi[j], side)
            c3 = cen.copy()
            c3[2] = (lo[j][2] + hi[j][2]) * 0.5
            wall.outward(c3)
            m.add(wall)
    return m


def _rect(x0, y0, x1, y1):
    """그림 픽셀 네모 -> 모델 좌표 다각형."""
    return [P2(x0, y0), P2(x1, y0), P2(x1, y1), P2(x0, y1)]


def _foot_shape(cx, spec, col, y0=0.0):
    rs = []
    for (z, rx, top) in spec:
        pts = []
        for (fx, fy) in ((-1, 0), (-1, 0.6), (-0.72, 1), (0.72, 1), (1, 0.6), (1, 0)):
            pts.append([cx + fx * rx, y0 + fy * (top - y0), z])
        rs.append(np.array(pts))
    return loft(rs, col)


# ---------------------------------------------------------------- 검사복

GOWN = rgb(180, 207, 204)
GOWN_FOLD = rgb(156, 187, 185)
GOWN_LIGHT = rgb(190, 214, 211)
GOWN_TRIM = rgb(98, 136, 136)


def build_gown():
    m = Mesh()
    spec = [
        (508, 96, -88, 74), (521, 100, -90, 78), (546, 152, -98, 96), (574, 184, -108, 118), (610, 187, -120, 142),
        (666, 170, -114, 166), (752, 150, -98, 172), (842, 148, -100, 192), (940, 168, -112, 186), (1000, 180, -124, 186),
        (1050, 184, -124, 188), (1120, 188, -124, 190), (1300, 197, -128, 192), (1436, 202, -130, 194), (1443, 202, -130, 194),
        (1480, 204, -131, 195), (1488, 204, -131, 195),
    ]
    shell = _shell_loft(spec, GOWN, bands={508: GOWN_TRIM, 1436: GOWN_TRIM, 1480: GOWN_TRIM})
    side = Mesh()
    sl = [(548, 316, 40, -66, 72), (586, 294, 68, -78, 88), (640, 281, 76, -84, 94), (700, 268, 82, -86, 96), (767, 261, 84, -86, 96),
          (768, 260, 89, -91, 101), (806, 260, 88, -90, 100), (813, 260, 87, -89, 99)]
    sr = [ring(Y(y), X(cx), rx, zb, zf, n=8, sq=2.3) for (y, cx, rx, zb, zf) in sl]
    sc = [GOWN] * (len(sl) - 1)
    sc[-2] = GOWN_LIGHT
    sc[-1] = GOWN_TRIM
    side.add(loft(sr, GOWN, cols=sc))
    shell.add(side).add(side.mirrored())
    wobble(shell, 2.2)
    _folds(shell, GOWN_FOLD, only=GOWN)
    m.add(shell)
    # 허리끈
    belt = loft([_shell_ring(818, 154, -100, 184, pad=11.0), _shell_ring(824, 155, -101, 185, pad=12.0),
                 _shell_ring(858, 156, -102, 187, pad=12.0), _shell_ring(864, 155, -101, 186, pad=11.0)],
                GOWN_LIGHT, cols=[GOWN_TRIM, GOWN_LIGHT, GOWN_TRIM])
    m.add(belt)
    tris, _ = m.arrays()
    # 앞섶: 살이 보이는 V, 여밈 선, 아랫단까지 내려오는 겹침 선
    m.add(decal_poly(tris, [P2(404, 512), P2(546, 512), P2(473, 590)], SKIN, lift=4.0, step=40.0))
    m.add(decal_line(tris, [P2(396, 510), P2(472, 598), P2(520, 716), P2(566, 818)], 5.0, GOWN_TRIM, lift=5.2, step=40.0))
    m.add(decal_line(tris, [P2(554, 510), P2(476, 594)], 5.0, GOWN_TRIM, lift=4.8, step=40.0))
    m.add(decal_line(tris, [P2(550, 866), P2(553, 1100), P2(556, 1436)], 3.4, GOWN_TRIM, lift=2.6, step=60.0))
    # 리본: 매듭, 고리 둘, 늘어진 끈
    def zf(xi, yi):
        z = z_surface(tris, X(xi), Y(yi), True)
        return 180.0 if z is None else z
    z0 = zf(575, 845)
    bow = Mesh()

    def piece(xa, ya, xb, yb, za, zb_, col, bevel):
        # 조각마다 조금 큰 짙은 판을 뒤에 받쳐서 앞에서 보면 테두리 선이 생김
        bow.add(box((X(xa - 3.5), Y(yb + 3.5), za - 0.5), (X(xb + 3.5), Y(ya - 3.5), zb_ - 4.0), GOWN_TRIM, bevel=bevel))
        bow.add(box((X(xa), Y(yb), za), (X(xb), Y(ya), zb_), col, bevel=bevel))
    for (xa, xb, ya, yb, th) in ((534, 577, 872, 990, 9), (590, 627, 872, 976, 9), (561, 584, 985, 1136, 6)):
        zt = max(zf((xa + xb) * 0.5, ya + 10), zf((xa + xb) * 0.5, yb - 6))
        piece(xa, ya, xb, yb, zt + 0.5, zt + th, GOWN_LIGHT if th > 6 else GOWN, 3.0)
    piece(498, 816, 568, 882, z0 + 1, z0 + 16, GOWN_LIGHT, 9.0)
    piece(588, 820, 646, 880, z0 + 1, z0 + 16, GOWN_LIGHT, 9.0)
    piece(561, 826, 592, 870, z0 + 4, z0 + 24, GOWN, 6.0)
    m.add(bow)
    return m


# ---------------------------------------------------------------- 일상복

VEST = rgb(170, 84, 47)
VEST_D = rgb(152, 72, 40)
SHIRT = rgb(238, 205, 168)
SHIRT_D = rgb(220, 184, 146)
KERCHIEF = rgb(154, 142, 90)
KERCHIEF_D = rgb(136, 126, 78)
BELT = rgb(106, 64, 36)
BUCKLE = rgb(200, 148, 72)
POUCH = rgb(126, 73, 40)
POUCH_FLAP = rgb(148, 86, 46)
PANTS = rgb(88, 60, 44)
PANTS_D = rgb(76, 51, 37)
BOOT = rgb(142, 82, 44)
BOOT_CUFF = rgb(158, 94, 52)
SOLE = rgb(64, 46, 34)
LACE = rgb(118, 58, 32)


def build_street():
    m = Mesh()
    # 조끼 (튜닉)
    spec = [
        (522, 98, -88, 76), (546, 152, -98, 98), (574, 186, -110, 120), (610, 188, -120, 144), (666, 168, -116, 168),
        (752, 150, -100, 176), (842, 150, -104, 194), (900, 156, -100, 186), (960, 172, -128, 180), (1000, 178, -136, 182),
        (1022, 180, -140, 183), (1040, 182, -142, 185),
    ]
    vest = _shell_loft(spec, VEST)
    wobble(vest, 1.6)
    _folds(vest, VEST_D, share=0.2)
    # 바지 엉덩이 (조끼 밑단 아래로 살짝 보이는 곳)
    hips = loft([_shell_ring(1000, 176, -124, 170, pad=4.0), _shell_ring(1050, 178, -108, 160, pad=4.0), _shell_ring(1094, 156, -86, 134, pad=4.0)], PANTS)
    side = Mesh()
    # 소매 (걷어 올린 끝단)
    sl = [(560, 313, 38, -56, 64), (590, 297, 60, -67, 75), (630, 288, 64, -71, 81), (668, 274, 62, -67, 77), (730, 272, 61, -64, 76),
          (731, 271, 71, -73, 87), (800, 262, 73, -71, 89)]
    sc = [SHIRT] * (len(sl) - 1)
    sleeve = loft([ring(Y(y), X(cx), rx, zb, zf, n=8, sq=2.3) for (y, cx, rx, zb, zf) in sl], SHIRT, cols=sc)
    wobble(sleeve, 1.8)
    _folds(sleeve, SHIRT_D, share=0.3)
    side.add(sleeve)
    # 바지
    pl = [(1030, 382, 91, -104, 154), (1100, 382, 90, -86, 142), (1180, 380, 82, -72, 126), (1250, 377, 73, -64, 110),
          (1300, 372, 81, -80, 100), (1342, 371, 84, -83, 100)]
    pants = loft([ring(Y(y), X(cx), rx, zb, zf, n=8, sq=2.4) for (y, cx, rx, zb, zf) in pl], PANTS)
    wobble(pants, 2.0)
    _folds(pants, PANTS_D, share=0.3)
    side.add(pants)
    # 장화: 접힌 목, 통, 발, 밑창
    cuff = loft([ring(Y(y), X(365), rx, zb, zf, n=8, sq=2.4) for (y, rx, zb, zf) in ((1333, 84, -84, 110), (1338, 89, -88, 116), (1416, 88, -87, 114), (1422, 82, -82, 108))], BOOT_CUFF)
    shaft = loft([ring(Y(y), X(cx), rx, zb, zf, n=8, sq=2.4) for (y, cx, rx, zb, zf) in ((1410, 370, 70, -66, 90), (1500, 372, 63, -59, 83), (1566, 368, 65, -63, 87))], BOOT)
    bx = X(363.0)
    foot = _foot_shape(bx, [(-82, 46, 62), (-66, 60, 86), (10, 66, 94), (80, 72, 88), (140, 80, 72), (178, 80, 58), (192, 64, 42)], BOOT, y0=20.0)
    sole = _foot_shape(bx, [(-86, 50, 22), (-68, 64, 22), (10, 70, 22), (80, 76, 22), (140, 84, 22), (180, 84, 22), (196, 66, 22)], SOLE)
    boots = Mesh().add(cuff).add(shaft).add(foot)
    wobble(boots, 1.8)
    side.add(boots).add(sole)
    m.add(vest).add(hips).add(side).add(side.mirrored())
    # 허리띠
    belt = loft([_shell_ring(842, 155, -107, 189, pad=10.0), _shell_ring(900, 161, -105, 189, pad=10.0)], BELT)
    m.add(belt)
    tris, _ = m.arrays()
    # 조끼 앞트임: 속에 받쳐 입은 셔츠와 엇갈린 끈
    m.add(decal_poly(tris, [P2(410, 548), P2(530, 548), P2(470, 704)], SHIRT, lift=2.6, step=40.0))
    m.add(decal_line(tris, [P2(410, 548), P2(470, 706)], 3.0, VEST_D, lift=3.4, step=40.0))
    m.add(decal_line(tris, [P2(530, 548), P2(470, 706)], 3.0, VEST_D, lift=3.4, step=40.0))
    m.add(decal_line(tris, [P2(446, 604), P2(497, 641)], 3.6, LACE, lift=4.2, step=30.0))
    m.add(decal_line(tris, [P2(497, 604), P2(446, 641)], 3.6, LACE, lift=4.8, step=30.0))
    # 밑단 박음선
    m.add(decal_line(tris, [P2(300, 1022), P2(470, 1024), P2(640, 1022)], 1.6, VEST_D, lift=1.4))
    m.add(decal_line(tris, [P2(300, 1022), P2(470, 1024), P2(640, 1022)], 1.6, VEST_D, front=False, lift=1.4))
    # 셔츠 깃
    for sgn in (-1.0, 1.0):
        poly = [(sgn * q[0], q[1]) for q in (P2(349, 517), P2(414, 509), P2(404, 580), P2(362, 562))]
        if sgn > 0:
            poly = poly[::-1]
        m.add(slab(tris, poly, SHIRT, 6.0, side=SHIRT_D, base=2.5, step=80.0))
    # 목수건: 목을 두른 띠 + 앞뒤로 늘어진 세모
    scarf = loft([_shell_ring(498, 100, -92, 80, pad=14.0), _shell_ring(516, 112, -100, 92, pad=20.0), _shell_ring(540, 108, -96, 88, pad=14.0)], KERCHIEF)
    wobble(scarf, 1.5)
    m.add(scarf)
    m.add(slab(tris, [P2(392, 524), P2(554, 524), P2(473, 606)], KERCHIEF, 6.0, side=KERCHIEF_D, base=8.5, step=90.0))
    m.add(slab(tris, [P2(352, 528), P2(588, 528), P2(470, 616)], KERCHIEF, 6.0, front=False, side=KERCHIEF_D, base=3.0, step=120.0))
        # 버클: 놋쇠 틀 + 가로 핀 + 띠 구멍
    for (x0, y0, x1, y1) in ((435, 833, 538, 851), (435, 895, 538, 913), (435, 851, 453, 895), (520, 851, 538, 895)):
        m.add(slab(tris, _rect(x0, y0, x1, y1), BUCKLE, 8.0, step=30.0))
    m.add(slab(tris, _rect(449, 867, 480, 879), BUCKLE, 11.0, step=30.0))
    m.add(decal_poly(tris, _rect(409, 868, 417, 876), rgb(60, 36, 20), lift=1.2))
    # 허리 주머니: 캐릭터의 오른쪽 골반 (정면에서 보면 왼쪽)
    zs = z_surface(tris, X(352), Y(950), True) or 150.0
    pouch = box((X(296), Y(1026), zs - 70.0), (X(410), Y(884), zs + 30.0), POUCH, bevel=10.0)
    wobble(pouch, 1.2)
    m.add(pouch)
    pt, _ = pouch.arrays()
    m.add(slab(pt, [P2(297, 892), P2(409, 892), P2(409, 936), P2(358, 972), P2(297, 942)], POUCH_FLAP, 6.0, step=60.0))
    stud = icosphere(1, 8.5, (X(331), Y(940), zs + 30.0 + 8.0), BUCKLE)
    m.add(stud)
    return m


# ---------------------------------------------------------------- 묶기

def build():
    parts = {"head": build_head(), "nude": build_nude(), "gown": build_gown(), "street": build_street()}
    # 울퉁불퉁하게 흔든 뒤에도 발바닥은 바닥(Y=0)에 딱 붙게
    for m in parts.values():
        for t in m.t:
            np.maximum(t[:, 1], 0.0, out=t[:, 1])
    return parts


OUTFIT_PARTS = {"body": ["head", "nude"], "gown": ["head", "nude", "gown"], "street": ["head", "nude", "street"]}


def preview(parts, path, outfit="body"):
    from PIL import Image
    ms = [parts[k] for k in OUTFIT_PARTS[outfit]]
    views = [0.0, math.pi * 0.5, math.pi, -math.pi * 0.5]
    sheet = Image.new("RGB", (FRAME[0] * 4, FRAME[1]), (90, 110, 120))
    for i, yaw in enumerate(views):
        # 옆모습은 받은 그림처럼 x=470 에 Z=0 이 오게
        im = Image.fromarray(render(ms, FRAME, (CX if i % 2 == 0 else 470.0, FOOT), yaw=yaw))
        sheet.paste(im, (FRAME[0] * i, 0), im)
    sheet.save(path)


def check(parts):
    """옷을 입었을 때 맨몸이 옷을 뚫고 나오는 곳이 없는지 (몸통·다리 가운데 쪽만. 팔뚝·주먹·발은 원래 밖에 있음)."""
    nude, _ = parts["nude"].arrays()
    bad = 0
    for name in ("gown", "street"):
        shell, _ = parts[name].arrays()
        worst = {}
        for xi in range(325, 615, 8):
            for yi in range(530, 1600, 8):
                for front in (True, False):
                    zs = z_surface(shell, X(xi), Y(yi), front)
                    zn = z_surface(nude, X(xi), Y(yi), front)
                    if zs is None or zn is None:
                        continue
                    over = (zn - zs) if front else (zs - zn)
                    if over > -1.0:
                        key = (yi // 40 * 40, front)
                        worst[key] = max(worst.get(key, -9.0), over)
        for (yy, front), over in sorted(worst.items()):
            bad += 1
            print("  ! %s y %d~%d %s: 맨몸이 %.1f px 나옴" % (name, yy, yy + 40, "앞" if front else "뒤", over + 1.0))
    print("옷 뚫림 %d 곳" % bad)
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "characters", TAG, "model.glb"))
    ap.add_argument("--preview", default=None)
    ap.add_argument("--outfit", default="body")
    ap.add_argument("--check", action="store_true", help="맨몸이 옷을 뚫고 나오는 곳 찾기")
    ap.add_argument("--apply", action="store_true", help="모델을 다시 만든 뒤 게임 그림 6장까지 다시 굽고 액세서리를 맞춤 (godot, xvfb-run 필요)")
    args = ap.parse_args()
    parts = build()
    if args.check:
        sys.exit(1 if check(parts) else 0)
    if args.preview:
        preview(parts, args.preview, args.outfit)
        return
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    write_glb(args.out, {k: v for k, v in parts.items() if v.t})
    # 겉면 깊이 표: 게임이 액세서리를 몸의 굴곡에 맞춰 얹는 데 씀 (돌릴 때 물건이 몸에 붙어 같이 돎)
    import base64
    import json
    maps = {}
    for outfit, names in OUTFIT_PARTS.items():
        for view, yaw in (("front", 0.0), ("back", math.pi)):
            v, cw, ch = depth_cells([parts[n] for n in names], FRAME, (CX, FOOT), yaw, DEPTH_CELL, DEPTH_STEP)
            maps["%s_%s" % (outfit, view)] = base64.b64encode(v.tobytes()).decode("ascii")
    dpath = os.path.join(os.path.dirname(args.out), "model_depth.json")
    json.dump({"cell": DEPTH_CELL, "step": DEPTH_STEP, "w": cw, "h": ch, "frame": list(FRAME), "origin": [CX, FOOT], "maps": maps},
              open(dpath, "w", encoding="utf-8"))
    print("OK", os.path.normpath(args.out), {k: len(v.t) for k, v in parts.items()}, "깊이 표 %dx%d" % (cw, ch))
    if args.apply:
        apply_to_game(os.path.dirname(os.path.abspath(args.out)))


def apply_to_game(char_dir):
    """모델 -> 게임 그림. 서 있을 때 보이는 판 그림 6장은 이 모델을 게임 엔진으로 찍은 것이라, 모델을 고치면 꼭 다시 구워야 함."""
    import subprocess
    import tempfile
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    godot = os.environ.get("GODOT", "godot")
    subprocess.run([godot, "--headless", "--path", root, "--import"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with tempfile.TemporaryDirectory() as tmp:
        num, _name, age = TAG.split("_")
        head = "%s_남성_%s" % (num, age)
        subprocess.run(["xvfb-run", "-a", godot, "--path", root, "--rendering-driver", "opengl3", "-s", "tools/bake_poly.gd", "--",
                        os.path.relpath(char_dir, root).replace(os.sep, "/"), tmp, head], check=True)
        subprocess.run([sys.executable, os.path.join(root, "tools", "add_characters.py"), tmp, "--only", num, "--name", "%s=%s" % (num, _name), "--force"],
                       check=True)


if __name__ == "__main__":
    main()
