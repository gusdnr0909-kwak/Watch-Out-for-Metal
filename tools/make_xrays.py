#!/usr/bin/env python3
"""엑스레이 열람 모니터 화면에 띄울 부위별 엑스레이 도트 그림을 만듭니다.

사람별이 아니라 부위별 네 장(눈·허벅지·팔·등 위쪽)을 돌려 쓰고, 파편(하얀 점)은 게임이 그때그때 찍습니다
(scripts/work/xray_monitor.gd). 뼈는 일부러 순백보다 어둡게 그려서, 순백으로 찍히는 파편이 묻히지 않게 합니다.

크게 그린 뒤(8배) 80x104 칸으로 줄이고, 밝기를 몇 단계로만 나눠 도트 느낌을 냅니다.
모니터 화면 칸(244x319)에 3배로 띄우면 240x312.

usage: make_xrays.py <출력 폴더>      (보통 assets/tools)
"""
import math
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

W, H = 80, 104          # 도트 칸 수
S = 8                   # 크게 그리는 배율
LEVELS = 11             # 밝기 단계
TOP = 0.80              # 뼈의 가장 밝은 값 (파편은 1.0)
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0
# 어두운 쪽은 푸른 기, 밝은 쪽은 살짝 찬 흰색
DARK = np.array([4, 7, 10])
LIGHT = np.array([226, 238, 240])


