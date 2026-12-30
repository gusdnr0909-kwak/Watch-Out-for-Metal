"""액세서리 도트 그림 (prep_character.py 가 사용).

그림은 캐릭터 그림의 도트 한 칸(art_px 픽셀)을 단위로 그립니다. 손목 굵기, 얼굴 폭, 눈 사이 거리,
목 폭 같은 기준점 치수에 맞춰 그때그때 크기를 정하므로 어떤 캐릭터 그림에도 맞는 자리에 맞는 크기로 붙습니다.
캐릭터 그림과 같은 짙은 외곽선을 자동으로 두릅니다 (문신·사슬처럼 가는 것은 제외).
"""
import math
import os

import numpy as np
from scipy import ndimage
from PIL import Image

PAL = {
    "K": (46, 25, 32),          # 캐릭터 외곽선과 같은 색
    # 은색 금속
    "W": (255, 255, 255), "H": (238, 243, 247), "S": (196, 205, 214), "s": (140, 151, 164), "D": (90, 99, 114), "d": (58, 64, 78),
    # 금색
    "Y": (255, 240, 170), "G": (238, 192, 84), "g": (194, 140, 48), "o": (130, 88, 30),
    # 검정 고무·플라스틱
    "B": (60, 63, 74), "b": (40, 42, 51), "n": (24, 25, 31), "h": (96, 101, 116),
    # 화면 청록
    "C": (150, 244, 232), "c": (66, 196, 186), "t": (36, 128, 126),
    # 빨강
    "R": (222, 78, 78), "r": (156, 46, 56),
    # 살색 계열 패치
    "P": (240, 226, 204), "p": (216, 196, 166), "q": (178, 154, 124),
    # 흰 패드
    "E": (250, 250, 248), "e": (216, 222, 228),
    # 분홍
    "I": (246, 158, 180), "i": (204, 100, 132),
    # 보라 (네일)
    "V": (168, 126, 236), "v": (106, 74, 180), "L": (220, 198, 255),
    # 나무·거북 무늬
    "T": (168, 110, 70), "u": (116, 72, 44), "U": (204, 150, 102), "X": (82, 48, 32),
    # 문신 잉크
    "N": (40, 48, 60),
    # 잇몸, 치아
    "F": (238, 138, 146), "f": (198, 92, 106), "Z": (252, 250, 240), "z": (222, 216, 198),
}


class Pix:
    """칸 단위 그림판. 좌표는 음수도 됩니다."""

    def __init__(self):
        self.c = {}
        self.plain = set()      # 외곽선을 두르지 않는 칸

    def set(self, x, y, col, outline=True):
        k = (int(math.floor(x + 0.5)), int(math.floor(y + 0.5)))
        self.c[k] = col
        if outline:
            self.plain.discard(k)
        else:
            self.plain.add(k)

    def rect(self, x0, y0, x1, y1, col, outline=True):
        for y in range(int(y0), int(y1) + 1):
            for x in range(int(x0), int(x1) + 1):
                self.set(x, y, col, outline)

    def disc(self, cx, cy, r, col, outline=True):
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r + 0.25:
                    self.set(x, y, col, outline)

    def ring(self, cx, cy, r, col, outline=True, thick=1.0):
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                d = math.hypot(x - cx, y - cy)
                if r - thick + 0.4 < d <= r + 0.4:
                    self.set(x, y, col, outline)

    def line(self, x0, y0, x1, y1, col, outline=True):
        n = int(max(abs(x1 - x0), abs(y1 - y0)))
        for i in range(n + 1):
            t = i / max(1, n)
            self.set(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, col, outline)

    def get(self, x, y):
        return self.c.get((int(x), int(y)))

    def render(self, P, outline=True):
        """(그림, 원점 픽셀) 을 돌려줍니다. 원점 = 칸 (0,0) 의 왼쪽 위가 그림 안에서 놓인 픽셀."""
        cells = dict(self.c)
        if outline:
            for (x, y) in self.c:
                if (x, y) in self.plain:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    q = (x + dx, y + dy)
                    if q not in self.c:
                        cells[q] = "K"
        xs = [p[0] for p in cells]
        ys = [p[1] for p in cells]
        x0, y0 = min(xs), min(ys)
        W, H = max(xs) - x0 + 1, max(ys) - y0 + 1
        w_px, h_px = int(round(W * P)), int(round(H * P))
        arr = np.zeros((h_px, w_px, 4), dtype=np.uint8)
        for (x, y), col in cells.items():
            rgba = PAL[col] if isinstance(col, str) else col
            if len(rgba) == 3:
                rgba = tuple(rgba) + (255,)
            ax0, ax1 = int(round((x - x0) * P)), int(round((x - x0 + 1) * P))
            ay0, ay1 = int(round((y - y0) * P)), int(round((y - y0 + 1) * P))
            arr[ay0:ay1, ax0:ax1] = rgba
        return Image.fromarray(arr), (-x0 * P, -y0 * P)


# ================================================================ 손목·발목

def _band_cols(w):
    half = (w - 1) / 2.0
    return [(x, abs(x - half) / max(1.0, half)) for x in range(w)]


def watch(w, view):
    """손목시계: 은색 링크 밴드 + 둥근 문자판. w = 손목 폭(칸)."""
    p = Pix()
    for x, e in _band_cols(w):
        dark = e > 0.72
        p.set(x, -1, "S" if not dark else "s")
        p.set(x, 0, "s" if x % 2 else "S")
        p.set(x, 1, "D" if dark else "s")
        if x % 2 == 0 and not dark:
            p.set(x, -1, "H")
    cx = (w - 1) / 2.0
    if view == "front":
        r = max(2.6, min(3.4, w * 0.32))
        p.disc(cx, 0, r, "s")
        p.disc(cx, 0, r - 0.9, "E")
        p.disc(cx - 0.2, -0.2, r - 1.6, "W")
        p.set(cx, -r + 1.2, "D", False)                 # 12시 눈금
        p.set(cx, 0, "d", False)
        p.set(cx, -1, "d", False)                       # 분침
        p.set(cx + 1, 0, "D", False)                    # 시침
        p.set(cx - r + 0.4, -r + 1.2, "H")              # 테 하이라이트
        p.set(cx + r + 0.7, 0, "s")                     # 용두
    else:
        p.rect(cx - 1, -1, cx + 1, 1, "D")              # 버클
        p.set(cx, 0, "H")
        p.set(cx - 1, -1, "s")
    return p, (cx, 0)


def smartwatch(w, view):
    p = Pix()
    for x, e in _band_cols(w):
        p.set(x, -1, "h" if e < 0.5 else "B")
        p.set(x, 0, "B")
        p.set(x, 1, "b")
    cx = (w - 1) / 2.0
    if view == "front":
        x0 = int(round(cx - 2.5))
        p.rect(x0, -3, x0 + 5, 3, "b")
        p.rect(x0 + 1, -4, x0 + 4, 4, "b")
        p.rect(x0 + 1, -3, x0 + 4, 3, "t", False)
        p.rect(x0 + 1, -3, x0 + 4, -1, "c", False)
        p.set(x0 + 1, -3, "C", False)
        p.set(x0 + 2, -3, "C", False)
        p.set(x0 + 1, -2, "C", False)
        p.set(x0 + 2, 1, "E", False)                    # 시각 숫자 느낌
        p.set(x0 + 3, 1, "E", False)
        p.set(x0 + 2, 2, "C", False)
        p.set(x0 + 6, -1, "h")                          # 옆 버튼
    else:
        for x in range(1, w - 1, 2):
            p.set(x, 0, "n", False)                     # 밴드 구멍
        p.rect(cx - 1, -1, cx, 1, "h")
    return p, (cx, 0)


def bracelet(w, view):
    """금속 팔찌: 굵은 금 사슬(마디마다 밝은 면·그늘·틈) + 앞쪽에 둥근 동전 참과 작은 청록 보석 참. 뒤는 잠금 고리."""
    p = Pix()
    for x, e in _band_cols(w):
        k = x % 3
        if e > 0.72:                                   # 손목 옆으로 돌아가는 쪽은 한 단계 어둡게
            p.set(x, 0, ("G", "g", "o")[k])
            p.set(x, 1, ("g", "o", "o")[k])
        else:
            p.set(x, 0, ("Y", "G", "g")[k])
            p.set(x, 1, ("G", "g", "o")[k])
    cx = (w - 1) / 2.0
    if view == "front":
        p.set(int(round((w - 1) * 0.25)), 0, "W", False)
        cc = int(math.floor(cx + 1.5))                 # 동전 참: 고리 한 칸 + 둥근 판
        p.set(cc, 2, "g")
        for (dx, dy, c) in ((0, 3, "Y"), (-1, 4, "Y"), (0, 4, "G"), (1, 4, "g"), (0, 5, "g")):
            p.set(cc + dx, dy, c)
        gx = cc - 4                                    # 보석 참 (손목이 가늘면 동전 참만)
        if gx >= 1:
            p.set(gx, 2, "C")
            p.set(gx, 3, "c")
    else:
        c0 = int(round(cx))
        p.set(c0, 0, "W", False)
        p.set(c0, 1, "Y", False)
        p.set(c0 + 1, 0, "o", False)
        p.set(c0 + 1, 1, "o", False)
    return p, (cx, 0.5)


def rosary(w, view):
    """묵주 팔찌: 밝고 어두운 나무 구슬이 번갈아 꿰임(알마다 왼쪽 위가 밝고 오른쪽 아래가 어두움) + 은 고리에 매달린 은 십자가."""
    p = Pix()
    w = int(w)
    off = (3 - (w % 3)) % 3 // 2                       # 양 끝이 고르게 남도록
    for x in range(w):
        k = (x + off) % 3                              # 두 칸짜리 구슬 + 그늘진 틈 한 칸
        p.set(x, 0, ("U", "T", "u")[k])
        p.set(x, 1, ("T", "u", "X")[k])
    cx = int(round((w - 1) / 2.0))
    if view == "front":
        p.set(cx, 2, "D")
        p.rect(cx, 3, cx, 7, "S")
        p.rect(cx - 1, 4, cx + 1, 4, "S")
        p.set(cx, 3, "W")
        p.set(cx - 1, 4, "H")
        p.set(cx + 1, 4, "s")
        p.set(cx, 6, "s")
        p.set(cx, 7, "D")
    return p, ((w - 1) / 2.0, 0.5)


def medalert(w, view):
    """의료 경고 팔찌: 은 사슬 + 빨간 별 표식 판."""
    p = Pix()
    for x, e in _band_cols(w):
        p.set(x, 0, "H" if x % 2 == 0 else "s")
        p.set(x, 1, "s" if x % 2 == 0 else "D")
    cx = (w - 1) / 2.0
    if view == "front":
        x0 = int(round(cx - 2.5))
        p.rect(x0, -2, x0 + 5, 3, "S")
        p.rect(x0, -2, x0 + 5, -2, "H")
        p.rect(x0, 3, x0 + 5, 3, "s")
        p.rect(x0 + 2, -1, x0 + 3, 2, "R", False)
        p.rect(x0 + 1, 0, x0 + 4, 1, "R", False)
        p.set(x0 + 2, 0, "E", False)
    return p, (cx, 0.5)


def anklet(w, view):
    """발찌: 가는 금 사슬 + 작은 방울."""
    p = Pix()
    for x, e in _band_cols(w):
        dip = 1 if e < 0.45 else 0
        p.set(x, dip, "Y" if x % 3 == 0 else "G", False)
        p.set(x, dip + 1, "o", False)
    cx = int(round((w - 1) / 2.0))
    if view == "front":
        p.disc(cx, 3.2, 1.0, "G")
        p.set(cx, 3, "Y", False)
    return p, ((w - 1) / 2.0, 0.5)


def anklet_charm(w, view):
    """은 발찌 + 하트 참 (2026-12-10 사용자: 발찌 같은 액세서리 디자인 더)."""
    p = Pix()
    for x, e in _band_cols(w):
        dip = 1 if e < 0.45 else 0
        p.set(x, dip, "H" if x % 2 == 0 else "S", False)
        p.set(x, dip + 1, "s", False)
    cx = int(round((w - 1) / 2.0))
    if view == "front":
        # 작은 하트 (은 테두리 + 분홍)
        p.set(cx, 2.6, "s", False)
        for (dx, dy, c) in ((-1, 3, "I"), (1, 3, "I"), (-1, 4, "i"), (0, 4, "I"), (1, 4, "i"), (0, 5, "i")):
            p.set(cx + dx, dy, c)
        p.set(cx - 1, 3, "W", False)
    return p, ((w - 1) / 2.0, 0.5)


def anklet_double(w, view):
    """두 줄 금 발찌: 위는 가는 사슬, 아래는 작은 구슬 줄."""
    p = Pix()
    for x, e in _band_cols(w):
        dip = 1 if e < 0.45 else 0
        p.set(x, dip, "Y" if x % 2 == 0 else "G", False)
        p.set(x, dip + 2, "G" if x % 2 == 0 else "o", False)
        if x % 3 == 1 and e < 0.8:
            p.set(x, dip + 3, "g", False)
    return p, ((w - 1) / 2.0, 0.5)


def bangle(w, view):
    """금속 뱅글: 통으로 된 넓은 금 띠. 위는 밝은 모서리, 가운데는 새김 무늬 한 줄, 아래는 그늘 (빛 반사 두 군데)."""
    p = Pix()
    for x, e in _band_cols(w):
        p.set(x, 0, "Y" if e < 0.5 else "G")
        if e < 0.8:
            p.set(x, 1, "o" if x % 3 == 1 else "G")     # 새김 무늬
            p.set(x, 2, "g")
        else:
            p.set(x, 1, "g")
            p.set(x, 2, "o")
    if view == "front":
        x0 = int(round((w - 1) * 0.3))
        p.set(x0, 0, "W", False)
        p.set(x0 + 1, 0, "W", False)
        p.set(int(round((w - 1) * 0.75)), 0, "W", False)
    return p, ((w - 1) / 2.0, 1.0)


def magbracelet(w, view):
    """자석 건강 팔찌: 검은 마디 사이사이에 은색 자석 알."""
    p = Pix()
    for x, e in _band_cols(w):
        if x % 3 == 1:
            p.set(x, 0, "H")
            p.set(x, 1, "s")
        else:
            p.set(x, 0, "h" if e < 0.6 else "B")
            p.set(x, 1, "B" if e < 0.6 else "b")
    return p, ((w - 1) / 2.0, 0.5)


def drop_earring(view):
    """드롭 귀걸이: 귓불에서 은 막대가 내려와 끝에 청록 보석."""
    p = Pix()
    p.set(0, 0, "S")
    p.set(0, 1, "H")
    p.set(0, 2, "s")
    p.set(0, 3, "S")
    p.disc(0, 5, 1.0, "c")
    p.set(0, 4.6, "C", False)
    p.set(-0.6, 5.2, "C", False)
    return p, (0, 0)


def chandelier_earring(view):
    """샹들리에 귀걸이: 금 부채꼴 장식 가운데 붉은 알, 아래로 청록 물방울 보석 세 알."""
    p = Pix()
    p.set(3, 0, "g")
    p.set(3, 1, "Y")
    for (x, c) in ((2, "G"), (3, "R"), (4, "g")):
        p.set(x, 2, c)
    for (x, c) in ((1, "G"), (2, "Y"), (3, "r"), (4, "G"), (5, "g")):
        p.set(x, 3, c)
    for (x, c) in ((0, "G"), (1, "Y"), (2, "G"), (3, "Y"), (4, "G"), (5, "G"), (6, "g")):
        p.set(x, 4, c)
    for (x, c) in ((0, "g"), (1, "C"), (2, "g"), (3, "C"), (4, "g"), (5, "C"), (6, "o")):
        p.set(x, 5, c)
    for x in (1, 3, 5):
        p.set(x, 6, "c")
    p.set(3, 7, "t")
    p.set(1, 3, "Y", True)
    return p, (3, 0)


def heart_earring(view):
    """큰 하트 귀걸이: 은 고리에 매달린 큼직한 은 하트, 가운데 분홍 보석."""
    p = Pix()
    p.set(3, 0, "S")
    p.set(3, 1, "D", False)      # 가는 사슬: 외곽선 없이 (하트 윗선이 뾰족해지지 않게)
    p.set(3, 2, "D", False)
    rows = {3: "-HH-HS-", 4: "HWHHHSs", 5: "HHIIHSs", 6: "-SIiSs-", 7: "--Sis--", 8: "---s---"}
    for y, row in rows.items():
        for x, c in enumerate(row):
            if c != "-":
                p.set(x, y, c)
    return p, (3, 0)


# ================================================================ 손

def ring(kind, finger_w):
    """반지: 손가락 하나를 두른 띠 (손가락 폭 + 외곽선). ring = 금 + 붉은 알(넓으면 두 칸: 밝은 면과 어두운 면), couplering = 은 민무늬, smartring = 검정 띠 + 청록 불빛."""
    p = Pix()
    w = max(3, min(6, int(round(finger_w + 1.4))))
    hi, mid, lo = ("Y", "G", "g") if kind == "ring" else (("h", "B", "b") if kind == "smartring" else ("H", "S", "s"))
    for x in range(w):
        p.set(x, 0, hi if x < w - 1 else mid)
        p.set(x, 1, mid if x < w - 1 else lo)
    if kind == "smartring":
        # 스마트 반지: 무광 검정 티타늄 띠, 안쪽 센서의 청록 불빛 한 점
        c = w // 2
        p.set(c, 1, "C", False)
        p.set(0, 0, "S", False)
    elif kind == "ring":
        c = w // 2
        p.set(c, -1, "R")
        p.set(c, 0, "r", False)
        if w >= 4:
            p.set(c - 1, -1, "I")
            p.set(c - 1, 0, "g", False)
    else:
        p.set(0, 0, "W", False)
    return p, ((w - 1) / 2.0, 0.5)


def nails(hand_w, view):
    """마그네틱 네일: 손끝에 줄지은 보랏빛 손톱."""
    p = Pix()
    n = max(2, min(4, int(round((hand_w + 1) / 2.0))))
    for i in range(n):
        x = i * 2
        p.set(x, 0, "L" if i == 0 else "V", False)
        p.set(x, 1, "V" if i == 0 else "v", False)
    return p, (n - 1, 0.5)


# ================================================================ 목

def necklace(neck_w, pendant, view):
    """목걸이: 목 양옆에서 쇄골 가운데로 늘어지는 사슬. pendant = none / cross / dogtag(군번줄: 은 구슬 줄 + 인식표 두 장) / pearls(진주 알, 뒷목에 금 잠금쇠)."""
    p = Pix()
    hi, mid, lo = ("Y", "G", "o") if pendant not in ("cross", "dogtag", "pearls") else (("W", "E", "s") if pendant == "pearls" else ("H", "S", "D"))
    if view == "back" and pendant == "pearls":
        # 진주 목걸이 뒷목: 알 사이 한가운데에 금 잠금쇠 (금속은 여기)
        w = int(round(neck_w * 0.9))
        cx = int(round((w - 1) / 2.0))
        for x in range(w):
            e = abs(x - (w - 1) / 2.0) / max(1.0, (w - 1) / 2.0)
            y = round(-1.6 * e * e)
            p.set(x, y, "W" if x % 2 == 0 else "E", False)
            p.set(x, y + 1, "s" if x % 2 == 0 else "S", False)
        p.rect(cx - 1, 0, cx + 1, 1, "G")
        p.set(cx - 1, 0, "Y")
        p.set(cx, 0, "Y")
        p.set(cx + 1, 1, "g")
        return p, ((w - 1) / 2.0, 0)
    if view == "back":
        w = int(round(neck_w * 0.9))
        for x in range(w):
            e = abs(x - (w - 1) / 2.0) / max(1.0, (w - 1) / 2.0)
            y = round(-1.6 * e * e)
            p.set(x, y, mid if x % 2 == 0 else hi, False)
            p.set(x, y + 1, lo, False)
        cx = int(round((w - 1) / 2.0))
        p.rect(cx - 1, 0, cx, 1, hi)                    # 잠금 고리
        return p, ((w - 1) / 2.0, 0)
    half = int(round(neck_w / 2.0)) + 1
    depth = max(4, int(round(neck_w * 0.5)))
    pts = []
    for x in range(-half, half + 1):
        e = x / float(half)
        pts.append((x, int(round(depth * (1 - e * e)))))
    for i, (x, y) in enumerate(pts):
        p.set(x, y, mid if i % 2 == 0 else hi, False)
        p.set(x, y + 1, lo if pendant != "pearls" or i % 2 == 0 else "S", False)
        if i > 0:
            px_, py_ = pts[i - 1]
            for yy in range(min(y, py_) + 1, max(y, py_)):
                p.set(x if abs(x) > abs(px_) else px_, yy, mid, False)
    by = depth + 1
    if pendant == "cross":
        p.rect(0, by + 1, 0, by + 5, "S")
        p.rect(-1, by + 2, 1, by + 2, "S")
        p.set(0, by + 1, "H")
        p.set(-1, by + 2, "H")
    elif pendant == "dogtag":
        # 군번줄: 겹쳐 늘어진 인식표 두 장 (뒤 장은 어둡게), 위쪽 줄 구멍과 찍힌 글자 줄
        p.rect(1, by + 2, 3, by + 7, "s")
        p.rect(3, by + 3, 3, by + 7, "D")
        p.rect(1, by + 7, 3, by + 7, "D")
        p.rect(-2, by + 1, 1, by + 6, "H")
        p.rect(1, by + 1, 1, by + 6, "S")
        p.rect(-2, by + 6, 1, by + 6, "s")
        p.set(-2, by + 1, "W")
        p.set(-1, by + 1, "W")
        p.set(0, by + 2, "d", False)            # 줄 구멍
        p.rect(-1, by + 4, 0, by + 4, "s", False)
        p.set(-1, by + 5, "s", False)
    elif pendant == "pearls":
        # 한가운데의 큰 알
        p.set(0, by, "W", False)
        p.set(0, by + 1, "S", False)
    else:
        # 금테를 두른 청록 물방울 보석
        p.set(0, by, "g")
        for (dx, dy, c) in ((0, 1, "Y"), (-1, 2, "G"), (0, 2, "C"), (1, 2, "g"), (-1, 3, "G"), (0, 3, "c"), (1, 3, "g"), (0, 4, "g")):
            p.set(dx, by + dy, c)
    return p, (0, 0)


# ================================================================ 귀

def hoop(view):
    """귀걸이: 귓불에 걸린 금 고리."""
    p = Pix()
    p.set(1, 0, "g")
    p.set(2, 0, "g")
    for (x, y, c) in ((1, 1, "Y"), (2, 1, "G"), (0, 2, "Y"), (3, 2, "G"), (0, 3, "G"), (3, 3, "g"), (1, 4, "G"), (2, 4, "g")):
        p.set(x, y, c)
    return p, (1.5, 0)


def earcuff():
    """이어커프: 귓바퀴를 감싼 은 띠."""
    p = Pix()
    p.rect(0, 0, 2, 0, "H")
    p.rect(0, 1, 2, 1, "s")
    p.set(0, 0, "W", False)
    return p, (1, 0.5)


def cartilage():
    """연골 피어싱: 귀 위쪽의 은 구슬 둘."""
    p = Pix()
    p.set(0, 0, "H")
    p.set(1, 2, "H")
    return p, (0.5, 1)


def hearing_aid(view, side_out):
    """보청기: 귀 뒤에 거는 살색 본체 + 투명 관. side_out = 바깥쪽이 +1(화면 오른쪽) / -1."""
    p = Pix()
    s = side_out
    if view == "front":
        # 귀 위로 넘어오는 고리와 귓속으로 들어가는 관
        p.set(0, 0, "p")
        p.set(s, 0, "P")
        p.set(s, 1, "p")
        p.set(s, 2, "q")
        p.set(0, 1, "e")
        p.set(-s, 2, "e")
        p.set(-s, 3, "E")
        return p, (0, 1)
    p.rect(0, 0, 1, 1, "P")
    p.rect(0, 2, 1, 5, "p")
    p.rect(0, 6, 1, 6, "q")
    p.set(0 if s > 0 else 1, 0, "E", False)
    p.set(0 if s < 0 else 1, 3, "q", False)
    p.set(0 if s > 0 else 1, 4, "d", False)         # 버튼
    return p, (0.5, 3)


def motion_patch():
    """멀미 패치: 귀 뒤의 작은 둥근 살색 패치."""
    p = Pix()
    p.disc(1.5, 1.5, 1.6, "P")
    p.set(1, 1, "E", False)
    p.set(2, 2, "p", False)
    p.set(2, 3, "q", False)
    p.set(3, 2, "q", False)
    return p, (1.5, 1.5)


# ================================================================ 얼굴

def glasses(eye_dist, eye_w, eye_h, face_w):
    """금속테 안경: 두 눈 한가운데에 알을 맞추고 눈 전체(속눈썹 포함)를 덮는 크기 + 코걸이 + 관자놀이 다리."""
    p = Pix()
    lw = int(round(eye_w * 1.42))                      # 알 하나 가로: 눈보다 넉넉하게
    lw = min(lw, int(eye_dist - 3))                    # 두 알 사이에 코걸이 자리는 남김
    lw = max(8, lw)
    lh = max(7, int(round(max(eye_h * 1.5, lw * 0.74))))
    glass = (208, 232, 244, 84)   # 알 유리도 눌리도록 (게임의 클릭 판정은 불투명도 0.3 초과)
    shine = (255, 255, 255, 130)
    top = -int(round(lh * 0.5))
    spans = []
    for cxe in (-eye_dist / 2.0, eye_dist / 2.0):
        x0 = int(round(cxe - (lw - 1) / 2.0))
        y0 = top
        x1, y1 = x0 + lw - 1, y0 + lh - 1
        spans.append((x0, x1))

        def inside(x, y):
            if x < x0 or x > x1 or y < y0 or y > y1:
                return False
            ex, ey = min(x - x0, x1 - x), min(y - y0, y1 - y)
            return ex + ey >= 2                       # 모서리 둥글게 (2칸 깎기)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if not inside(x, y):
                    continue
                rim = not (inside(x - 1, y) and inside(x + 1, y) and inside(x, y - 1) and inside(x, y + 1))
                if rim:
                    p.set(x, y, "s" if y == y0 else "D", False)
                else:
                    p.set(x, y, glass, False)
        # 알 위 반사 (왼쪽 위에서 비스듬히)
        for dx, dy in ((2, 2), (3, 2), (2, 3), (4, 1 + 1), (lw - 4, lh - 3)):
            if inside(x0 + dx, y0 + dy) and inside(x0 + dx - 1, y0 + dy - 1):
                p.set(x0 + dx, y0 + dy, shine, False)
        p.set(x0 + 2, y0, "H", False)
        p.set(x0 + 3, y0, "H", False)
    # 코걸이: 알 위쪽 1/3 높이에서 살짝 아치
    by = top + max(1, int(round(lh * 0.3)))
    bx0, bx1 = spans[0][1] + 1, spans[1][0] - 1
    for x in range(bx0, bx1 + 1):
        up = 1 if (bx1 - bx0 >= 3 and bx0 < x < bx1) else 0
        p.set(x, by - up, "D", False)
    # 다리: 알 바깥에서 얼굴 가장자리(머리카락 밑)까지
    ty = top + max(1, int(round(lh * 0.3)))
    reach = int(round(face_w / 2.0))
    for x in range(spans[1][1] + 1, max(reach, spans[1][1] + 1) + 1):
        p.set(x, ty, "D", False)
    for x in range(min(-reach, spans[0][0] - 1), spans[0][0]):
        p.set(x, ty, "D", False)
    return p, (0, 0)


def glasses_style(eye_dist, eye_w, eye_h, face_w, style):
    """디자인이 다른 안경 3종 (2026-12-10 사용자: "디자인 다른 안경 3종").
    round = 둥근 금테, horn = 검은 뿔테(금속 경첩), aviator = 보잉 선글라스(금테, 짙은 알)."""
    p = Pix()
    lw = int(round(eye_w * (1.5 if style == "horn" else 1.42)))
    lw = max(8, min(lw, int(eye_dist - 3)))
    if style == "round":
        lh = lw
    elif style == "aviator":
        lh = max(8, int(round(max(eye_h * 1.8, lw * 0.9))))
    else:
        lh = max(7, int(round(max(eye_h * 1.5, lw * 0.7))))
    top = -int(round(lh * (0.42 if style == "aviator" else 0.5)))
    glass = (40, 58, 72, 190) if style == "aviator" else (208, 232, 244, 84)
    shine = (255, 255, 255, 150)
    rim_hi, rim_lo = {"round": ("G", "g"), "horn": ("b", "n"), "aviator": ("Y", "g")}[style]
    thick = 2 if style == "horn" else 1
    spans = []
    for sgn in (-1, 1):
        cxe = sgn * eye_dist / 2.0
        x0 = int(round(cxe - (lw - 1) / 2.0))
        x1, y0 = x0 + lw - 1, top
        y1 = y0 + lh - 1
        spans.append((x0, x1))
        cx_, cy_ = (x0 + x1) / 2.0, (y0 + y1) / 2.0
        rx, ry = lw / 2.0, lh / 2.0

        def inside(x, y, cx_=cx_, cy_=cy_, rx=rx, ry=ry, x0=x0, x1=x1, y0=y0, y1=y1, sgn=sgn):
            if x < x0 or x > x1 or y < y0 or y > y1:
                return False
            u, v = (x - cx_) / rx, (y - cy_) / ry
            if style == "round":
                return u * u + v * v <= 1.0
            if style == "aviator":
                # 물방울: 위는 평평하고, 아래쪽은 코 쪽으로 둥글게 내려옴
                if v < -0.55:
                    return abs(u + 0.12 * sgn) <= 0.95
                return (u + 0.22 * sgn * max(v, 0)) ** 2 + (max(v, 0) * 1.05) ** 2 <= 1.0
            ex, ey = min(x - x0, x1 - x), min(y - y0, y1 - y)
            return ex + ey >= 1                         # 뿔테: 모서리 1칸만 깎은 네모

        def ring_at(x, y, d):
            return any(not inside(x + a, y + b) for a in range(-d, d + 1) for b in range(-d, d + 1) if abs(a) + abs(b) <= d)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if not inside(x, y):
                    continue
                if ring_at(x, y, 1):
                    p.set(x, y, rim_hi if y < cy_ else rim_lo, False)
                elif thick > 1 and ring_at(x, y, thick):
                    p.set(x, y, rim_lo, False)
                else:
                    p.set(x, y, glass, False)
        for dx, dy in ((2, 2), (3, 2), (2, 3)):
            if inside(x0 + dx, y0 + dy) and not ring_at(x0 + dx, y0 + dy, thick):
                p.set(x0 + dx, y0 + dy, shine, False)
        if style == "horn":                              # 금속 경첩: 바깥 위 모서리의 은색 점
            hx = x1 if sgn > 0 else x0
            p.set(hx, y0 + 1, "H", False)
            p.set(hx, y0 + 2, "S", False)
    by = top + max(1, int(round(lh * 0.3)))
    bx0, bx1 = spans[0][1] + 1, spans[1][0] - 1
    for x in range(bx0, bx1 + 1):
        up = 1 if (bx1 - bx0 >= 3 and bx0 < x < bx1) else 0
        p.set(x, by - up, rim_lo, False)
        if style == "horn":
            p.set(x, by - up + 1, rim_lo, False)
        if style == "aviator":                           # 보잉의 이중 브릿지 (위 일자 막대)
            p.set(x, top, rim_hi, False)
    ty = top + max(1, int(round(lh * 0.25)))
    reach = int(round(face_w / 2.0))
    for x in range(spans[1][1] + 1, max(reach, spans[1][1] + 1) + 1):
        p.set(x, ty, rim_lo, False)
        if style == "horn":
            p.set(x, ty + 1, rim_lo, False)
    for x in range(min(-reach, spans[0][0] - 1), spans[0][0]):
        p.set(x, ty, rim_lo, False)
        if style == "horn":
            p.set(x, ty + 1, rim_lo, False)
    return p, (0, 0)