class Film:
    def __init__(self):
        self.a = np.zeros((H * S, W * S), dtype=np.float32)

    # ---- 모양 (마스크) ----
    def _mask(self, draw_fn):
        im = Image.new("L", (W * S, H * S), 0)
        draw_fn(ImageDraw.Draw(im))
        return np.asarray(im, dtype=np.float32) / 255.0

    def ell(self, cx, cy, rx, ry, rot=0.0):
        pts = []
        for i in range(72):
            t = i / 72 * math.tau
            x, y = rx * math.cos(t), ry * math.sin(t)
            c, s = math.cos(rot), math.sin(rot)
            pts.append(((cx + x * c - y * s) * S, (cy + x * s + y * c) * S))
        return self._mask(lambda d: d.polygon(pts, fill=255))

    def poly(self, pts):
        return self._mask(lambda d: d.polygon([(x * S, y * S) for x, y in pts], fill=255))

    def stroke(self, pts, w):
        """굵기가 있는 선. w 는 숫자 하나거나 점마다의 굵기 목록."""
        if isinstance(w, (list, tuple)):
            # 점 수와 굵기 수가 달라도 되게: 길이를 따라 고르게 나눠 읽음
            ws = [float(np.interp(i / max(1, len(pts) - 1) * (len(w) - 1), range(len(w)), w)) for i in range(len(pts))]
        else:
            ws = [w] * len(pts)

        def fn(d):
            for i in range(len(pts) - 1):
                (x0, y0), (x1, y1) = pts[i], pts[i + 1]
                n = max(2, int(math.hypot(x1 - x0, y1 - y0) * 2))
                for k in range(n + 1):
                    t = k / n
                    x, y, r = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, (ws[i] + (ws[i + 1] - ws[i]) * t) * 0.5
                    d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=255)
        return self._mask(fn)

    # ---- 칠하기 ----
    def soft(self, m, v, blur=1.2):
        """살: 가장자리가 흐린 옅은 그림자"""
        self.a += ndimage.gaussian_filter(m, blur * S) * v

    def bone(self, m, fill, rim, k=1.1):
        """뼈: 속은 옅고(fill) 겉질은 밝게(rim). k = 겉질 두께(칸)"""
        d = ndimage.distance_transform_edt(m > 0.5)
        edge = np.exp(-d / (k * S)) * (m > 0.5)
        self.a += m * fill + edge * rim

    def hole(self, m, v, blur=0.6):
        """빈 곳(눈구멍·콧속·폐): 어둡게 뺌"""
        self.a -= ndimage.gaussian_filter(m, blur * S) * v

    def save(self, path):
        a = np.clip(self.a, 0.0, 1.0)
        small = a.reshape(H, S, W, S).mean(axis=(1, 3))
        # 가장 밝은 뼈가 TOP 에 오도록 맞춤 (그림마다 밝기가 들쭉날쭉하지 않게)
        small = np.clip(small / max(1e-6, float(np.percentile(small, 99.6))), 0.0, 1.0) ** 0.85 * TOP
        # 밝기를 LEVELS 단계로 (바둑판 무늬로 사이 단계를 흉내)
        q = small * (LEVELS - 1) / TOP
        base = np.floor(q)
        thr = np.tile(BAYER, (H // 4 + 1, W // 4 + 1))[:H, :W]
        q = np.clip(base + ((q - base) > 0.25 + thr * 0.5), 0, LEVELS - 1) / (LEVELS - 1) * TOP
        rgb = DARK[None, None, :] + (LIGHT - DARK)[None, None, :] * q[:, :, None]
        out = np.dstack([rgb, np.full((H, W), 255.0)]).round().astype(np.uint8)
        Image.fromarray(out, "RGBA").save(path)
        print(path, (W, H))


# ---------------------------------------------------------------- 눈 (머리뼈 앞모습)
def eyes(path):
    f = Film()
    cx = 40.0
    # 머리 살 그림자와 머리뼈
    f.soft(f.ell(cx, 46, 35, 47), 0.10, 1.5)
    skull = f.ell(cx, 40, 31, 39)
    f.bone(skull, 0.17, 0.34, 1.6)
    # 얼굴뼈(광대·위턱)가 겹쳐 더 밝은 가운데
    f.soft(f.ell(cx, 62, 22, 22), 0.16, 2.0)
    # 이마굴: 눈썹 사이 어두운 주머니 둘
    for sx in (-1, 1):
        f.hole(f.ell(cx + sx * 4.2, 31, 3.6, 5.2, sx * 0.25), 0.16)
    # 눈구멍: 어두운 둥근 구멍 + 밝은 테
    for sx in (-1, 1):
        ox = cx + sx * 14.5
        orb = f.ell(ox, 47, 9.6, 8.6, sx * 0.12)
        f.hole(orb, 0.30, 0.5)
        ring = np.clip(f.ell(ox, 47, 11.0, 10.0, sx * 0.12) - orb, 0, 1)
        f.a += ndimage.gaussian_filter(ring, 0.35 * S) * 0.30
        # 눈구멍 안을 비스듬히 지나는 나비뼈 선
        f.a += f.stroke([(ox - sx * 5, 42), (ox + sx * 6, 51)], 1.0) * 0.10
    # 콧속: 서양배 모양의 어두운 구멍 + 가운데 칸막이
    f.hole(f.ell(cx, 64, 6.2, 9.0), 0.26, 0.6)
    f.hole(f.ell(cx, 57, 3.4, 5.0), 0.14, 0.6)
    f.a += f.stroke([(cx, 54), (cx + 0.6, 72)], 1.1) * 0.22
    # 광대뼈 활
    for sx in (-1, 1):
        f.a += f.stroke([(cx + sx * 24, 55), (cx + sx * 29, 60), (cx + sx * 27, 67)], [2.4, 2.0, 1.6]) * 0.16
    # 위턱굴
    for sx in (-1, 1):
        f.hole(f.ell(cx + sx * 14, 65, 5.6, 6.0), 0.10, 1.0)
    # 윗니·아랫니: 밝은 조각들이 줄지어
    for i in range(-5, 6):
        x = cx + i * 2.7
        dy = (abs(i) ** 1.6) * 0.16
        f.a += f.ell(x, 79.5 - dy, 1.15, 2.6) * 0.34
        f.a += f.ell(x, 85.0 - dy, 1.05, 2.4) * 0.30
    # 아래턱
    jaw = f.stroke(_curve([(cx - 27, 60), (cx - 24.5, 80), (cx - 14, 93), (cx, 97), (cx + 14, 93), (cx + 24.5, 80), (cx + 27, 60)]),
                   [3.6, 4.6, 6.0, 7.0, 6.0, 4.6, 3.6])
    f.bone(jaw, 0.08, 0.24, 0.9)
    # 목뼈가 턱 아래로
    f.bone(f.poly([(cx - 7, 96), (cx + 7, 96), (cx + 8, 104), (cx - 8, 104)]), 0.10, 0.12, 1.0)
    f.save(path)


# ---------------------------------------------------------------- 허벅지 (넙다리뼈 앞모습)
def thigh(path):
    f = Film()
    # 허벅지 살
    leg = f.poly([(4, 0), (74, 0), (75, 30), (68, 70), (64, 104), (18, 104), (15, 70), (6, 30)])
    f.soft(leg, 0.16, 1.6)
    # 골반 한쪽: 엉덩뼈 날개와 궁둥뼈 고리
    f.bone(f.poly([(0, 0), (30, 0), (36, 7), (34, 16), (24, 22), (12, 20), (0, 16)]), 0.12, 0.16, 1.2)
    ring = np.clip(f.ell(9, 30, 9.5, 10.5) - f.ell(9.5, 29.5, 5.0, 6.0), 0, 1)
    f.bone(ring, 0.08, 0.14, 1.0)
    # 넙다리뼈 한 덩어리: 머리 → 목 → 큰돌기 → 몸통 → 아래 끝(두 관절융기)
    femur = np.maximum.reduce([
        f.ell(28, 15, 7.4, 7.4),
        f.stroke([(30, 17), (45, 25)], [8.0, 9.0]),
        f.ell(50, 22, 5.6, 8.0, 0.35),
        f.ell(40, 33, 3.2, 4.0),
        f.stroke([(47, 27), (45.5, 44), (43.5, 64), (42, 82), (42, 90)], [11.0, 9.0, 8.6, 10.0, 15.0]),
        f.ell(35.5, 96, 7.8, 8.6), f.ell(48.5, 96, 7.8, 8.6),
        f.poly([(34, 86), (50, 86), (54, 96), (30, 96)]),
    ])
    f.bone(femur, 0.10, 0.42, 1.1)
    f.hole(f.ell(42, 100.5, 2.4, 4.2), 0.10, 0.5)       # 관절융기 사이 패임
    f.soft(f.ell(28, 15, 5.5, 5.5), 0.06, 0.6)          # 머리는 속이 꽉 차 조금 더 밝음
    f.save(path)


# ---------------------------------------------------------------- 팔 (아래팔: 노뼈·자뼈)
def forearm(path):
    f = Film()
    arm = f.poly([(16, 0), (64, 0), (65, 16), (59, 50), (55, 80), (59, 104), (21, 104), (25, 80), (21, 50), (15, 16)])
    f.soft(arm, 0.16, 1.5)
    # 위팔뼈 아래 끝(팔꿈치)
    hum = np.maximum(f.stroke([(40, -4), (40, 5)], [10.0, 11.0]), f.ell(40, 10, 11.5, 5.6))
    f.bone(hum, 0.08, 0.30, 1.0)
    f.hole(f.ell(40, 8.0, 3.4, 2.2), 0.08, 0.5)          # 팔꿈치오목
    # 자뼈(새끼손가락 쪽): 위가 굵고 아래로 가늘어짐
    ulna = f.stroke([(33.5, 13), (33, 22), (32, 50), (31, 80), (31, 87)], [9.0, 7.0, 5.4, 4.4, 5.2])
    f.bone(ulna, 0.06, 0.40, 0.9)
    # 노뼈(엄지 쪽): 위가 가늘고 아래가 굵음, 살짝 휨
    radius = f.stroke([(46.5, 17), (47, 23), (49.5, 50), (48, 78), (46.5, 88)], [6.4, 5.0, 6.0, 7.6, 11.0])
    f.bone(radius, 0.06, 0.40, 0.9)
    # 손목뼈 두 줄
    for (x, y, rx, ry) in [(30.5, 92.5, 2.5, 2.2), (36, 93, 2.8, 2.5), (42, 93.5, 2.8, 2.5), (48, 93, 2.6, 2.4),
                           (31.5, 98, 2.5, 2.2), (37, 98.5, 2.8, 2.4), (43, 99, 3.0, 2.5), (49, 98.5, 2.6, 2.4)]:
        f.bone(f.ell(x, y, rx, ry), 0.08, 0.20, 0.7)
    # 손허리뼈 시작
    for x in (29, 34.5, 40, 45.5, 52):
        f.bone(f.stroke([(x, 102.5), (x + (x - 40) * 0.06, 107)], 3.4), 0.06, 0.24, 0.7)
    f.save(path)


# ---------------------------------------------------------------- 등 위쪽 (가슴 사진)
def back(path):
    f = Film()
    cx = 40.0
    body = f.poly([(0, 14), (14, 6), (30, 2), (50, 2), (66, 6), (80, 14), (80, 104), (0, 104)])
    f.soft(body, 0.20, 1.4)
    f.soft(f.poly([(31, 0), (49, 0), (50, 10), (30, 10)]), 0.14, 1.0)       # 목
    # 허파: 어두운 두 자리
    for sx in (-1, 1):
        lung = f.poly([(cx + sx * 6, 12), (cx + sx * 20, 12), (cx + sx * 31, 30), (cx + sx * 34, 62),
                       (cx + sx * 33, 88), (cx + sx * 8, 80 if sx < 0 else 86), (cx + sx * 6, 40)])
        f.hole(lung, 0.19, 1.6)
    # 심장 그림자(조금 왼쪽으로)와 가로막
    f.soft(f.ell(cx + 6, 70, 13, 15, -0.3), 0.13, 1.6)
    f.soft(f.poly([(0, 90), (20, 84), (40, 88), (60, 86), (80, 92), (80, 104), (0, 104)]), 0.17, 1.6)
    # 갈비뼈: 등뼈에서 나와 바깥 아래로 휘는 활
    for i in range(9):
        y = 12 + i * 8.6
        for sx in (-1, 1):
            pts = [(cx + sx * 4, y), (cx + sx * 15, y - 3.2), (cx + sx * 27, y + 1.5), (cx + sx * 34.5, y + 11)]
            rib = f.stroke(_curve(pts), 2.6)
            f.a += rib * 0.10 + _edge(rib) * 0.08
    # 빗장뼈
    for sx in (-1, 1):
        clav = f.stroke(_curve([(cx + sx * 4, 13), (cx + sx * 18, 11.5), (cx + sx * 34, 8)]), [3.6, 3.0, 3.4])
        f.bone(clav, 0.10, 0.20, 0.8)
    # 어깨뼈: 허파 바깥 위에 겹친 세모
    for sx in (-1, 1):
        scap = f.poly([(cx + sx * 20, 15), (cx + sx * 37, 12), (cx + sx * 36, 34), (cx + sx * 27, 52), (cx + sx * 22, 34)])
        f.a += ndimage.gaussian_filter(scap, 0.5 * S) * 0.07 + _edge(scap, 0.8) * 0.10
    # 등뼈: 네모난 마디들
    for i in range(13):
        y = 2 + i * 8.0
        v = f.poly([(cx - 4.4, y), (cx + 4.4, y), (cx + 4.8, y + 6.6), (cx - 4.8, y + 6.6)])
        f.bone(v, 0.12, 0.16, 0.8)
        f.a += f.ell(cx, y + 3.4, 1.0, 2.0) * 0.10      # 가시돌기
    f.save(path)


def _curve(pts, n=14):
    """점들을 지나는 부드러운 곡선 (Catmull-Rom)"""
    p = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    for i in range(1, len(p) - 2):
        for k in range(n):
            t = k / n
            a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
            out.append(tuple(0.5 * ((2 * b[j]) + (-a[j] + c[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t
                                    + (-a[j] + 3 * b[j] - 3 * c[j] + d[j]) * t ** 3) for j in (0, 1)))
    out.append(pts[-1])
    return out


def _edge(m, k=0.7):
    d = ndimage.distance_transform_edt(m > 0.5)
    return np.exp(-d / (k * S)) * (m > 0.5)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "assets/tools"
    eyes(f"{out}/xray_eyes.png")
    thigh(f"{out}/xray_thigh.png")
    forearm(f"{out}/xray_forearm.png")
    back(f"{out}/xray_back.png")


if __name__ == "__main__":
    main()