def choker(neck_w, view):
    """금속 장식 초커: 목에 딱 붙는 검은 띠 + 앞쪽 은색 고리 (뒤는 잠금쇠)."""
    p = Pix()
    w = max(6, int(round(neck_w * 0.96)))
    for x in range(w):
        e = abs(x - (w - 1) / 2.0) / max(1.0, (w - 1) / 2.0)
        sag = 1 if (view == "front" and e < 0.45) else 0
        p.set(x, sag, "b", False)
        p.set(x, sag + 1, "n", False)
        if x % 3 == 1:
            p.set(x, sag, "h", False)                    # 벨벳 결
    cx = int(round((w - 1) / 2.0))
    if view == "front":
        p.ring(cx, 4.2, 1.7, "S", False)
        p.set(cx - 1, 3, "H", False)
        p.set(cx, 2, "S", False)
    else:
        p.rect(cx - 1, 0, cx + 1, 1, "S", False)
        p.set(cx - 1, 0, "H", False)
    return p, ((w - 1) / 2.0, 1)


def pearl_pin():
    """진주 헤어핀: 금색 막대 위에 진주 세 알."""
    p = Pix()
    p.rect(0, 2, 10, 2, "G", False)
    p.rect(0, 3, 10, 3, "g", False)
    p.set(10, 2, "Y", False)
    for cx in (2, 5, 8):
        p.rect(cx - 1, 0, cx, 1, "E")
        p.set(cx - 1, 0, "W", False)
        p.set(cx, 1, "e", False)
    return p, (5, 2)


def lashes(eye_dist, eye_w, eye_h):
    """자석 속눈썹: 눈 윗선을 따라 길게 뻗은 짙은 속눈썹 + 자석 띠의 은빛 점."""
    p = Pix()
    w = max(6, int(round(eye_w * 1.1)))
    top = -int(round(eye_h * 0.5)) - 1
    for sgn in (-1, 1):
        cxe = sgn * eye_dist / 2.0
        x0 = int(round(cxe - (w - 1) / 2.0))
        for i in range(w):
            x = x0 + i
            p.set(x, top, "n", False)
            if i % 2 == 0:
                p.set(x, top - 1, "n", False)
        # 바깥쪽으로 치켜 올라간 끝
        ox = x0 + (w if sgn > 0 else -1)
        p.set(ox, top - 1, "n", False)
        p.set(ox + sgn, top - 2, "n", False)
        p.set(x0 + w // 2, top, "S", False)
        p.set(x0 + (1 if sgn < 0 else w - 2), top, "S", False)
    return p, (0, 0)


def stud_pair():
    """눈썹 피어싱: 눈썹 끝 위아래의 은 구슬 둘."""
    p = Pix()
    p.set(0, 0, "H", False)
    p.set(1, 0, "D", False)
    p.set(0, 3, "S", False)
    p.set(1, 3, "D", False)
    return p, (0.5, 1.5)


def nose_stud():
    """코 피어싱: 콧방울의 은 구슬."""
    p = Pix()
    p.set(0, 0, "H", False)
    p.set(1, 0, "s", False)
    p.set(0, 1, "D", False)
    p.set(1, 1, "D", False)
    return p, (0.5, 0.5)


def lip_ring():
    """입술 피어싱: 아랫입술에 걸린 작은 은 고리."""
    p = Pix()
    p.set(1, 0, "H", False)
    p.set(0, 1, "S", False)
    p.set(2, 1, "s", False)
    p.set(1, 2, "D", False)
    return p, (1, 0.5)


# ================================================================ 머리

def headband(w):
    """금속 머리띠: 머리 위를 넘는 은빛 아치."""
    p = Pix()
    w = int(round(w))
    rise = max(3.0, w * 0.2)
    for x in range(w):
        e = (x - (w - 1) / 2.0) / ((w - 1) / 2.0)
        y = round(-rise * (1 - e * e))
        p.set(x, y, "H" if abs(e) < 0.55 else "S")
        p.set(x, y + 1, "S" if abs(e) < 0.55 else "s")
        if abs(e) > 0.6:
            y2 = round(-rise * (1 - min(1.0, abs(e) + 2.0 / (w - 1)) ** 2))
            for yy in range(y, y2 + 2):
                p.set(x, yy, "s")
    c = (w - 1) // 2
    for dx in (-3, 0, 3):
        p.set(c + dx, round(-rise * (1 - (dx / ((w - 1) / 2.0)) ** 2)), "W", False)
    return p, ((w - 1) / 2.0, 0)


def hairclaw():
    """헤어집게: 뒤통수의 거북 무늬 집게. 둥근 등에 밝은 빛줄과 짙은 얼룩, 가운데 은빛 용수철 핀, 아래로 길고 짧은 이빨이 번갈아."""
    p = Pix()
    _rows(p, [
        "...UUUUUUU...",
        ".UUWWUTTTTTT.",
        "UTTTXuTTTuTTu",
        "TTuTTTSTTXuTT",
        "TXuTTuTTTTTuu",
        "uTuuTXuTuuTuX",
        "T.T.T.T.T.T.T",
        "u.u.u.u.u.u.u",
        "u...u...u...u",
    ], 0, -1)
    return p, (6, 3.5)


def bobbypin():
    """실핀: 머리카락 위의 가는 검은 핀. 윗다리는 매끈하고 아랫다리는 올록볼록, 끝에는 둥근 마감."""
    p = Pix()
    for x in range(8):
        p.set(x, 0, "h" if x in (1, 2) else "B", False)
        if x > 0:
            p.set(x, 1, "n" if x % 2 else "b", False)
    p.set(8, 0, "H", False)
    p.set(8, 1, "s", False)
    return p, (4, 0.5)


def snapclip():
    """똑딱핀: 볼록한 분홍 세모 핀. 위는 빛, 가운데 홈, 아래는 그늘, 뾰족한 쪽 끝은 은빛 쇠."""
    p = Pix()
    for x in range(8):
        hgt = 1 if x < 2 or x > 6 else 2
        for y in range(-hgt + 1, hgt):
            p.set(x, y, "I" if y <= 0 else "i")
    for x in range(3, 6):
        p.set(x, 0, "i", False)
    p.set(1, 0, "W", False)
    p.set(2, -1, "W", False)
    p.set(3, -1, "W", False)
    p.set(7, 0, "S")
    return p, (4, 0)


# ================================================================ 몸

def navel_pierce():
    p = Pix()
    p.set(0, 0, "H")
    p.set(0, 1, "s", False)
    p.set(0, 2, "s", False)
    p.disc(0, 3.6, 1.0, "C")
    p.set(0, 3, "W", False)
    return p, (0, 1)


def patch_square(n=6):
    """니코틴 패치: 살색 네모 + 모서리 들뜸."""
    p = Pix()
    p.rect(0, 0, n - 1, n - 1, "P")
    p.rect(1, n - 1, n - 1, n - 1, "p", False)
    p.rect(n - 1, 1, n - 1, n - 1, "p", False)
    p.set(0, 0, "E", False)
    p.set(1, 0, "E", False)
    p.set(0, 1, "E", False)
    p.rect(2, 2, n - 3, 2, "q", False)
    p.rect(2, 4, n - 4, 4, "q", False)
    return p, ((n - 1) / 2.0, (n - 1) / 2.0)


def patch_rect():
    """진통제 패치: 투명한 직사각형 + 인쇄 줄."""
    p = Pix()
    p.rect(0, 0, 9, 6, "P")
    p.rect(1, 1, 8, 5, "E", False)
    p.rect(2, 2, 7, 2, "q", False)
    p.rect(2, 4, 5, 4, "q", False)
    p.rect(1, 6, 9, 6, "p", False)
    p.set(8, 4, "R", False)
    return p, (4.5, 3)


def cgm():
    """연속혈당측정기: 흰 원반 + 가운데 센서."""
    p = Pix()
    p.disc(3, 3, 3.3, "E")
    p.disc(3, 3, 1.6, "e", False)
    p.set(3, 3, "D", False)
    p.set(1, 1, "W", False)
    p.set(2, 1, "W", False)
    p.set(4, 5, "e", False)
    p.set(5, 4, "e", False)
    return p, (3, 3)


def insulin_pump():
    """인슐린 펌프: 허리에 찬 본체 + 관 + 주입 세트."""
    p = Pix()
    p.rect(0, 0, 9, 5, "D")
    p.rect(0, 0, 9, 0, "s")
    p.rect(1, 1, 5, 4, "n", False)
    p.rect(1, 1, 5, 2, "t", False)
    p.set(2, 1, "C", False)
    p.set(3, 3, "c", False)
    p.set(7, 2, "H", False)
    p.set(8, 2, "H", False)
    p.set(7, 4, "R", False)
    # 관
    for i, (x, y) in enumerate([(10, 3), (11, 4), (12, 5), (12, 6), (11, 7), (10, 8), (9, 9)]):
        p.set(x, y, "e" if i % 2 == 0 else "E", False)
    p.disc(8, 10.5, 1.6, "E")
    p.set(8, 10, "s", False)
    return p, (5, 3)


def ecg_pads(spread):
    """심전도 패드: 가슴 위 흰 원반 셋 + 금속 똑딱이."""
    p = Pix()
    s = int(round(spread))
    for (cx, cy) in ((-s, 0), (s, 0), (int(s * 1.1), int(s * 2.3))):
        p.disc(cx, cy, 2.3, "E")
        p.set(cx, cy, "s", False)
        p.set(cx, cy - 1, "H", False)
        p.set(cx - 1, cy + 2, "e", False)
        p.set(cx + 1, cy + 2, "e", False)
    return p, (0, 0)


def mag_discs():
    """자석 치료 패치: 살색 테이프 위 붉은 자석 알 셋."""
    p = Pix()
    for cx in (0, 7, 14):
        p.disc(cx + 2, 2, 2.3, "P")
        p.disc(cx + 2, 2, 1.0, "R", False)
        p.set(cx + 2, 1, "I", False)
        p.set(cx + 3, 3, "r", False)
    return p, (9, 2)


def phone():
    """검사복 주머니 위로 삐져나온 휴대폰 (뒷면): 왼쪽 위 카메라 섬에 렌즈 둘과 플래시, 옆면은 빛 받은 테."""
    p = Pix()
    _rows(p, [
        "hhhhhhB",
        "hnnnBBb",
        "hnDnBBb",
        "hnnnYBb",
        "hncnBBb",
        "hnnnBBb",
        "hBBBBBb",
        "hBBBBBb",
        "hBBBBBb",
        "hBBBBBb",
    ])
    for (x, y) in ((1, 1), (2, 1), (3, 1), (1, 2), (2, 2), (3, 2), (1, 3), (2, 3), (3, 3), (4, 3), (1, 4), (2, 4), (3, 4), (1, 5), (2, 5), (3, 5)):
        p.plain.add((x, y))
    # 주머니 선 (아래쪽을 가림)
    p.rect(-2, 7, 8, 7, "K", False)
    p.rect(-2, 8, 8, 9, (150, 196, 190, 255), False)
    return p, (3, 6)


# ================================================================ 2026-12-30 추가 (사용자: "악세서리 종류 추가") — 도안·이름·자리는 Claude

def earbud(view, side_out):
    """무선 이어폰: 귓구멍에 꽂힌 흰 머리에서 아래로 내려온 짧은 기둥. side_out = 바깥쪽이 +1(화면 오른쪽) / -1."""
    p = Pix()
    s = side_out
    p.set(0, 0, "W")
    p.set(s, 0, "E")
    p.set(0, 1, "E")
    p.set(s, 1, "e")
    p.set(s, 1, "s", False)          # 스피커 망
    p.set(0, 2, "W")
    p.set(0, 3, "E")
    p.set(0, 4, "e")
    return p, (s * 0.5, 0.5)


def fitband(w, view):
    """활동량 밴드: 얇은 분홍 고무 띠에 길쭉한 검은 화면 (스마트워치보다 가늘고 작음)."""
    p = Pix()
    for x, e in _band_cols(w):
        p.set(x, 0, "I" if e < 0.6 else "i")
        p.set(x, 1, "i")
    cx = (w - 1) / 2.0
    if view == "front":
        x0 = int(round(cx - 2.5))
        p.rect(x0, -1, x0 + 5, 2, "b")
        p.rect(x0 + 1, 0, x0 + 4, 1, "n", False)
        p.set(x0 + 1, 0, "C", False)      # 걸음 수 숫자 느낌
        p.set(x0 + 2, 0, "c", False)
        p.set(x0 + 1, 1, "c", False)
        p.set(x0 + 4, 1, "R", False)      # 심박 불빛
        p.set(x0, -1, "h")
    else:
        p.set(cx, 0, "H")                 # 똑딱 잠금
        p.set(cx, 1, "s")
        for x in (int(cx) - 2, int(cx) + 2):
            if 0 <= x < w:
                p.set(x, 0, "i", False)
    return p, (cx, 0.5)


def binyeo():
    """은비녀: 쪽 진 머리를 비스듬히 가로지르는 은 막대, 머리에는 금 장식과 붉은 산호 알."""
    p = Pix()
    _rows(p, [
        ".YG............",
        "YRrGHHH........",
        "GrRgSSsHHHH....",
        ".Gg....sssSHHHS",
        "...........ssss",
    ])
    p.set(1, 1, "I", False)
    return p, (7, 2)


def septum():
    """코걸이: 코 가운데(비중격)에 건 은 말굽 고리, 양 끝에 작은 구슬."""
    p = Pix()
    p.set(-1, 0, "W", False)
    p.set(1, 0, "H", False)
    p.set(-1, 1, "S", False)
    p.set(1, 1, "D", False)
    p.set(0, 2, "D", False)
    return p, (0, 0)


def pocket_keys():
    """검사복 주머니에 넣은 열쇠 꾸러미: 은 고리 윗부분이 주머니 위로 나오고, 금빛 열쇠 하나가 주머니 밖으로 늘어짐."""
    p = Pix()
    # 고리 (아래 절반은 주머니 속)
    _rows(p, [
        "..SHS",
        ".H...s",
        ".S...s",
    ])
    # 주머니 선과 검사복 천
    p.rect(-2, 3, 10, 3, "K", False)
    p.rect(-2, 4, 10, 5, (150, 196, 190, 255), False)
    # 고리에 걸려 밖으로 늘어진 열쇠: 구멍 뚫린 둥근 손잡이, 자루, 이 두 개
    for (x, y, c) in ((6, 2, "Y"), (5, 3, "Y"), (7, 3, "G"), (6, 4, "G"), (6, 5, "G"), (6, 6, "G"), (7, 6, "g"), (6, 7, "G"), (6, 8, "G"), (7, 8, "g"), (6, 9, "g")):
        p.set(x, y, c)
    p.set(6, 3, "o", False)
    return p, (4, 2)


def hotpack():
    """붙이는 핫팩: 흰 부직포 주머니에 빨간 불꽃 그림과 인쇄 줄. 속에 든 것은 쇳가루."""
    p = Pix()
    _rows(p, [
        ".EEEEEE.",
        "EWWEEEEe",
        "EWEERREe",
        "EEERRrEe",
        "EERGRrEe",
        "EERYGrEe",
        "EEErrEEe",
        "EqqqqqEe",
        "EEqqqEee",
        ".eeeeee.",
    ])
    return p, (3.5, 4.5)


def tattoo(w, h_, seed):
    """(옛 그림, 견본 비교용) 큰 검은 문신: 좌우 대칭 덩굴 무늬 (외곽선 없음)."""
    p = Pix()
    ink = (38, 46, 58, 235)
    w, h_ = int(w), int(h_)
    half = w // 2
    for y in range(h_):
        t = y / max(1, h_ - 1)
        env = math.sin(math.pi * min(1.0, t * 1.08)) ** 0.7          # 위아래로 가늘어짐
        reach = max(1, int(round(half * env)))
        for x in range(reach + 1):
            v = math.sin(x * 1.25 + y * 0.9 + seed) + math.cos(y * 0.62 - x * 0.5 + seed * 2.0)
            if x == 0 or v > 0.05:
                p.set(half + x, y, ink, False)
                p.set(half - x, y, ink, False)
    # 가운데 줄기와 빈 무늬
    for y in range(2, h_ - 2, 4):
        p.c.pop((half + 1, y), None)
        p.c.pop((half - 1, y), None)
    return p, (half, h_ / 2.0)


INK = (38, 46, 58, 235)
INK_MID = (38, 46, 58, 175)        # 한 번 더 풀어 넣은 잉크 (회색 음영)
INK_WASH = (38, 46, 58, 105)       # 옅게 번진 음영: 살빛이 비침
INK_RED = (168, 38, 50, 235)
INK_RED_L = (204, 70, 74, 235)
INK_RED_WASH = (190, 52, 60, 120)
INK_GREEN = (40, 82, 62, 235)
INK_GREEN_L = (70, 120, 84, 235)
INK_BLUE = (44, 78, 128, 235)
INK_BLUE_WASH = (58, 100, 150, 125)
# 문신 글자 그림에 쓰는 글자: K 짙은 선, m 회색, w 옅은 음영, R 빨강, r 밝은 빨강, p 옅은 빨강, G 초록, g 밝은 초록, B 파랑, b 옅은 파랑
TAT_COLS = {"K": INK, "m": INK_MID, "w": INK_WASH, "R": INK_RED, "r": INK_RED_L, "p": INK_RED_WASH, "G": INK_GREEN, "g": INK_GREEN_L,
            "B": INK_BLUE, "b": INK_BLUE_WASH}


def sleeve(w, seed=0):
    """아래팔을 감싼 블랙워크 문신: 굵은 띠, 톱니, 마름모 줄, 회색 띠, 바둑 무늬가 층층이 (외곽선 없음).
    폭 w 칸으로 그리고, 굽는 쪽에서 팔 모양대로 다시 오려 냄. seed 가 홀수면 층 순서를 뒤집어 좌우 팔이 똑같지 않게."""
    p = Pix()
    w = max(4, int(w))
    tiers = ["fade", "solid", "solid", "gap", "saw", "solid", "gap", "dia_a", "dia_b", "dia_a", "gap",
             "solid", "grey", "solid", "gap", "chk_a", "chk_b", "gap", "solid", "fade"]
    if seed % 2:
        tiers = tiers[::-1]
    ph = seed % 4
    for y, kind in enumerate(tiers):
        for x in range(w):
            k = (x + ph) % 4
            col = None
            if kind == "solid":
                col = INK
            elif kind == "fade":
                col = INK_WASH
            elif kind == "grey":
                col = INK_MID if k % 2 else INK_WASH
            elif kind == "saw":
                col = INK if k % 2 == 0 else None
            elif kind == "dia_a":
                col = INK if k == 1 else None
            elif kind == "dia_b":
                col = INK if k in (0, 1, 2) else None
            elif kind == "chk_a":
                col = INK if k % 2 == 0 else INK_WASH
            elif kind == "chk_b":
                col = INK if k % 2 == 1 else INK_WASH
            if col:
                p.set(x, y, col, False)
    return p, (w / 2.0, len(tiers) / 2.0)


def wings(W=15, H=26):
    """등의 큰 날개 문신: 어깨뼈에서 허리 쪽으로 늘어진 한 쌍. 위쪽 굵은 뼈대 아래로 덮깃 한 줄, 그 아래로 긴 깃 다섯 장이
    바깥으로 갈수록 길어짐. 깃 속은 옅게 번진 음영이라 살빛이 비침 (외곽선 없음). 가운데(등골) 한 칸은 비움.
    W = 날개 한 짝의 폭(칸), H = 높이(칸)."""
    p = Pix()
    fx, fy = W / 13.0, H / 23.0

    def sc(pts):
        return [(x * fx, y * fy) for x, y in pts]

    tips = sc([(2.4, 22.6), (5.0, 18.6), (7.5, 15.0), (10.0, 11.6), (12.2, 8.6)])          # 깃 끝 (바깥 → 등골)
    notch = sc([(3.9, 17.6), (6.4, 14.0), (8.9, 10.6), (11.3, 7.8)])                       # 깃 사이 홈
    poly = sc([(12.7, 4.0), (11.0, 1.4), (8.0, 0.0), (4.0, 0.2), (1.2, 1.8), (0.0, 5.0), (0.0, 14.0), (0.9, 19.0)])
    for i, t in enumerate(tips):
        poly.append(t)
        if i < len(notch):
            poly.append(notch[i])
    cells = _poly_cells(poly, W, H, fill=0.45)

    def inside(x, y):
        return 0 <= x < W and 0 <= y < H and cells[y, x]

    art = {}
    for y in range(H):
        for x in range(W):
            if cells[y, x]:
                edge = not all(inside(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                art[(x, y)] = INK if edge else INK_WASH
    bone = int(round(3 * fy))                           # 이 줄까지가 뼈대
    # 깃 사이 금: 홈에서 뼈대까지 살짝 바깥으로 기울어 올라감
    for (nx, ny), bx in zip(notch, (2.6 * fx, 5.2 * fx, 7.8 * fx, 10.4 * fx)):
        n = int(ny - bone - 1) * 2
        for i in range(n + 1):
            t = i / float(max(1, n))
            q = (int(math.floor(nx + (bx - nx) * t + 0.5)), int(math.floor(ny + (bone + 1.0 - ny) * t)))
            if q in art:
                art[q] = INK
    # 뼈대(짙은 회색)와 덮깃 한 줄(작은 반달이 나란히)
    for (x, y) in list(art):
        if art[(x, y)] is INK_WASH and y <= bone:
            art[(x, y)] = INK_MID
    for x in range(1, W - 1):
        if (x, bone + 1) in art and art[(x, bone + 1)] is not INK:
            art[(x, bone + 1)] = INK if x % 3 == 1 else INK_MID
        if (x, bone + 2) in art and art[(x, bone + 2)] is INK_WASH and x % 3 == 0:
            art[(x, bone + 2)] = INK_MID
    for (x, y), col in art.items():
        p.set(x - W, y, col, False)
        p.set(W - x, y, col, False)
    return p, (0, H / 2.0)


def dagger():
    """정강이의 단검 문신: 둥근 자루 끝, 감은 손잡이, 양쪽으로 휜 날밑, 가운데 홈이 있는 곧은 날, 끝에 붉은 방울 (외곽선 없음)."""
    p = Pix()
    rows = [
        "...K...",
        "..KwK..",
        "...K...",
        "..KKK..",
        "...K...",
        "..KKK..",
        "K..K..K",
        "KKKKKKK",
        ".KKwKK.",
        "..KwK..",
        "..KwK..",
        "..KwK..",
        "..KwK..",
        "..KwK..",
        "..KwK..",
        "..KwK..",
        "..KwK..",
        "...K...",
        "...K...",
        ".......",
        "...R...",
        "..RrR..",
        "...R...",
    ]
    _stamp(p, rows, 0, 0, cols=TAT_COLS)
    return p, (3, 11)


def butterfly():
    """허리의 나비 문신: 좌우로 펼친 날개(옅은 음영 속에 붉은 점), 가운데 몸통과 더듬이 (외곽선 없음)."""
    p = Pix()
    half = [            # x=0 이 바깥, x=6 이 몸통 옆
        ".KKKK..",
        "KwwwwK.",
        "KwRwwwK",
        "KwwwmwK",
        ".KwwwmK",
        "..KKKK.",
        ".KKwwK.",
        "KwRwmK.",
        "KwwwK..",
        ".KKK...",
    ]
    for y, row in enumerate(half):
        for x, ch in enumerate(row):
            if ch in TAT_COLS:
                p.set(x - 7, y, TAT_COLS[ch], False)
                p.set(7 - x, y, TAT_COLS[ch], False)
    for y in range(1, 9):
        p.set(0, y, INK, False)
    p.set(0, 0, INK, False)
    for sx in (-1, 1):                    # 더듬이
        p.set(sx, -1, INK, False)
        p.set(sx * 2, -2, INK, False)
        p.set(sx * 3, -2, INK, False)
    return p, (0, 4.5)


def heart_banner():
    """허벅지의 붉은 하트 문신: 검은 선으로 두른 붉은 하트에 빈 리본이 가로지름. 리본 양 끝은 갈라져 나부낌 (외곽선 없음)."""
    p = Pix()
    rows = [
        "...KKK...KKK...",
        "..KRrRK.KRRRK..",
        ".KRrrRRKRRRRRK.",
        ".KRrRRRRRRRRRK.",
        "KKKKKKKKKKKKKKK",
        "K.w.........w.K",
        "KK.w.......w.KK",
        ".KKKKKKKKKKKKK.",
        "..KRRRRRRRRRK..",
        "...KRRRRRRRK...",
        "....KRRRRRK....",
        ".....KRRRK.....",
        "......KRK......",
        ".......K.......",
    ]
    _stamp(p, rows, 0, 0, cols=TAT_COLS)
    return p, (7, 6.5)


def lotus():
    """가슴 가운데의 연꽃 문신: 곧게 선 가운데 꽃잎과 양옆으로 벌어진 꽃잎들(끝은 옅은 분홍), 아래 받침과 늘어진 점 장식 (외곽선 없음)."""
    p = Pix()
    half = [            # x=0 이 바깥, x=7 이 가운데 줄
        ".......K",
        "......Kp",
        "......Kp",
        "...K.Kpw",
        "..KpKKww",
        "..KppKww",
        "K.KpwwKw",
        "KKKKwwKw",
        "KppwKwKw",
        ".KwwwKKK",
        "..KKKKK.",
        ".......K",
        ".....K..",
        ".......K",
        ".......m",
    ]
    for y, row in enumerate(half):
        for x, ch in enumerate(row):
            if ch in TAT_COLS:
                p.set(x - 7, y, TAT_COLS[ch], False)
                p.set(7 - x, y, TAT_COLS[ch], False)
    return p, (0, 6)


def tribal(w, seed=0):
    """위팔을 두르는 트라이벌 띠: 위는 오른쪽으로, 아래는 왼쪽으로 누운 상어 이빨 무늬 두 줄, 그 사이 살빛 틈에 점 (외곽선 없음)."""
    p = Pix()
    w = max(5, int(w))
    tile = [
        "K...",
        "KK..",
        "KKK.",
        "KKKK",
        ".m..",
        "KKKK",
        ".KKK",
        "..KK",
        "...K",
    ]
    for x in range(w):
        tx = (x + seed) % 4
        for y, row in enumerate(tile):
            ch = row[tx]
            if ch in TAT_COLS:
                p.set(x, y + 1, TAT_COLS[ch], False)
    return p, (w / 2.0, 5)


# 제비 실루엣 (왼쪽을 봄, 칸 좌표): 부리 → 머리 → 위 날개(뒤로 젖힘) → 꼬리 위 갈래 → 홈 → 아래 갈래 → 아래 날개 → 배
SWALLOW_POLY = [(0, 5.6), (1.6, 4.5), (3.6, 4.2), (6.0, 4.4), (12.6, 0.0), (9.6, 5.0), (12.4, 5.6),
                (17.0, 3.8), (14.0, 6.6), (17.0, 9.4), (12.0, 7.6), (9.4, 7.4), (12.0, 11.6), (6.0, 7.6),
                (3.4, 7.4), (1.6, 6.6)]


def _poly_cells(poly, w, h, k=8, fill=0.42):
    """다각형을 칸 단위로 찍음 (칸 넓이의 fill 이상 덮이면 칠함)."""
    from PIL import Image, ImageDraw
    im = Image.new("L", (w * k, h * k), 0)
    ImageDraw.Draw(im).polygon([(x * k, y * k) for x, y in poly], fill=255)
    a = np.asarray(im, dtype=np.float32).reshape(h, k, w, k).mean(axis=(1, 3)) / 255.0
    return a >= fill


def _stamp(p, rows, x0, y0, mirror=False, cols=None):
    cols = cols or {"K": INK, "R": INK_RED, "r": INK_RED_L, "G": INK_GREEN}
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in cols:
                p.set(x0 - x if mirror else x0 + x, y0 + y, cols[ch], False)


def swallows(span):
    """가슴 위쪽 양옆에 마주 보는 제비 두 마리 (전통 세일러 문신, 외곽선 없음).
    뾰족한 부리와 붉은 목, 뒤로 젖힌 긴 위 날개, 아래로 내린 날개, 깊게 갈라진 꼬리. 배는 옅은 음영."""
    p = Pix()
    rows = [            # 왼쪽을 보는 제비 (x=0 이 부리)
        "............KK....",
        "...........KKK....",
        ".........KKKK.....",
        "........KKKK.....K",
        "..KKK..KKKKK...KKK",
        ".KK.KKKKKKKKKKKKK.",
        "KKRRKKKKKKKKKKK...",
        "..RRwwKKKKKKKKKK..",
        "...KwwwKKKK..KKKKK",
        "....KKKKKK......KK",
        ".....KKKK.........",
        "......KKK.........",
        ".......KK.........",
    ]
    gap = max(2, int(round(span / 2.0 - 17)))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in TAT_COLS:
                p.set(gap + x, y, TAT_COLS[ch], False)
                p.set(-gap - x, y, TAT_COLS[ch], False)
    return p, (0, 6)


def snake(h_=22):
    """종아리를 감아 오르는 뱀: 짙은 몸통에 초록 마름모 비늘, 세모 머리에 붉은 눈과 갈라진 혀 (외곽선 없음)."""
    p = Pix()
    body = []
    for i in range(int(h_ * 3)):
        y = 5 + i / 3.0
        if y > h_:
            break
        x = 4.0 + 2.6 * math.sin((y - 5) * 2 * math.pi / 11.0)
        r = 1.3 if y < h_ - 5 else 1.3 * (h_ - y) / 5.0 + 0.3      # 꼬리는 가늘게
        body.append((x, y, r))
    for x, y, r in body:
        p.disc(x, y, r, INK, False)
    for i, (x, y, r) in enumerate(body[::3]):
        if r > 0.9:
            p.set(x, y, INK_GREEN_L if i % 2 else INK_GREEN, False)   # 등줄기를 따라 밝고 어두운 비늘이 번갈아
    # 머리 (세모꼴), 눈, 혀
    hx = 4.0
    for dy, half in ((1, 1), (2, 2), (3, 2), (4, 1)):
        for dx in range(-int(half), int(half) + 1):
            p.set(hx + dx, dy, INK, False)
    p.set(hx, 3, INK_GREEN, False)
    p.set(hx - 1, 2, INK_RED_L, False)
    p.set(hx + 1, 2, INK_RED_L, False)
    p.set(hx, 0, INK_RED, False)
    p.set(hx - 1, -1, INK_RED, False)
    p.set(hx + 1, -1, INK_RED, False)
    return p, (4, h_ / 2.0)


def rose(mirror=False):
    """목 옆의 장미: 겹겹이 말린 붉은 꽃잎(밝은 빨강으로 결), 검은 줄기에 초록 잎 두 장과 가시 (외곽선 없음)."""
    p = Pix()
    rows = [
        "..KKKK...",
        ".KRrrRK..",
        "KRrKKrRK.",
        "KrKRRKrK.",
        "KRKrRKRK.",
        "KRrKKrRK.",
        ".KRRRRK..",
        "..KKKK.gG",
        "GG..K.gGG",
        "GgG.KGGG.",
        ".GGGK....",
        "...KK....",
        "....K....",
        "....K....",
    ]
    _stamp(p, rows, 8 if mirror else 0, 0, mirror=mirror, cols=TAT_COLS)
    return p, (4, 7)


def denture():
    """틀니: 분홍 잇몸에 가지런한 위아래 치아."""
    p = Pix()
    W = 15
    p.rect(1, 0, W - 2, 2, "F")
    p.rect(0, 1, W - 1, 2, "F")
    p.rect(2, 0, W - 3, 0, "I", False)
    for x in range(1, W - 1):
        p.set(x, 3, "Z")
        p.set(x, 4, "Z")
        p.set(x, 5, "z")
    for x in range(2, W - 1, 2):
        p.set(x, 4, "z", False)
        p.set(x, 5, (188, 180, 160), False)
    # 벌어진 입 사이
    for x in range(2, W - 2):
        p.set(x, 8, "z")
        p.set(x, 9, "Z")
        p.set(x, 10, "Z")
    for x in range(3, W - 2, 2):
        p.set(x, 9, "z", False)
    p.rect(1, 11, W - 2, 12, "F")
    p.rect(2, 13, W - 3, 13, "f")
    p.rect(2, 12, W - 3, 12, "f", False)
    # 양쪽 경첩 (잇몸 연결)
    p.rect(0, 3, 0, 10, "f")
    p.rect(W - 1, 3, W - 1, 10, "f")
    p.set(0, 6, "F", False)
    p.set(W - 1, 6, "F", False)
    p.rect(1, 6, W - 2, 7, (96, 36, 48, 255), False)
    return p, (7, 6.5)


def beard_ring():
    """수염 링: 수염 타래에 끼운 금 고리 (105번처럼 수염이 긴 캐릭터)."""
    p = Pix()
    p.rect(0, 0, 4, 0, "Y")
    p.rect(0, 1, 4, 1, "G")
    p.rect(0, 2, 4, 2, "g")
    p.set(1, 0, "W")
    p.set(4, 2, "o")
    return p, (2, 1)


def hair_cuff():
    """헤어 커프: 머리 타래를 감싼 은 띠, 가운데 청록 알."""
    p = Pix()
    p.rect(0, 0, 4, 0, "H")
    p.rect(0, 1, 4, 1, "S")
    p.rect(0, 2, 4, 2, "s")
    p.set(1, 0, "W")
    p.set(2, 1, "c")
    return p, (2, 1)


def rib_coin():
    """갈비뼈 사이에 낀 동전 (106번 해골: 주머니가 없어 갈비뼈 안에 넣고 다님)."""
    p = Pix()
    p.disc(2, 2, 2.2, "S")
    p.rect(1, 1, 3, 3, "H")
    p.set(1, 1, "W")
    p.set(2, 2, "s", False)
    p.set(3, 3, "S", False)
    p.set(3, 4, "s")
    p.set(4, 3, "s")
    return p, (2, 2)


def rib_key():
    """갈비뼈에 걸어 둔 열쇠: 둥근 손잡이를 뼈에 걸고 아래로 늘어짐."""
    p = Pix()
    p.ring(2, 2, 2.0, "G", thick=1.2)
    p.set(1, 0, "Y")
    p.set(2, 0, "Y")
    p.rect(2, 4, 2, 9, "G")
    p.set(2, 9, "g")
    p.set(3, 7, "g")
    p.set(3, 9, "g")
    p.set(3, 8, "o", False)
    return p, (2, 0)


def rib_phone():
    """갈비뼈 안에 세워 둔 휴대폰 (주머니 선 없는 통짜 그림)."""
    p = Pix()
    p.rect(0, 0, 6, 11, "b")
    p.rect(1, 1, 5, 10, "n", False)
    p.rect(1, 1, 5, 4, "d", False)
    p.set(1, 1, "h", False)
    p.set(2, 1, "h", False)
    p.set(3, 0, "h", False)
    p.set(5, 2, "t", False)
    p.set(3, 9, "c", False)
    return p, (3, 6)


def _rows(p, rows, ox=0, oy=0, outline=True):
    """글자 그림을 그대로 찍음 (PAL 의 글자, '.' 은 빈칸)."""
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                p.set(ox + x, oy + y, ch, outline)


def shuriken():
    """통나무에 박힌 수리검 (116번 닌자가 변신술을 쓰고 남긴 통나무): 네 날 표창, 가운데 구멍."""
    p = Pix()
    _rows(p, [
        "....W....",
        "....HS...",
        "...HSS...",
        "WHHHSsS..",
        ".SSSdSSS.",
        "..SsSHHHs",
        "...SSH...",
        "...SH....",
        "....s....",
    ])
    return p, (4, 4)


def kunai():
    """통나무에 박힌 쿠나이: 고리 손잡이 + 감은 자루 + 마름모 날 (날끝이 나무에 박혀 있음)."""
    p = Pix()
    _rows(p, [
        ".SSS.",
        ".S.S.",
        ".SSS.",
        "..B..",
        "..h..",
        "..B..",
        ".HSs.",
        "WHSss",
        "HHSss",
        ".HSs.",
        "..S..",
    ])
    return p, (2, 8)


def tail_ring(w, vertical=False):
    """꼬리 링 (117번 뱀 하반신): 꼬리를 한 바퀴 감은 금 띠, 가운데 붉은 알. w = 꼬리 굵기(칸).
    가로 띠는 가운데가 살짝 처지게(둥근 꼬리를 감은 모양), vertical 이면 세로로 선 띠(옆으로 누운 꼬리)."""
    p = Pix()
    w = max(4, int(round(w)))
    half = (w - 1) / 2.0
    deep = 1
    mid = int(round(half))
    for x in range(w):
        e = abs(x - half) / max(1.0, half)
        bow = int(round(deep * (1.0 - e * e)))
        cols = ("Y" if e < 0.55 else "G", "G" if e < 0.8 else "g", "g" if e < 0.8 else "o")
        for i, c in enumerate(cols):
            if vertical:
                p.set(bow + i, x, c)
            else:
                p.set(x, bow + i, c)
    for d in (-1, 0, 1):
        c = "R" if d == 0 else "r"
        if vertical:
            p.set(deep + 1, mid + d, c, False)
        else:
            p.set(mid + d, deep + 1, c, False)
    hx = int(round((w - 1) * 0.28))
    hb = int(round(deep * (1.0 - (abs(hx - half) / max(1.0, half)) ** 2)))
    if vertical:
        p.set(hb, hx, "W", False)
        p.set(hb, hx + 1, "W", False)
        return p, (deep + 1.0, half)
    p.set(hx, hb, "W", False)
    p.set(hx + 1, hb, "W", False)
    return p, (half, deep + 1.0)


SLIME_FILM = (255, 214, 190, 120)       # 물건을 감싼 점액 방울 (118번): 속이 비치는 옅은 살구색
SLIME_RIM = (255, 240, 228, 235)
SLIME_EDGE = (214, 120, 92, 215)
SLIME_INK = (128, 62, 48, 255)


def _slime_tint(col, k=0.14):
    rgb = PAL[col] if isinstance(col, str) else col[:3]
    return tuple(int(round(rgb[i] * (1.0 - k) + (248, 176, 140)[i] * k)) for i in range(3)) + (255,)


def slime_blob(kind):
    """점액 속에 떠 있는 물건 (118번 슬라임): 동전·열쇠·옷핀이 방울에 싸여 몸속에 박혀 있음.
    방울은 그림 속 물방울처럼 흰 테(왼쪽 위)와 짙은 살구색 테(오른쪽 아래), 물건은 갈색 외곽선."""
    inner = Pix()
    if kind == "coin":
        inner.disc(0, 0, 2.2, "S")
        inner.rect(-1, -1, 1, 1, "H")
        inner.set(-1, -1, "W")
        inner.set(0, 0, "s")
        inner.set(1, 2, "D")
        inner.set(2, 1, "D")
    elif kind == "key":
        inner.ring(0, -3, 2.0, "G", thick=1.2)
        inner.set(-1, -5, "Y")
        inner.rect(0, -1, 0, 4, "G")
        inner.set(1, 2, "g")
        inner.set(1, 4, "g")
    else:       # 옷핀
        inner.rect(-3, -1, 3, -1, "S")
        inner.rect(-3, 1, 2, 1, "s")
        inner.set(-4, 0, "D")
        inner.set(-3, 0, "H")
        inner.rect(3, -2, 4, 0, "D")
        inner.set(4, -1, "H")
        inner.set(3, 1, "D")
    r = 6.0 if kind != "coin" else 5.0
    p = Pix()
    for y in range(-8, 9):
        for x in range(-8, 9):
            d = math.hypot(x, y)
            if d <= r - 0.6:
                p.set(x, y, SLIME_FILM, False)
            elif d <= r + 0.4:
                p.set(x, y, SLIME_RIM if (x + y) < 1 else SLIME_EDGE, False)
    # 물건 둘레에 갈색 외곽선 (점액 속에서도 또렷하게)
    for (x, y) in list(inner.c):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (x + dx, y + dy) not in inner.c:
                p.set(x + dx, y + dy, SLIME_INK, False)
    for (x, y), col in inner.c.items():
        p.set(x, y, _slime_tint(col), False)
    hx = -int(r * 0.55)
    p.set(hx, hx - 1, (255, 255, 255, 240), False)       # 방울의 반짝임
    p.set(hx - 1, hx, (255, 255, 255, 240), False)
    return p, (0, 0)


LENS_TINT = (255, 122, 170, 185)      # 컬러 렌즈의 분홍빛 테 (맨눈의 짙은 빨강과 구분되게)
LENS_GLINT = (255, 232, 240, 225)
LENS_FILM = (255, 150, 185, 96)


def color_lens(eye_dist):
    """컬러 콘택트렌즈 한 쌍 (107번): 눈동자 둘레의 분홍 테(네 칸짜리 고리) + 반짝이는 점. 가운데(동공)는 비워 둠.
    기준점 = 두 눈동자의 한가운데 (칸 경계에 맞추려고 pivot 을 반 칸 당김)."""
    p = Pix()
    half = int(round(eye_dist / 2.0))
    for sx in (-1, 1):
        x0 = sx * half - 2            # 고리가 차지하는 네 칸의 왼쪽 칸
        for dx, dy in ((1, 0), (2, 0), (0, 1), (3, 1), (0, 2), (3, 2), (1, 3), (2, 3)):
            p.set(x0 + dx, dy - 2, LENS_TINT, False)
        for dx, dy in ((1, 1), (1, 2), (2, 2)):
            p.set(x0 + dx, dy - 2, LENS_FILM, False)      # 옅은 막: 가운데를 눌러도 렌즈가 집히게
        p.set(x0 + 2, -1, LENS_GLINT, False)
    return p, (-0.5, -0.5)


# ================================================================ 배치

# 맞춤 규칙: 기준점에 놓은 뒤 그림을 보고 한 번 더 다듬는 방법
#   skin  = 맨살 위에 온전히 올라가도록 가까운 자리로 밀어 맞춤 (패치·패드·센서)
#   paint = 살 위에만 그려짐 (문신: 속옷·외곽선 위로는 안 보임) + 살이 넓은 쪽으로 맞춤
#   hair  = 머리카락 위에 온전히 올라가도록 맞춤 (핀·집게)
FIT = {
    "nicotine": "skin", "cgm": "skin", "fentanyl": "skin", "magtherapy": "skin", "ecgpad": "skin",
    "motion": "skin", "insulinpump": "skin",
    "tattoo_arm": "paint", "tattoo_back": "paint",
    "tattoo_tribal": "paint", "tattoo_swallow": "paint", "tattoo_snake": "paint", "tattoo_rose": "paint",
    "tattoo_dagger": "paint", "tattoo_butterfly": "paint", "tattoo_heart": "paint", "tattoo_lotus": "paint",
    "bobbypin": "hair", "snapclip": "hair", "hairclaw": "hair", "pearlpin": "hair", "binyeo": "hair",
    "hotpack": "skin",
    "choker": "on_skin",     # 목에 딱 붙는 띠: 긴 머리가 뒷목을 덮으면 뒤쪽은 비움
    "magnail": "nail",       # 손끝 살 위로 조금만 밀어 올림 (손이 주먹·뾰족한 모양이어도 허공에 뜨지 않게)
}
FIT_MIN_ITEM = {"ecgpad": 0.4, "motion": 0.5}          # 여러 조각이거나 자리가 좁은 물건은 기준을 낮춤
# on_skin = 밀지는 않지만 살이 드러난 곳이어야 함 (뒷목 목걸이·귀 뒤 물건이 긴 머리 위에 뜨지 않게)
FIT_BACK = {"necklace": "on_skin", "cross": "on_skin", "dogtag": "on_skin", "pearls": "on_skin", "earbud": "near_skin",
            # near_skin = 뒷모습의 귀 물건: 귀(살)가 바로 곁에 드러나 있어야 함. 긴 머리가 귀를 덮은 뒷모습에서는 머리카락 위에 떠 보여서
            # 그 면에는 안 만듦 (앞에서는 그대로 보임, 2026-12-13 점검)
            "earring": "near_skin", "earring_drop": "near_skin", "earring_chandelier": "near_skin", "earring_heart": "near_skin",
            "earcuff": "near_skin", "cartilage": "near_skin", "hearingaid": "near_skin"}
SNAP_CELLS = {"skin": 5, "paint": 3, "hair": 4, "on_skin": 0, "nail": 3}   # 밀어 맞출 수 있는 최대 거리(칸)
FIT_MIN = {"skin": 0.62, "paint": 0.5, "hair": 0.6, "on_skin": 0.3, "nail": 0.6}   # 이만큼도 못 올라가면 그 자리는 비움
TORSO_HIDE_BELOW = 0.75    # 배·가슴·등의 물건은 옷 틈으로 조각만 비치면 옷 속으로 침
HIDE_BELOW = 0.42                                         # 옷 밖으로 이만큼도 안 보이면 옷 속에 있는 것으로 침


def skin_of(a):
    rgb = a[:, :, :3].astype(int)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    return (r > 170) & (r - b > 35) & (r >= g) & (g >= b - 5) & (g > 110) & (a[:, :, 3] > 0)


def snap_to(mask, target, x, y, reach):
    """그림 조각(mask)을 (x, y) 근처에서 target 위에 가장 많이 올라가는 자리로 옮깁니다.
    충분히 올라가는 자리 가운데 가장 가까운 곳을 고릅니다. (dx, dy, 올라간 비율)"""
    H, W = target.shape
    h, w = mask.shape
    n = float(mask.sum()) or 1.0
    best = (0, 0, -1.0)
    best_cost = None
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            if dx * dx + dy * dy > reach * reach:
                continue
            x0, y0 = x + dx, y + dy
            gx0, gy0, gx1, gy1 = max(0, x0), max(0, y0), min(W, x0 + w), min(H, y0 + h)
            if gx1 <= gx0 or gy1 <= gy0:
                continue
            on = float((mask[gy0 - y0:gy1 - y0, gx0 - x0:gx1 - x0] & target[gy0:gy1, gx0:gx1]).sum()) / n
            # 거의 다 올라가면(97%) 더 멀리 갈 이유가 없음 → 거리 벌점
            cost = -min(on, 0.97) * 1000.0 + (dx * dx + dy * dy) ** 0.5
            if best_cost is None or cost < best_cost:
                best_cost = cost
                best = (dx, dy, on)
    return best


def _wd(L, key, P, default):
    return L.get(key, [default * P, 0])[0] / P


def specs(lms, P):
    """(item_id, anchor, view, Pix, pivot, 기준 좌표, 외곽선 여부) 목록."""
    out = []

    def add(item, anchor, view, made, at=None, dx=0.0, dy=0.0, outline=True, fit=None):
        pz, pivot = made
        L = lms[view]
        key = at or anchor
        if key not in L:
            return
        x, y = L[key][0] + dx * P, L[key][1] + dy * P
        out.append((item, anchor, view, pz, pivot, (x, y), outline, fit or FIT.get(item) or (FIT_BACK.get(item) if view == "back" else None), key))

    F = lms["front"]
    face_w = F["face_w"][0] / P
    eye_dist = abs(F["eye_l"][0] - F["eye_r"][0]) / P
    eye_w = F.get("eye_w", [face_w * 0.2 * P, 0])[0] / P
    eye_h = F.get("eye_h", [eye_w * 0.7 * P, 0])[0] / P
    for view in ("front", "back"):
        L = lms[view]
        cx = L["cx"][0]
        for s in ("r", "l"):
            # 화면에서 바깥쪽 방향 (+1 = 오른쪽)
            out_dir = 1 if L["wrist_" + s][0] > cx else -1
            ww = max(2, int(round(_wd(L, "wrist_w_" + s, P, 9))))
            for item, fn in (("watch", watch), ("smartwatch", smartwatch), ("bracelet", bracelet), ("rosary", rosary), ("medalert", medalert),
                             ("bangle", bangle), ("magbracelet", magbracelet), ("fitband", fitband)):
                add(item, "wrist_" + s, view, fn(ww, view))
            aw = max(2, int(round(_wd(L, "ankle_w_" + s, P, 12))))
            add("anklet", "ankle_" + s, view, anklet(aw, view), outline=False)
            add("anklet_charm", "ankle_" + s, view, anklet_charm(aw, view), outline=False)
            add("anklet_double", "ankle_" + s, view, anklet_double(aw, view), outline=False)
            fgw = _wd(L, "finger_w_" + s, P, 3)
            for item in ("ring", "couplering", "smartring"):
                add(item, "hand_" + s, view, ring(item, fgw), at="finger_" + s)
            nlw = _wd(L, "nail_w_" + s, P, 5)
            add("magnail", "hand_" + s, view, nails(nlw, view), at="nail_" + s, dy=0.3, outline=False)
            add("earring", "ear_" + s, view, hoop(view), dx=out_dir * 0.3, dy=0.5)
            add("earring_drop", "ear_" + s, view, drop_earring(view), dx=out_dir * 0.3, dy=0.5)
            add("earring_chandelier", "ear_" + s, view, chandelier_earring(view), dx=out_dir * 0.3, dy=0.5)
            add("earring_heart", "ear_" + s, view, heart_earring(view), dx=out_dir * 0.3, dy=0.5)
            add("earcuff", "ear_" + s, view, earcuff(), dx=out_dir * 0.4, dy=-3.5)
            add("earbud", "ear_" + s, view, earbud(view, out_dir), dx=-out_dir * 0.3, dy=-2.5)
            add("cartilage", "ear_" + s, view, cartilage(), dx=out_dir * 0.2, dy=-4.5)
            add("hearingaid", "ear_back_" + s, view, hearing_aid(view, out_dir), dx=out_dir * (0.4 if view == "front" else 1.6), dy=-1.0 if view == "front" else 1.0)
            add("bobbypin", "hair_side_" + s, view, bobbypin(), outline=False)
            add("snapclip", "hair_side_" + s, view, snapclip())
            add("pearlpin", "hair_side_" + s, view, pearl_pin(), dy=1.5)
            if view == "back":
                add("motion", "ear_back_" + s, view, motion_patch(), dx=-out_dir * 3.2, dy=3.5)
                add("cgm", "arm_upper_" + s, view, cgm())
            else:
                uw = _wd(L, "arm_upper_w_" + s, P, 7)
                add("nicotine", "arm_upper_" + s, view, patch_square(max(3, min(6, int(uw - 0.6)))))
                add("pocketphone", "hip_" + s, view, phone(), outline=True)
                add("pocketkeys", "hip_" + s, view, pocket_keys(), outline=True)
            uw2 = _wd(L, "arm_upper_w_" + s, P, 7)
            add("tattoo_tribal", "arm_upper_" + s, view, tribal(max(5, int(uw2 * 0.92)), 0 if s == "r" else 3), dy=-1.5, outline=False)
            if view == "back":
                cw = _wd(L, "calf_w_" + s, P, 12)
                add("tattoo_snake", "calf_" + s, view, snake(), outline=False)
            else:
                add("tattoo_rose", "neck_side_" + s, view, rose(mirror=(out_dir < 0)), outline=False)
                add("tattoo_dagger", "calf_" + s, view, dagger(), dy=1.0, outline=False)      # 정강이: 앞에서만 보임 (뱀은 뒤에서만)
            fw = _wd(L, "forearm_w_" + s, P, 10)
            # 팔을 두르는 띠라 팔 폭에 거의 꽉 차게 그리고, 굽는 쪽에서 팔 모양대로 오려 냄
            add("tattoo_arm", "forearm_" + s, view, sleeve(max(4, int(round(fw * 0.95))), 7 if s == "r" else 10), outline=False)
        hbw = _wd(L, "headband_w", P, 40)
        add("headband", "head_top", view, headband(hbw * 0.96))
        if view == "front":
            add("glasses", "face", view, glasses(eye_dist, eye_w, eye_h, face_w), at="eyes", outline=False)
            for gs in ("round", "horn", "aviator"):
                add("glasses_" + gs, "face", view, glasses_style(eye_dist, eye_w, eye_h, face_w, gs), at="eyes", outline=False)
            add("maglash", "eyes", view, lashes(eye_dist, eye_w, eye_h), outline=False)
            add("nosepierce", "nose", view, nose_stud(), outline=False)
            # 코걸이는 콧방울이 아니라 코 한가운데 아래 (코 기준점은 얼굴 폭의 4.5% 만큼 옆에 찍혀 있음)
            add("septum", "nose", view, septum(), dx=-face_w * 0.045, dy=0.4, outline=False)
            add("browpierce", "brow", view, stud_pair(), outline=False)
            add("lippierce", "lip", view, lip_ring(), dx=2.0, dy=1.0, outline=False)
            nw = _wd(L, "neck_w", P, 11)
            add("necklace", "neck", view, necklace(nw, "none", view), dy=1.0, outline=False)
            add("choker", "neck", view, choker(nw * 0.82, view), at="neck_mid", outline=False)
            add("cross", "neck", view, necklace(nw, "cross", view), dy=1.0, outline=False)
            add("dogtag", "neck", view, necklace(nw, "dogtag", view), dy=1.0, outline=False)
            add("pearls", "neck", view, necklace(nw, "pearls", view), dy=1.0, outline=False)
            add("navelpierce", "belly", view, navel_pierce())
            add("hotpack", "belly", view, hotpack(), dy=-7.5)        # 배꼽 위 명치 아래
            add("insulinpump", "belly", view, insulin_pump(), dx=-12, dy=3)
            sw = abs(L["shoulder_l"][0] - L["shoulder_r"][0]) / P
            spread = min(sw * 0.17, 15.0)
            add("ecgpad", "chest", view, ecg_pads(spread), dy=-spread)
            # 제비는 쇄골 아래 (목과 가슴 기준점 사이 42%), 가슴이 낮은 체형에서도 젖꼭지 위로 오지 않게
            sy_ = (L["neck"][1] + (L["chest"][1] - L["neck"][1]) * 0.42 - L["chest"][1]) / P
            add("tattoo_swallow", "chest", view, swallows(sw * 0.62), dy=sy_, outline=False)
            # 연꽃은 가슴뼈 위쪽 한가운데 (목과 가슴 기준점의 가운데): 가슴 굴곡·속옷 선 위
            ly_ = (L["neck"][1] + (L["chest"][1] - L["neck"][1]) * 0.5 - L["chest"][1]) / P
            add("tattoo_lotus", "chest", view, lotus(), dy=ly_, outline=False)
            # 허벅지 기준점은 화면 왼쪽 다리 하나뿐이라 앞에서만 (뒤에서는 같은 자리가 반대쪽 다리)
            add("tattoo_heart", "thigh", view, heart_banner(), dy=2.0, outline=False)
        else:
            nw = _wd(L, "neck_w", P, 11)
            add("necklace", "neck", view, necklace(nw, "none", view), dy=0.5, outline=False)
            add("choker", "neck", view, choker(nw * 0.82, view), at="neck_mid", outline=False)
            add("cross", "neck", view, necklace(nw, "cross", view), dy=0.5, outline=False)
            add("dogtag", "neck", view, necklace(nw, "dogtag", view), dy=0.5, outline=False)
            add("pearls", "neck", view, necklace(nw, "pearls", view), dy=0.5, outline=False)
            add("hairclaw", "hair_back", view, hairclaw())
            add("binyeo", "hair_back", view, binyeo())
            add("hotpack", "spine", view, hotpack(), dy=1.0)         # 허리
            add("fentanyl", "back_upper", view, patch_rect(), dx=-9)
            add("magtherapy", "back_upper", view, mag_discs(), dy=-7)
            add("tattoo_back", "back_upper", view, wings(), dy=-2, outline=False)
            add("tattoo_butterfly", "spine", view, butterfly(), dy=2.0, outline=False)
        # 수염·머리가 아주 긴 캐릭터(105번): 타래마다 손으로 찍어 둔 점에 금속 링 (2026-12-12)
        for k in sorted(L):
            if k.startswith("beard_"):
                add("beardring", k, view, beard_ring())
            elif k.startswith("lock_"):
                add("haircuff", k, view, hair_cuff())
            # 해골(106번): 갈비뼈 안에 넣고 다니는 물건. 손으로 찍어 둔 점 (2026-12-12)
            elif k.startswith("ribcoin_"):
                add("ribcoin", k, view, rib_coin())
            elif k.startswith("ribkey_"):
                add("ribkey", k, view, rib_key())
            elif k.startswith("ribphone_"):
                add("ribphone", k, view, rib_phone())
            # 109번(온몸이 털): 털 위에 그냥 붙이고 온 패치. 검사복 밖으로 보이는 아래팔·종아리에 손으로 찍어 둔 점 (2026-12-13)
            elif k.startswith("furnic_"):
                add("nicotine", k, view, patch_square(6))
            elif k.startswith("furfen_"):
                add("fentanyl", k, view, patch_rect())
            elif k.startswith("furmag_"):
                add("magtherapy", k, view, mag_discs())
            # 107번: 빨간 눈동자 위의 컬러 렌즈. "clens" = 두 눈동자 가운데, "clens_w" = 눈동자 사이 거리 (앞에서만)
            elif k == "clens" and view == "front":
                add("colorlens", k, view, color_lens(_wd(L, "clens_w", P, 16)), outline=False)
            # 116번: 변신술로 바꿔치기한 통나무에 박힌 수리검·쿠나이. 손으로 찍어 둔 점 (2026-12-21)
            elif k.startswith("shuri_"):
                add("shuriken", k, view, shuriken())
            elif k.startswith("kunai_"):
                add("kunai", k, view, kunai())
            # 117번(뱀 하반신): 꼬리를 감은 금 띠. "tail_N" = 띠 한가운데, "tailw_N" = [꼬리 굵기 px, 0 가로 띠 / 1 세로 띠]
            elif k.startswith("tail_"):
                tw = L.get("tailw_" + k[5:], [20 * P, 0])
                add("tailring", k, view, tail_ring(tw[0] / P, vertical=tw[1] > 0))
            # 118번(슬라임): 점액 몸속에 떠 있는 동전·열쇠·옷핀. 손으로 찍어 둔 점
            elif k.startswith("slcoin_"):
                add("slimecoin", k, view, slime_blob("coin"), outline=False)
            elif k.startswith("slkey_"):
                add("slimekey", k, view, slime_blob("key"), outline=False)
            elif k.startswith("slpin_"):
                add("slimepin", k, view, slime_blob("pin"), outline=False)
    return out


# 몸 밖으로 나가도 되는 정도 (귀걸이·머리띠처럼 원래 삐져나오는 물건은 넉넉히)
OFF_BODY_WARN = {"earring": 0.7, "hearingaid": 0.6, "earcuff": 0.6, "cartilage": 0.6, "headband": 0.5,
                 "watch": 0.5, "smartwatch": 0.5, "bracelet": 0.5, "rosary": 0.5, "medalert": 0.5, "anklet": 0.5,
                 "bangle": 0.5, "magbracelet": 0.5, "anklet_charm": 0.5, "anklet_double": 0.5, "earring_drop": 0.7,
                 "earring_chandelier": 0.9, "earring_heart": 0.9, "earbud": 0.6, "fitband": 0.5}


# 원래 몸 밖으로 늘어지는 물건: 옷 입은 그림에서 허공에 있어도 정상
DANGLING = ("earring", "earring_drop", "earring_chandelier", "earring_heart")


# ---- 크기 맞춤 (2026-12-12 사용자: "사이즈 늘어나거나 줄어들어서라도 착용 시킬 수 있으면 착용")
# 자리가 모자라면 같은 그림을 조금씩 줄여(도트 한 칸을 작게) 다시 맞춰 봄. 큰 것부터 시도해 처음 맞는 크기를 씀.
SCALES = (1.0, 0.85, 0.72)
SCALES_BIG = (1.0, 0.85, 0.72, 0.6)      # 큰 그림(등 문신 등)은 더 줄여도 알아볼 수 있음. 작은 물건은 72% 아래로 줄이면 누르기 어려움
BIG_CELLS = 12
NO_TIDY = ("ecgpad",)                    # 여러 조각이 넓게 퍼진 물건: 붙기만 하면 줄이지 않음
# 붙긴 붙어도 이만큼 못 올라가면(가장자리로 삐져나옴) 줄여서 더 잘 올라가는지 봄
TIDY_BELOW = {"skin": 0.8, "hair": 0.8}
# 옷 입은 그림에서 손·팔 자세가 달라 허공에 뜨면: 그 옷 그림에서 손을 다시 찾아 그 자리에 따로 맞춤 (pos_<옷>)
REFIT_SCALES = (1.0, 0.85, 0.72)
# ---- 2026-12-13 전수 점검에서 고친 것들
BANDS = ("watch", "smartwatch", "bracelet", "rosary", "medalert", "bangle", "magbracelet", "fitband", "anklet", "anklet_charm", "anklet_double")
# 손목·발목 띠는 원래 팔다리 폭에 꼭 맞게 그려짐(신체 그림에서는 거의 100% 몸 위). 옷 그림에서 이만큼 넘게 허공이면 자세가 다른 것
BAND_AIR_MAX = 0.40
# 옷 그림에서 허공에 나간 비율이 신체 그림보다 이만큼 넘게 늘면(팔이 한두 칸 옆에 그려짐) 그 옷 그림에 맞춰 살짝 옮겨 봄
NUDGE_AIR = 0.10
# 모자·마스크·후드: 턱 위에서 살이던 곳이 살이 아니게 되거나 머리카락이던 곳이 머리카락 색이 아니게 된 곳. 물건 자리의 이만큼이 그러면 그 옷에서는 가려진 것으로 침
HEAD_CHANGED = 0.40
LIMB_ANCHORS = ("wrist_", "hand_", "ankle_", "forearm_", "arm_upper_", "calf_")
SKIN_ITEMS = ("ring", "couplering", "smartring", "magnail", "earcuff", "earbud", "cartilage", "hearingaid", "motion")   # 옷 그림에서도 살 위에 있어야 하는 물건
LIMB_KEYS = ("wrist_", "hand_", "finger_", "nail_")


def _render_at(pz, pivot, outline, Ps, ax, ay):
    im, org = pz.render(Ps, outline)
    px = org[0] + (pivot[0] + 0.5) * Ps
    py = org[1] + (pivot[1] + 0.5) * Ps
    arr = np.array(im)
    return im, arr, arr[:, :, 3] > 40, int(round(ax - px)), int(round(ay - py))


def _window(mask2d, x, y, shape):
    """큰 그림(mask2d)에서 (x, y) 에 놓인 조각 크기만큼 잘라 옴 (그림 밖은 False)."""
    H, W = mask2d.shape
    h, w = shape
    out = np.zeros((h, w), dtype=bool)
    gx0, gy0, gx1, gy1 = max(0, x), max(0, y), min(W, x + w), min(H, y + h)
    if gx1 > gx0 and gy1 > gy0:
        out[gy0 - y:gy1 - y, gx0 - x:gx1 - x] = mask2d[gy0:gy1, gx0:gx1]
    return out


def _moved(mask2d, dx, dy):
    """mask2d 를 (dx, dy) 만큼 옮긴 것 (밀려 들어온 자리는 False)."""
    out = np.zeros_like(mask2d)
    H, W = mask2d.shape
    ys0, ys1 = max(0, dy), min(H, H + dy)
    xs0, xs1 = max(0, dx), min(W, W + dx)
    if ys1 > ys0 and xs1 > xs0:
        out[ys0:ys1, xs0:xs1] = mask2d[ys0 - dy:ys1 - dy, xs0 - dx:xs1 - dx]
    return out


def face_shift(body, outfit, L, P):
    """옷 그림의 얼굴이 신체 그림보다 얼마나 옮겨 그려졌는지 (dx, dy). 모자·비니·후드·마스크를 쓴 일상복 그림은
    얼굴이 서너 칸 아래에 그려지곤 해서, 신체 그림 기준 자리에 두면 안경이 이마에, 피어싱이 눈썹 위에 얹힘.
    눈 둘레 띠를 옷 그림 위에서 밀어 보며 가장 잘 겹치는 자리를 찾음. 뚜렷하지 않으면 (0, 0)."""
    if not all(k in L for k in ("face_l", "face_r", "eyes")):
        return 0, 0
    fl, fr = L["face_l"][0], L["face_r"][0]
    fw = fr - fl
    ey = L["eyes"][1]
    x0, x1 = int(fl + fw * 0.08), int(fr - fw * 0.08)
    y0, y1 = int(ey - fw * 0.20), int(ey + fw * 0.16)
    H, W = outfit.shape[:2]
    if x1 - x0 < 8 or y1 - y0 < 6 or y0 < 0 or y1 > H:
        return 0, 0
    T = body[y0:y1, x0:x1].astype(int)
    tm = T[:, :, 3] > 0
    if tm.sum() < 0.5 * tm.size:
        return 0, 0

    def score(dx, dy):
        if y0 + dy < 0 or y1 + dy > H or x0 + dx < 0 or x1 + dx > W:
            return None
        S = outfit[y0 + dy:y1 + dy, x0 + dx:x1 + dx].astype(int)
        d = np.abs(S[:, :, :3] - T[:, :, :3]).sum(axis=2)
        d[(S[:, :, 3] > 0) != tm] = 765
        return float(d[tm].mean())

    zero = score(0, 0)
    if zero is None or zero < 60:
        return 0, 0             # 거의 같은 얼굴 (그림마다 한두 픽셀 다른 것은 그대로 둠)
    ry, rx = int(round(P * 7)), int(round(P * 3))
    best = (zero, 0, 0)
    for dy in range(-ry, ry + 1):
        for dx in range(-rx, rx + 1):
            sc = score(dx, dy)
            if sc is not None and sc < best[0]:
                best = (sc, dx, dy)
    if best[0] > zero * 0.5 or abs(best[1]) + abs(best[2]) < P:
        return 0, 0
    return best[1], best[2]


# 붙였다 떼는 물건: 털 위에 붙어 있었다면 떼면서 털이 같이 뽑힘 (109번, build_all 의 bald)
PEEL_ITEMS = ("nicotine", "fentanyl", "motion", "cgm", "insulinpump", "ecgpad", "magtherapy", "hotpack")
POCKET_ITEMS = ("pocketphone", "pocketkeys")            # 검사복 주머니에만 있는 물건: 일상복에서는 안 보임


def build_all(out_dir, lms, P, imgs, covers, overrides=None, skin_fn=None, olms=None, suffix="", skip=None, clear=True, lens=None, bald=None):
    """액세서리를 구워 acc/ 에 저장하고 배치 정보를 돌려줍니다.

    shows[옷] = "full"(다 보임) / "part"(옷에 일부 가림: 가려진 부분을 지운 그림 file_<옷> 사용) / "none"(옷 속)
    pos_<옷>  = 그 옷 그림에서만 쓰는 자리 (손 자세가 신체 그림과 달라 따로 맞춘 경우). 없으면 pos.
    olms[(옷, 면)] = 옷 입은 그림에서 다시 찾은 손목·손·손끝 기준점 (prep_character.outfit_hands)
    suffix = 자리 이름 뒤에 붙일 말 (샴쌍둥이의 둘째 "_b"), skip(자리) 가 참이면 그 자리는 안 만듦, clear=False 면 앞서 구운 그림을 안 지움
    bald = {"fur": 털 찾는 함수, "skin": 맨살 찾는 함수} 이면 털 캐릭터: 떼는 물건(PEEL_ITEMS)이 털 위에 놓였을 때
           뗀 뒤에 남는 맨살 자국 그림을 같이 굽고 항목에 "after" 로 적음 (게임이 뗀 자리에 그림)
    lens(자리) 가 참이면 돋보기 전용: 수염·머리카락에 덮인 자리라 살에 맞추지 않고 기준점에 그대로 놓고,
           어느 옷에서도 안 보이게(shows 모두 "none") 함. 게임에서는 돋보기 속 신체 그림에만 그려짐 (2026-12-12 사용자, 105번)
    """
    acc_dir = os.path.join(out_dir, "acc")
    os.makedirs(acc_dir, exist_ok=True)
    for f in os.listdir(acc_dir) if clear else []:
        if f.endswith(".png"):
            os.remove(os.path.join(acc_dir, f))
    placed = []
    olms = olms or {}
    H, W = imgs[("body", "front")].shape[:2]
    skin_fn = skin_fn or skin_of
    skin = {v: skin_fn(imgs[("body", v)]) for v in ("front", "back")}
    # 외곽선 바로 옆 살은 빼고 맞춤 (패치가 윤곽선에 걸치지 않게)
    skin_in = {v: ndimage.binary_erosion(skin[v], iterations=max(1, int(P * 0.4))) for v in skin}
    hair = {}
    for v in ("front", "back"):
        # 신체 그림의 머리에서 찾음 (일상복 그림으로 찾으면 비니·모자 위에 핀이 꽂히고, 검사복에서는 그 핀이 허공에 뜸)
        st = imgs[("body", v)]
        hm = (st[:, :, 3] > 0) & ~skin_fn(st)
        chin = int(lms[v].get("face_chin", lms[v].get("chin", lms[v]["neck"]))[1])
        hm[chin:] = False
        # 머리카락만 남김: 한두 칸 굵기의 외곽선(민머리 윤곽·귀 테두리)과 얼굴 안의 눈썹은 머리카락이 아님
        # (크기를 줄여 다시 맞추다 보면 핀이 눈썹이나 윤곽선에 붙을 수 있어서 2026-12-12 추가)
        hm = ndimage.binary_opening(hm, iterations=max(3, int(round(P * 1.2))))
        Lv = lms[v]
        if v == "front" and "face_l" in Lv and "face_r" in Lv and "eyes" in Lv:
            fl, fr = Lv["face_l"][0], Lv["face_r"][0]
            brow_top = Lv["eyes"][1] - (fr - fl) * 0.45
            lab, k = ndimage.label(hm)
            for i, sl in enumerate(ndimage.find_objects(lab)):
                if sl[1].start >= fl and sl[1].stop <= fr and sl[0].start >= brow_top:
                    hm[lab == i + 1] = False
        hair[v] = ndimage.binary_erosion(hm, iterations=max(1, int(P * 0.3)))
    report = []
    skipped = []
    pose_drop = set()
    bald_cache = {}
    stats = {"scaled": 0, "refit": 0, "hidden_street": 0, "nudged": 0, "limb_snap": 0, "head_hidden": 0, "sliver_hidden": 0, "ear_covered": 0, "head_moved": 0}
    outfit_fig = {(o, v): imgs[(o, v)][:, :, 3] > 0 for o in ("street", "gown") for v in ("front", "back")}
    outfit_skin = {(o, v): skin_fn(imgs[(o, v)]) for o in ("street", "gown") for v in ("front", "back")}
    body_fig = {v: imgs[("body", v)][:, :, 3] > 0 for v in ("front", "back")}
    # 옷 밖으로 드러난 몸 (손·팔·다리): 띠를 옷 그림에 다시 맞출 때는 옷이 아닌 이곳에 올림
    outfit_bare = {k: outfit_fig[k] & ~covers[k] for k in outfit_fig}
    # 턱 위에서 옷 그림이 가린 곳 = 모자·비니·마스크·후드 (옷이 가린 곳 계산은 턱 아래만 봄).
    # 얼굴은 그림마다 새로 그려져 픽셀 색이 조금씩 다르므로 색 차이가 아니라 "살이던 곳이 아직 살인가, 머리카락이던 곳이 아직 머리카락 색인가"로 봄
    head_base = {}
    head_kept = {}
    # 옷 그림의 얼굴이 옮겨 그려진 만큼 (앞모습만 잼, 뒷모습은 얼굴이 없어 0)
    head_off = {(o, v): (face_shift(imgs[("body", v)], imgs[(o, v)], lms[v], P) if v == "front" else (0, 0))
                for o in ("street", "gown") for v in ("front", "back")}
    for v in ("front", "back"):
        B = imgs[("body", v)]
        hv = hair[v] | (ndimage.binary_dilation(hair[v], iterations=max(1, int(P * 0.3))) & body_fig[v] & ~skin[v])
        chin_y = int(lms[v]["chin"][1])
        pal = []
        if hv.any():
            q = (B[:, :, :3][hv] // 24).astype(int)
            keys, counts = np.unique(q[:, 0] * 10000 + q[:, 1] * 100 + q[:, 2], return_counts=True)
            for kk, c in zip(keys, counts):
                if c >= 0.02 * hv.sum():
                    pal.append((kk // 10000 * 24 + 12, kk // 100 % 100 * 24 + 12, kk % 100 * 24 + 12))
        sk = skin[v].copy(); sk[chin_y:] = False
        hv = hv.copy(); hv[chin_y:] = False
        head_base[v] = (sk, hv)
        for o in ("street", "gown"):
            A = imgs[(o, v)]
            like = np.zeros(hv.shape, bool)
            rgb = A[:, :, :3].astype(int)
            for c in pal:
                like |= np.abs(rgb - np.array(c)).sum(axis=2) <= 36
            like &= outfit_fig[(o, v)] & ~outfit_skin[(o, v)]
            # 한두 칸 어긋난 것은 같은 자리로 봄 (그림마다 귀·앞머리 선이 조금씩 다름). 얼굴이 옮겨 그려졌으면 그만큼 되돌려 겹쳐 봄
            near = max(1, int(round(P * 0.5)))
            hdx, hdy = head_off[(o, v)]
            o_skin = _moved(ndimage.binary_dilation(outfit_skin[(o, v)], iterations=near), -hdx, -hdy)
            o_hair = _moved(ndimage.binary_dilation(like, iterations=near), -hdx, -hdy)
            head_kept[(o, v)] = (sk & o_skin) | (hv & o_hair)
    KO = {"street": "일상복", "gown": "검사복"}

    for item, anchor, view, pz, pivot, (ax, ay), outline, fit, lkey in specs(lms, P):
        if skip is not None and (skip(anchor) or skip(anchor + "@" + view) or skip("item:" + item)):
            continue
        only_lens = lens is not None and (lens(anchor) or lens(anchor + "@" + view))
        if only_lens and fit != "paint":
            fit = None          # 덮인 자리에는 맞출 살이 없음. 문신만은 살이 있어야 하므로 그대로 맞춰 보고 안 되면 빠짐
        base_anchor = anchor
        anchor = anchor + suffix
        key = "%s@%s@%s" % (item, anchor, view)
        im, arr, a, x, y = _render_at(pz, pivot, outline, P, ax, ay)
        note = ""
        scale = 1.0
        if fit == "near_skin":
            r_ = int(round(P * 2.0))
            near = skin[view][max(0, int(ay) - r_):int(ay) + r_ + 1, max(0, int(ax) - r_):int(ax) + r_ + 1]
            if near.sum() < P * P:
                skipped.append({"key": key, "note": "귀가 머리카락에 덮여 뒤에서는 안 보임 (앞에서만 나옴)"})
                stats["ear_covered"] += 1
                continue
            fit = None
        if fit:
            target = hair[view] if fit == "hair" else (skin[view] if fit in ("on_skin", "nail") else skin_in[view])
            need = FIT_MIN_ITEM.get(item, FIT_MIN.get(fit, 0.0))
            good = need if item in NO_TIDY else max(need, TIDY_BELOW.get(fit, need))
            tried = []
            for s in (SCALES_BIG if max(im.width, im.height) >= BIG_CELLS * P else SCALES):
                if s != 1.0:
                    im_s, arr_s, a_s, x_s, y_s = _render_at(pz, pivot, outline, P * s, ax, ay)
                else:
                    im_s, arr_s, a_s, x_s, y_s = im, arr, a, x, y
                reach = int(round(SNAP_CELLS[fit] * P * (1.0 if s == 1.0 else 1.6)))
                dx, dy, on = snap_to(a_s, target, x_s, y_s, reach)
                tried.append((s, im_s, arr_s, a_s, x_s + dx, y_s + dy, dx, dy, on))
                if on >= good or SNAP_CELLS[fit] == 0:
                    break
            ok = [q for q in tried if q[8] >= need]
            if not ok:
                # 줄여 봐도 붙일 자리가 없음 (긴 머리가 등을 덮었거나 그 부위가 안 보임): 이 캐릭터의 이 자리에는 그 물건이 안 나옴
                q = max(tried, key=lambda q: q[8])
                shrunk = ", 크기 %d%% 까지 줄여 봄" % int(round(tried[-1][0] * 100)) if len(tried) > 1 else ""
                skipped.append({"key": key, "note": "%s 맞춤 %+d,%+d (%.0f%%%s) → 자리 없음" % (fit, q[6], q[7], q[8] * 100, shrunk)})
                continue
            pick = next((q for q in ok if q[8] >= good), None)
            if pick is None:
                best = max(ok, key=lambda q: q[8])
                # 줄여서 얻는 게 별로 없으면 가장 큰 것을 그대로
                pick = ok[0] if best[8] - ok[0][8] < 0.06 else best
            scale, im, arr, a, x, y, dx, dy, on = pick
            note = "%s 맞춤 %+d,%+d (%.0f%%)" % (fit, dx, dy, on * 100)
            if scale != 1.0:
                note += " 크기 %d%%" % int(round(scale * 100))
                stats["scaled"] += 1
            if fit == "paint":
                keep = _window(skin[view], x, y, a.shape)
                arr = arr.copy()
                arr[~keep] = 0
                im = Image.fromarray(arr)
                a = arr[:, :, 3] > 40
        if fit is None and not only_lens and base_anchor.startswith(("wrist_", "ankle_", "hand_")):
            # 팔에 짙은 주름·그림자가 있어 손목 폭을 좁게 잡은 캐릭터(75번 뒷모습): 띠가 팔 밖으로 반쯤 나감 → 몸 위로 밀어 넣음
            n0 = float(a.sum()) or 1.0
            on0 = float((a & _window(body_fig[view], x, y, a.shape)).sum()) / n0
            if on0 < 0.9:
                dx, dy, on1 = snap_to(a, body_fig[view], x, y, int(round(3 * P)))
                if on1 >= on0 + 0.05:
                    x, y = x + dx, y + dy
                    note = (note + " 몸 위로 %+d,%+d (%.0f%%→%.0f%%)" % (dx, dy, on0 * 100, on1 * 100)).strip()
                    stats["limb_snap"] += 1
        ov = (overrides or {}).get(key)
        if ov:
            x, y = x + int(ov[0]), y + int(ov[1])
            note += " 수동 %+d,%+d" % (int(ov[0]), int(ov[1]))
        fn = "%s_%s_%s.png" % (item, anchor, view)
        im.save(os.path.join(acc_dir, fn), optimize=True)
        entry = {"item": item, "anchor": anchor, "view": view, "file": "acc/" + fn,
                 "pos": [x, y], "size": [im.width, im.height], "shows": {}, "img": im}
        if scale != 1.0:
            entry["scale"] = scale
        made_files = [entry["file"]]
        n = int(a.sum())
        # 몸(실루엣) 밖으로 나간 비율: 크면 위치가 어긋났다는 신호
        sil = (imgs[("body", view)][:, :, 3] > 0) | (imgs[("street", view)][:, :, 3] > 0)
        off = 1.0 - (float((a & _window(sil, x, y, a.shape)).sum()) / n if n else 0.0)
        air_body = 1.0 - (float((a & _window(body_fig[view], x, y, a.shape)).sum()) / n if n else 0.0)
        head_item = (y + a.shape[0] * 0.5) < lms[view]["chin"][1]

        def look(outfit, a_, x_, y_):
            """그 옷 그림의 (x_, y_) 에 놓았을 때: (옷 밖으로 보이는 비율, 뜬 이유 또는 "", 옷이 가린 칸)."""
            n_ = float(a_.sum()) or 1.0
            cov = _window(covers[(outfit, view)], x_, y_, a_.shape)
            vis = 1.0 - float((a_ & cov).sum()) / n_
            why = ""
            air = 0.0
            if vis >= HIDE_BELOW:
                seen = a_ & ~cov
                ns = max(1.0, float(seen.sum()))
                air = 1.0 - float((seen & _window(outfit_fig[(outfit, view)], x_, y_, a_.shape)).sum()) / ns
                air_max = BAND_AIR_MAX if item in BANDS else OFF_BODY_WARN.get(item, 0.34) + 0.12
                if item not in DANGLING and air > air_max:
                    why = "%s 그림에서 %.0f%% 가 허공" % (KO[outfit], air * 100)
                elif fit == "nail":
                    on_sk = float((seen & _window(outfit_skin[(outfit, view)], x_, y_, a_.shape)).sum()) / ns
                    if on_sk < 0.25:
                        why = "%s 그림에서 손끝에 %.0f%% 만 걸침" % (KO[outfit], on_sk * 100)
            return vis, why, cov, air

        def refit(outfit, x0, y0, soft_air=None):
            """옷 그림에서 손(또는 그 부위)을 다시 찾아 거기에 맞춤. (그림, 배열, 칸, x, y, 크기 비율) 또는 None.
            soft_air = 지금 자리의 허공 비율: 크게 뜬 것은 아니고 살짝 어긋난 것을 다듬는 경우. 그만큼 나아지지 않으면 None (그대로 둠)."""
            ol = olms.get((outfit, view), {})
            base = lms[view].get(lkey)
            limb = lkey.startswith(LIMB_KEYS)
            found = limb and lkey in ol and base is not None
            ddx, ddy = (ol[lkey][0] - base[0], ol[lkey][1] - base[1]) if found else (0.0, 0.0)
            if abs(ddx) > H * 0.09 or abs(ddy) > H * 0.09:
                if soft_air is None:
                    return None
                ddx, ddy, found = 0.0, 0.0, False
            # 신체 그림에서 이미 밀어 맞춘 만큼(x0, y0 와 기준점의 차이)은 옷 그림에서도 그대로 출발점으로 삼음
            bx, by = _render_at(pz, pivot, outline, P * scale, ax, ay)[3:5]
            ox, oy = x0 - bx, y0 - by
            if item in SKIN_ITEMS or fit in ("nail", "paint", "skin"):
                tgt = outfit_skin[(outfit, view)]
            elif limb or base_anchor.startswith(LIMB_ANCHORS):
                tgt = outfit_bare[(outfit, view)]
            else:
                tgt = outfit_fig[(outfit, view)]
            # 옷 그림에서 손을 다시 찾았으면 그 둘레만, 못 찾았으면 원래 자리 둘레를 조금 더 넓게 훑음
            reach = int(round((2.5 if found else (4.5 if limb or base_anchor.startswith(LIMB_ANCHORS) else 3.5)) * P))
            # 신체 그림에서 줄여 맞춘 물건을 옷 그림에서 도로 키우지는 않음
            for s in ([q for q in (REFIT_SCALES if soft_air is None else REFIT_SCALES[:2]) if q <= scale + 1e-6] or [scale]):
                im2, arr2, a2, x2, y2 = _render_at(pz, pivot, outline, P * s, ax + ddx, ay + ddy)
                x2, y2 = x2 + ox, y2 + oy
                sx, sy, on2 = snap_to(a2, tgt, x2, y2, reach)
                x2, y2 = x2 + sx, y2 + sy
                if on2 < (0.3 if fit == "nail" else 0.55):
                    continue
                if fit == "paint":
                    # 문신은 살 위에만 그려짐: 옮긴 자리의 살 모양대로 다시 오려 냄
                    arr2 = arr2.copy()
                    arr2[~_window(tgt, x2, y2, a2.shape)] = 0
                    im2 = Image.fromarray(arr2)
                    a2 = arr2[:, :, 3] > 40
                vis2, why2, cov2, air2 = look(outfit, a2, x2, y2)
                # 옮긴 자리에서는 온전히 보여야 함 (소매에 반쯤 잘린 시계는 차라리 옷 속으로)
                if not why2 and vis2 >= 0.88 and (soft_air is None or air2 <= soft_air - 0.08):
                    return im2, arr2, a2, x2, y2, s, cov2, vis2
            return None

        floats = ""
        if only_lens:
            entry["shows"] = {"street": "none", "gown": "none"}
            entry["lens"] = True
            note = (note + " 돋보기 전용").strip()
            stats["lens_only"] = stats.get("lens_only", 0) + 1
        for outfit in (() if only_lens else ("street", "gown")):
            if item in POCKET_ITEMS:
                entry["shows"][outfit] = "full" if outfit == "gown" else "none"
                continue
            if head_item:
                # 모자·비니·마스크·후드에 가린 자리: 그 옷에서는 안 보이고 검사복으로 갈아입으면 드러남 (턱 위는 옷이 가린 곳 계산에 없었음)
                foot = a.copy()
                if item in DANGLING:
                    foot[int(round(P * 3)):] = False          # 늘어지는 귀걸이는 귀에 걸리는 윗부분만 봄
                foot = ndimage.binary_dilation(foot, iterations=max(1, int(round(P * 0.6))))
                # 살에 다는 물건은 그 밑의 살이, 머리에 꽂는 물건은 그 밑의 머리카락이 그 옷 그림에도 남아 있는지 봄
                b_skin = foot & _window(head_base[view][0], x, y, a.shape)
                b_hair = foot & _window(head_base[view][1], x, y, a.shape)
                need = max(4.0, 0.08 * foot.sum())
                if fit == "hair":
                    base = b_hair if b_hair.sum() >= need else (b_skin | b_hair)
                else:
                    base = b_skin if b_skin.sum() >= need else (b_skin | b_hair)
                chg = 0.0
                if base.sum() >= need:
                    chg = 1.0 - float((base & _window(head_kept[(outfit, view)], x, y, a.shape)).sum()) / float(base.sum())
                if chg >= HEAD_CHANGED:
                    entry["shows"][outfit] = "none"
                    stats["head_hidden"] += 1
                    note += " %s에서는 모자·마스크에 가림(%.0f%%)" % (KO[outfit], chg * 100)
                    continue
            # 그 옷 그림에서 얼굴이 옮겨 그려졌으면 머리·목 물건은 그만큼 따라감
            px, py = x, y
            hdx, hdy = head_off[(outfit, view)] if (head_item or base_anchor.startswith("neck")) else (0, 0)
            if hdx or hdy:
                px, py = x + hdx, y + hdy
                entry["pos_" + outfit] = [px, py]
                stats["head_moved"] += 1
                note += " %s 얼굴 자리 따라 %+d,%+d" % (KO[outfit], hdx, hdy)
            vis, why, cov, air = look(outfit, a, px, py)
            if item in DANGLING and vis >= HIDE_BELOW:
                # 귀걸이 고리(윗부분)가 그 옷 그림의 몸에 닿아 있어야 함: 귀가 그 자리에 없으면 허공에 매달려 보임
                hook = a.copy()
                hook[int(round(P * 3)):] = False
                hk = float((hook & _window(outfit_fig[(outfit, view)], px, py, a.shape)).sum()) / max(1.0, float(hook.sum()))
                if hk < 0.5:
                    entry["shows"][outfit] = "none"
                    stats["head_hidden"] += 1
                    note += " %s 그림에는 걸 귀가 없음" % KO[outfit]
                    entry.pop("pos_" + outfit, None)
                    continue
            src_arr = arr
            moved = False
            # 크게 뜬 것은 아니어도 신체 그림보다 눈에 띄게 더 삐져나오면(팔이 한두 칸 옆에 그려진 옷 그림) 살짝 옮겨 맞춤
            soft = (not why and vis >= HIDE_BELOW and item not in DANGLING and not head_item
                    and air > air_body + NUDGE_AIR)
            if why or soft:
                # 옷 입은 그림에서 손·팔 자세가 신체 그림과 달라 물건이 허공에 뜸 → 그 옷 그림에 맞춰 자리(와 크기)를 따로 잡음
                r = refit(outfit, px, py, air if soft else None)
                if r is None and soft:
                    pass        # 더 나은 자리가 없으면 그대로
                elif r is not None:
                    im2, src_arr, a2, x2, y2, s2, cov, vis = r
                    entry["pos_" + outfit] = [x2, y2]
                    moved = True
                    stats["nudged" if soft else "refit"] += 1
                    note += " %s 자리 따로 %+d,%+d%s" % (KO[outfit], x2 - x, y2 - y, "" if s2 == scale else " 크기 %d%%" % int(round(s2 * 100)))
                elif outfit == "street":
                    # 일상복에서는 손이 주머니에 있거나 소매에 가린 것: 옷 속에 있는 물건으로 침 (검사복으로 갈아입으면 보임)
                    entry["shows"][outfit] = "none"
                    stats["hidden_street"] += 1
                    note += " 일상복에서는 안 보임(%s)" % why
                    entry.pop("pos_" + outfit, None)
                    continue
                else:
                    floats = why
                    break
            if vis >= 0.88 and not moved:
                entry["shows"][outfit] = "full"
            elif vis >= (TORSO_HIDE_BELOW if base_anchor in ("belly", "chest", "back_upper") else HIDE_BELOW):
                if vis < 0.88 and base_anchor.startswith(LIMB_ANCHORS):
                    # 바짓단·소매에 가려 남은 부분이 양옆 귀퉁이 조각들뿐이면 금 부스러기처럼 보임 → 옷 속에 있는 것으로
                    seen_lab, seen_k = ndimage.label(a & ~cov)
                    if seen_k > 1:
                        sizes = ndimage.sum(a & ~cov, seen_lab, range(1, seen_k + 1))
                        if float(max(sizes)) < 0.7 * float(sum(sizes)):
                            entry["shows"][outfit] = "none"
                            entry.pop("pos_" + outfit, None)
                            stats["sliver_hidden"] += 1
                            note += " %s에서는 옷에 가려 조각만 남아 숨김" % KO[outfit]
                            continue
                entry["shows"][outfit] = "part" if vis < 0.88 else "full"
                clip = src_arr.copy()
                if vis < 0.88:
                    clip[cov] = 0
                # 자리만 옮기고 그림은 그대로면 옷별 그림을 따로 두지 않음 (게임은 file_<옷> 이 없으면 기본 그림을 씀)
                if vis < 0.88 or clip.shape != arr.shape or not np.array_equal(clip, arr):
                    fn2 = fn.replace(".png", "_%s.png" % outfit)
                    Image.fromarray(clip).save(os.path.join(acc_dir, fn2), optimize=True)
                    entry["file_" + outfit] = "acc/" + fn2
                    made_files.append("acc/" + fn2)
            else:
                entry["shows"][outfit] = "none"
                entry.pop("pos_" + outfit, None)
        if floats:
            for f in made_files:
                os.remove(os.path.join(out_dir, f))
            skipped.append({"key": key, "note": (note + " " + floats).strip() + " → 자세가 달라 자리 없음"})
            pose_drop.add((item, anchor))
            continue
        if bald and item in PEEL_ITEMS and not only_lens:
            # 털 위에 붙은 패치: 떼면 그 모양대로 털이 뽑혀 불그스름한 맨살이 남음 (테두리는 털 그림의 짙은 선 색)
            if view not in bald_cache:
                body = imgs[("body", view)]
                fm = bald["fur"](body)
                sk = body[bald["skin"](body)][:, :3]
                tone = np.median(sk, axis=0) if len(sk) else np.array([250, 190, 158])
                fur_px = body[fm][:, :3].astype(int)
                dark = fur_px[fur_px.sum(axis=1) < np.percentile(fur_px.sum(axis=1), 12)] if len(fur_px) else fur_px
                line = np.median(dark, axis=0) if len(dark) else np.array([70, 28, 18])
                bald_cache[view] = (fm, (tone * 0.8 + np.array([238, 112, 100]) * 0.2).astype(np.uint8), line.astype(np.uint8))
            fm, tone, line = bald_cache[view]
            spot = ndimage.binary_opening(ndimage.binary_fill_holes(a), iterations=max(1, int(P * 0.5))) & _window(fm, x, y, a.shape)
            if spot.sum() >= 0.5 * max(1, int(a.sum())):
                ring = spot & ~ndimage.binary_erosion(spot, iterations=max(1, int(round(P))))
                ba = np.zeros(arr.shape, dtype=np.uint8)
                ba[spot] = (int(tone[0]), int(tone[1]), int(tone[2]), 255)
                ba[ring] = (int(line[0]), int(line[1]), int(line[2]), 255)
                fnb = fn.replace(".png", "_after.png")
                Image.fromarray(ba).save(os.path.join(acc_dir, fnb), optimize=True)
                entry["after"] = "acc/" + fnb
                note += " 뗀 자국"
        report.append({"key": key, "note": note.strip(), "off_body": round(off, 2),
                       "warn": off > OFF_BODY_WARN.get(item, 0.34)})
        placed.append(entry)
    # 한쪽 면에서 자세가 안 맞아 뺀 물건은 반대쪽 면에서도 뺌 (앞에서는 안 보이고 뒤에서만 보이는 물건이 되지 않게)
    for e in [e for e in placed if (e["item"], e["anchor"]) in pose_drop]:
        placed.remove(e)
        for f in [e["file"]] + [e[k] for k in ("file_street", "file_gown", "after") if k in e]:
            os.remove(os.path.join(out_dir, f))
        key = "%s@%s@%s" % (e["item"], e["anchor"], e["view"])
        report[:] = [r for r in report if r["key"] != key]
        skipped.append({"key": key, "note": "반대쪽 면에서 자세가 달라 함께 비움"})
    build_all.report = report
    build_all.skipped = skipped
    build_all.stats = stats
    # 옷 그림에서 얼굴이 옮겨 그려진 만큼: 게임이 입 자리(틀니)를 그 옷 그림에 맞춰 잡는 데 씀
    build_all.face_shift = {o: [int(d[0]), int(d[1])] for (o, v), d in head_off.items() if v == "front" and (d[0] or d[1])}
    im, org = denture()[0].render(P)
    im.save(os.path.join(acc_dir, "denture.png"), optimize=True)
    return placed


def contact_sheet(path, P=6):
    """모든 액세서리를 크게 늘어놓은 확인용 그림."""
    items = [
        ("watch F", watch(10, "front")), ("watch B", watch(10, "back")), ("smartwatch", smartwatch(10, "front")), ("smart B", smartwatch(10, "back")),
        ("bracelet", bracelet(10, "front")), ("rosary", rosary(10, "front")), ("medalert", medalert(10, "front")), ("anklet", anklet(13, "front")), ("anklet heart", anklet_charm(13, "front")), ("anklet 2", anklet_double(13, "front")),
        ("bangle", bangle(10, "front")), ("magband", magbracelet(10, "front")), ("drop", drop_earring("front")), ("chandelier", chandelier_earring("front")), ("heart", heart_earring("front")),
        ("ring", ring("ring", 9)), ("couple", ring("couplering", 9)), ("nails", nails(9, "front")),
        ("necklace", necklace(11, "none", "front")), ("cross", necklace(11, "cross", "front")), ("neck B", necklace(11, "none", "back")),
        ("hoop", hoop("front")), ("earcuff", earcuff()), ("cartilage", cartilage()), ("aid F", hearing_aid("front", 1)), ("aid B", hearing_aid("back", 1)), ("motion", motion_patch()),
        ("glasses", glasses(18, 7, 4, 34)), ("round", glasses_style(18, 7, 4, 34, "round")), ("horn", glasses_style(18, 7, 4, 34, "horn")), ("aviator", glasses_style(18, 7, 4, 34, "aviator")), ("choker", choker(10, "front")), ("pearlpin", pearl_pin()), ("lashes", lashes(18, 7, 4)), ("brow", stud_pair()), ("nose", nose_stud()), ("lip", lip_ring()),
        ("headband", headband(44)), ("claw", hairclaw()), ("bobby", bobbypin()), ("snap", snapclip()),
        ("navel", navel_pierce()), ("nicotine", patch_square(6)), ("fentanyl", patch_rect()), ("cgm", cgm()), ("pump", insulin_pump()),
        ("ecg", ecg_pads(9)), ("magnet", mag_discs()), ("phone", phone()), ("tattoo arm", sleeve(7, 7)), ("tattoo back", wings()), ("tribal", tribal(11)), ("swallow", swallows(40)), ("snake", snake()), ("rose", rose()),
        ("dagger", dagger()), ("butterfly", butterfly()), ("heart tat", heart_banner()), ("lotus", lotus()), ("denture", denture()),
        ("earbud", earbud("front", 1)), ("smartring", ring("smartring", 9)), ("fitband", fitband(10, "front")), ("fitband B", fitband(10, "back")),
        ("dogtag", necklace(11, "dogtag", "front")), ("pearls", necklace(11, "pearls", "front")), ("pearls B", necklace(11, "pearls", "back")),
        ("binyeo", binyeo()), ("septum", septum()), ("keys", pocket_keys()), ("hotpack", hotpack()),
    ]
    from PIL import ImageDraw
    tiles = []
    for name, (pz, _) in items:
        im, _o = pz.render(P, name not in ("tattoo arm", "tattoo back", "tribal", "swallow", "snake", "rose", "dagger", "butterfly", "heart tat", "lotus", "glasses", "round", "horn", "aviator", "choker", "lashes", "necklace", "cross", "neck B", "anklet", "bobby", "dogtag", "pearls", "pearls B", "septum"))
        t = Image.new("RGBA", (max(im.width + 16, 110), im.height + 30), (250, 205, 178, 255))
        t.alpha_composite(im, ((t.width - im.width) // 2, 8))
        ImageDraw.Draw(t).text((4, t.height - 14), name, fill=(40, 30, 30, 255))
        tiles.append(t)
    rows, row, x = [], [], 0
    for t in tiles:
        if x + t.width > 1500:
            rows.append(row)
            row, x = [], 0
        row.append(t)
        x += t.width + 6
    rows.append(row)
    Hs = [max(t.height for t in r) for r in rows]
    sheet = Image.new("RGBA", (1500, sum(Hs) + 8 * len(rows)), (120, 128, 136, 255))
    y = 4
    for r, hh in zip(rows, Hs):
        x = 4
        for t in r:
            sheet.paste(t, (x, y))
            x += t.width + 6
        y += hh + 8
    sheet.save(path)


if __name__ == "__main__":
    import sys
    contact_sheet(sys.argv[1])
