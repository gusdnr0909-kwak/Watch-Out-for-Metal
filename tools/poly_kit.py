#!/usr/bin/env python3
"""로우 폴리 모델을 코드로 빚는 작은 도구 모음 (115번 집주인: tools/make_landlord.py 가 씀).

- Mesh        : 세모와 면 색(면마다 한 가지 색 = 각진 로우 폴리 느낌)을 모음
- ring / loft : 가로 단면(고리)을 층층이 쌓아 몸통·팔·다리·옷을 만듦
- icosphere   : 각진 공 (머리·코)
- wobble      : 꼭짓점을 조금씩 흩어 면이 고르지 않게 (자리로 정해지는 값이라 맞닿은 면끼리 틈이 안 생김)
- write_glb   : glTF 2.0 바이너리(.glb)로 저장. 면 법선·면 색을 꼭짓점에 그대로 실음
- render      : 확인용 그림 (정사영, 게임 셰이더와 같은 명암 공식). 고도 없이도 모양을 볼 수 있게

좌표: X 화면 오른쪽, Y 위, Z 보는 사람 쪽(캐릭터의 앞). 단위는 받은 그림의 1px.
"""
import json
import math
import struct

import numpy as np

# 게임 셰이더(scripts/work/poly_figure.gd)와 같은 값이어야 구운 그림과 도는 모습이 이어짐
LIGHT = np.array([-0.42, 0.52, 0.74])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
SHADE_BASE = 0.64
SHADE_KEY = 0.48
SHADE_SKY = 0.05
SHADE_GLOW = 0.35     # 밝기가 1 을 넘는 만큼은 색을 흰 쪽으로 밀어 줌 (빛 받은 면이 살짝 바랜 느낌)
SHADE_TINT = np.array([1.0, 1.22, 1.45])      # 그늘은 초록·파랑이 더 빨리 빠짐 (따뜻한 그늘)


def lit_color(c, n):
    """면 색 (N, 3) 과 법선 (N, 3) -> 화면 색 (셰이더와 같은 식)."""
    d = np.clip(n @ LIGHT, 0.0, 1.0)
    s = (SHADE_BASE + SHADE_KEY * d + SHADE_SKY * n[..., 1])[:, None]
    dark = np.minimum(s, 1.0) ** SHADE_TINT[None, :]
    return np.clip(c * dark + (1.0 - c) * np.maximum(s - 1.0, 0.0) * SHADE_GLOW, 0.0, 1.0)


def rgb(r, g, b):
    return np.array([r, g, b], float) / 255.0


class Mesh:
    def __init__(self):
        self.t = []      # 세모 (3, 3)
        self.c = []      # 면 색 (3,)

    def tri(self, a, b, c, col):
        self.t.append(np.array([a, b, c], float))
        self.c.append(np.array(col, float))

    def add(self, other):
        self.t += other.t
        self.c += other.c
        return self

    def arrays(self):
        if not self.t:
            return np.zeros((0, 3, 3)), np.zeros((0, 3))
        return np.array(self.t), np.array(self.c)

    def mirrored(self):
        """좌우 뒤집은 사본 (감긴 방향도 뒤집어 바깥면 유지)."""
        m = Mesh()
        for t, c in zip(self.t, self.c):
            q = t.copy()
            q[:, 0] = -q[:, 0]
            m.t.append(q[[0, 2, 1]])
            m.c.append(c)
        return m

    def moved(self, d):
        m = Mesh()
        m.t = [t + np.array(d, float) for t in self.t]
        m.c = list(self.c)
        return m

    def outward(self, center):
        """모든 면이 center 에서 바깥을 보게 감긴 방향을 맞춤 (볼록하거나 별 모양인 덩어리용)."""
        center = np.array(center, float)
        for i, t in enumerate(self.t):
            n = np.cross(t[1] - t[0], t[2] - t[0])
            if n @ (t.mean(axis=0) - center) < 0:
                self.t[i] = t[[0, 2, 1]]
        return self

    def recolor(self, fn):
        """fn(면 중심, 지금 색) -> 새 색 (None 이면 그대로)."""
        for i, t in enumerate(self.t):
            c = fn(t.mean(axis=0), self.c[i])
            if c is not None:
                self.c[i] = np.array(c, float)
        return self


def _hash3(p):
    """자리로 정해지는 -1~1 난수 3개 (같은 자리의 꼭짓점은 언제나 같은 쪽으로 흩어짐)."""
    q = np.round(np.asarray(p, float), 2)
    s = np.array([
        math.sin(q[0] * 12.9898 + q[1] * 78.233 + q[2] * 37.719) * 43758.5453,
        math.sin(q[0] * 93.989 + q[1] * 67.345 + q[2] * 12.345) * 24634.6345,
        math.sin(q[0] * 45.332 + q[1] * 11.135 + q[2] * 83.155) * 96321.9124,
    ])
    return (s - np.floor(s)) * 2.0 - 1.0


def wobble(mesh, amp, keep=None):
    """꼭짓점을 amp(px) 안에서 흩음. keep(p) 가 True 인 꼭짓점은 그대로."""
    for i, t in enumerate(mesh.t):
        q = t.copy()
        for k in range(3):
            if keep is not None and keep(t[k]):
                continue
            q[k] = t[k] + _hash3(t[k]) * amp
        mesh.t[i] = q
    return mesh


def ring(y, cx, rx, zb, zf, n=8, phase=None, sq=2.0):
    """가로 단면 하나: 가운데 (cx, y, (zb+zf)/2), 가로 반지름 rx, 뒤 zb ~ 앞 zf.
    sq > 2 면 네모에 가까워짐. phase 를 안 주면 앞뒤·좌우가 판판한 면이 되게 반 칸 돌림."""
    if phase is None:
        phase = math.pi / n
    zc = (zb + zf) * 0.5
    rz = (zf - zb) * 0.5
    pts = []
    for k in range(n):
        a = phase + 2.0 * math.pi * k / n
        ca, sa = math.cos(a), math.sin(a)
        ex = 2.0 / sq
        px = math.copysign(abs(ca) ** ex, ca)
        pz = math.copysign(abs(sa) ** ex, sa)
        # 반 칸 돌린 고리는 꼭짓점이 축 위에 없어 폭이 줄어듦 → 판판한 면이 반지름에 닿게 키움
        pts.append([cx + rx * px, y, zc + rz * pz])
    pts = np.array(pts)
    mx = np.abs(pts[:, 0] - cx).max()
    mz = np.abs(pts[:, 2] - zc).max()
    if mx > 1e-6:
        pts[:, 0] = cx + (pts[:, 0] - cx) * rx / mx
    if mz > 1e-6:
        pts[:, 2] = zc + (pts[:, 2] - zc) * rz / mz
    return pts


def loft(rings, col, cap0=True, cap1=True, cols=None, diag=0):
    """고리들을 차례로 이어 붙인 통. cols[i] = i 번째 칸(고리 i ~ i+1)의 색 (없으면 col)."""
    m = Mesh()
    n = len(rings[0])
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        c = col if cols is None else cols[i]
        axis = (a.mean(axis=0) + b.mean(axis=0)) * 0.5
        part = Mesh()
        for k in range(n):
            k2 = (k + 1) % n
            if (i + k + diag) % 2 == 0:
                part.tri(a[k], a[k2], b[k2], c)
                part.tri(a[k], b[k2], b[k], c)
            else:
                part.tri(a[k], a[k2], b[k], c)
                part.tri(a[k2], b[k2], b[k], c)
        part.outward(axis)
        m.add(part)
    for cap, r, other, ci in ((cap0, rings[0], rings[1], 0), (cap1, rings[-1], rings[-2], len(rings) - 2)):
        if not cap:
            continue
        c = col if cols is None else cols[ci]
        cen = r.mean(axis=0)
        part = Mesh()
        for k in range(n):
            part.tri(cen, r[k], r[(k + 1) % n], c)
        part.outward(other.mean(axis=0))
        m.add(part)
    return m


def box(c0, c1, col, bevel=0.0, flat_bottom=False):
    """두 모서리 사이의 상자. bevel > 0 이면 위아래 모서리를 살짝 깎음 (flat_bottom 이면 위만)."""
    x0, y0, z0 = [min(a, b) for a, b in zip(c0, c1)]
    x1, y1, z1 = [max(a, b) for a, b in zip(c0, c1)]
    cx, zc = (x0 + x1) * 0.5, (z0 + z1) * 0.5
    rx, rz = (x1 - x0) * 0.5, (z1 - z0) * 0.5

    def rect(y, shrink):
        return np.array([[cx - rx + shrink, y, zc - rz + shrink], [cx + rx - shrink, y, zc - rz + shrink],
                         [cx + rx - shrink, y, zc + rz - shrink], [cx - rx + shrink, y, zc + rz - shrink]])
    if bevel > 0.0 and flat_bottom:
        rs = [rect(y0, 0.0), rect(y1 - bevel, 0.0), rect(y1, bevel)]
    elif bevel > 0.0:
        rs = [rect(y0, bevel), rect(y0 + bevel, 0.0), rect(y1 - bevel, 0.0), rect(y1, bevel)]
    else:
        rs = [rect(y0, 0.0), rect(y1, 0.0)]
    return loft(rs, col)


def icosphere(freq, r=1.0, center=(0, 0, 0), col=(1, 1, 1), scale=(1, 1, 1)):
    """정이십면체의 각 면을 freq² 조각으로 나눈 각진 공."""
    t = (1.0 + math.sqrt(5.0)) / 2.0
    v = np.array([[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t],
                  [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]], float)
    v /= np.linalg.norm(v[0])
    # 꼭짓점 하나가 정수리에 오게 돌림
    ang = math.atan2(1.0, t)
    ca, sa = math.cos(ang), math.sin(ang)
    rot = np.array([[ca, sa, 0], [-sa, ca, 0], [0, 0, 1]])
    v = v @ rot.T
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    m = Mesh()
    cen = np.array(center, float)
    sc = np.array(scale, float)

    def put(p):
        p = p / np.linalg.norm(p)
        return cen + p * r * sc
    for (a, b, c) in f:
        A, B, C = v[a], v[b], v[c]

        def pt(i, j):
            return A + (B - A) * (i / freq) + (C - A) * (j / freq)
        for i in range(freq):
            for j in range(freq - i):
                m.tri(put(pt(i, j)), put(pt(i + 1, j)), put(pt(i, j + 1)), col)
                if i + j < freq - 1:
                    m.tri(put(pt(i + 1, j)), put(pt(i + 1, j + 1)), put(pt(i, j + 1)), col)
    m.outward(cen)
    return m


def ray_hit(origin, direction, tris):
    """origin 에서 direction 으로 쏜 선이 세모들과 만나는 가장 먼 점까지의 거리 (없으면 None). tris (N, 3, 3)."""
    o = np.asarray(origin, float)
    d = np.asarray(direction, float)
    d = d / np.linalg.norm(d)
    e1 = tris[:, 1] - tris[:, 0]
    e2 = tris[:, 2] - tris[:, 0]
    h = np.cross(d, e2)
    a = (e1 * h).sum(axis=1)
    ok = np.abs(a) > 1e-9
    f = np.where(ok, 1.0 / np.where(ok, a, 1.0), 0.0)
    s = o - tris[:, 0]
    u = f * (s * h).sum(axis=1)
    q = np.cross(s, e1)
    v = f * (q @ d)
    tt = f * (e2 * q).sum(axis=1)
    hit = ok & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1.0 + 1e-6) & (tt > 1e-6)
    if not hit.any():
        return None
    return float(tt[hit].max())


# ---------------------------------------------------------------- glb 저장

def write_glb(path, parts):
    """parts: {이름: Mesh}. 이름마다 노드·메시 하나. 꼭짓점은 면마다 따로(법선·색이 면 단위)."""
    buf = bytearray()
    views, accessors, meshes, nodes = [], [], [], []

    def push(arr, target):
        while len(buf) % 4:
            buf.append(0)
        off = len(buf)
        buf.extend(arr.tobytes())
        views.append({"buffer": 0, "byteOffset": off, "byteLength": arr.nbytes, "target": target})
        return len(views) - 1

    for name, m in parts.items():
        t, c = m.arrays()
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        n /= np.maximum(1e-12, np.linalg.norm(n, axis=1, keepdims=True))
        pos = t.reshape(-1, 3).astype(np.float32)
        nor = np.repeat(n, 3, axis=0).astype(np.float32)
        col = np.concatenate([np.repeat(c, 3, axis=0), np.ones((len(pos), 1))], axis=1)
        col = np.round(np.clip(col, 0, 1) * 255).astype(np.uint8)
        idx = np.arange(len(pos), dtype=np.uint32)
        a0 = len(accessors)
        accessors.append({"bufferView": push(pos, 34962), "componentType": 5126, "count": len(pos), "type": "VEC3",
                          "min": pos.min(axis=0).tolist(), "max": pos.max(axis=0).tolist()})
        accessors.append({"bufferView": push(nor, 34962), "componentType": 5126, "count": len(pos), "type": "VEC3"})
        accessors.append({"bufferView": push(col, 34962), "componentType": 5121, "normalized": True, "count": len(pos), "type": "VEC4"})
        accessors.append({"bufferView": push(idx, 34963), "componentType": 5125, "count": len(idx), "type": "SCALAR"})
        meshes.append({"name": name, "primitives": [{"attributes": {"POSITION": a0, "NORMAL": a0 + 1, "COLOR_0": a0 + 2},
                                                     "indices": a0 + 3, "material": 0}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    while len(buf) % 4:
        buf.append(0)
    doc = {
        "asset": {"version": "2.0", "generator": "watch-out-for-metal tools/poly_kit.py"},
        "scene": 0, "scenes": [{"name": "model", "nodes": list(range(len(nodes)))}],
        "nodes": nodes, "meshes": meshes,
        "materials": [{"name": "flat", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 1.0}}],
        "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(buf)}],
    }
    js = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(js) + 8 + len(buf)))
        f.write(struct.pack("<I4s", len(js), b"JSON"))
        f.write(js)
        f.write(struct.pack("<I4s", len(buf), b"BIN\x00"))
        f.write(bytes(buf))


# ---------------------------------------------------------------- 확인용 그림

def render(meshes, size, origin, yaw=0.0, scale=1.0, bg=None, want_depth=False):
    """정사영 그림 (H, W, 4) uint8. origin = 모델 (0, 0) 이 놓일 픽셀 (x, 발바닥 y). yaw 는 Y 축 회전(rad)."""
    w, h = size
    out = np.zeros((h, w, 4), np.uint8)
    if bg is not None:
        out[:, :, :3] = bg
        out[:, :, 3] = 255
    zbuf = np.full((h, w), -1e9)
    ca, sa = math.cos(yaw), math.sin(yaw)
    rot = np.array([[ca, 0, sa], [0, 1, 0], [-sa, 0, ca]])
    for m in meshes:
        t, c = m.arrays()
        if len(t) == 0:
            continue
        t = t @ rot.T
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        ln = np.linalg.norm(n, axis=1)
        keep = (n[:, 2] > 0) & (ln > 1e-9)
        t, c, n = t[keep], c[keep], n[keep] / ln[keep][:, None]
        lit = lit_color(c, n)
        sx = origin[0] + t[:, :, 0] * scale
        sy = origin[1] - t[:, :, 1] * scale
        for i in range(len(t)):
            x0 = max(0, int(math.floor(sx[i].min())))
            x1 = min(w - 1, int(math.ceil(sx[i].max())))
            y0 = max(0, int(math.floor(sy[i].min())))
            y1 = min(h - 1, int(math.ceil(sy[i].max())))
            if x1 < x0 or y1 < y0:
                continue
            xs = np.arange(x0, x1 + 1) + 0.5
            ys = np.arange(y0, y1 + 1) + 0.5
            gx, gy = np.meshgrid(xs, ys)
            ax, ay, bx, by, cx_, cy_ = sx[i, 0], sy[i, 0], sx[i, 1], sy[i, 1], sx[i, 2], sy[i, 2]
            den = (by - cy_) * (ax - cx_) + (cx_ - bx) * (ay - cy_)
            if abs(den) < 1e-9:
                continue
            l0 = ((by - cy_) * (gx - cx_) + (cx_ - bx) * (gy - cy_)) / den
            l1 = ((cy_ - ay) * (gx - cx_) + (ax - cx_) * (gy - cy_)) / den
            l2 = 1.0 - l0 - l1
            inside = (l0 >= 0) & (l1 >= 0) & (l2 >= 0)
            if not inside.any():
                continue
            z = l0 * t[i, 0, 2] + l1 * t[i, 1, 2] + l2 * t[i, 2, 2]
            zb = zbuf[y0:y1 + 1, x0:x1 + 1]
            win = inside & (z > zb)
            zb[win] = z[win]
            px = out[y0:y1 + 1, x0:x1 + 1]
            px[win, :3] = np.round(lit[i] * 255)
            px[win, 3] = 255
    if want_depth:
        return out, zbuf
    return out


def depth_cells(meshes, size, origin, yaw, cell=10, step=2.0):
    """겉면 깊이를 cell px 칸으로 줄인 표 (uint8, 0 = 몸 없음, 그 밖은 (값 - 128) * step = 보는 쪽으로 튀어나온 px)."""
    _img, z = render(meshes, size, origin, yaw=yaw, want_depth=True)
    w, h = size
    cw, ch = (w + cell - 1) // cell, (h + cell - 1) // cell
    pad = np.full((ch * cell, cw * cell), -1e9)
    pad[:h, :w] = z
    m = pad.reshape(ch, cell, cw, cell).max(axis=(1, 3))
    v = np.where(m < -1e8, 0, np.clip(np.round(m / step) + 128, 1, 255)).astype(np.uint8)
    return v, cw, ch


# ---------------------------------------------------------------- 겉에 달라붙는 조각 (옷깃 선·끈 같은 얇은 무늬)

def z_surface(tris, x, y, front=True):
    """(x, y) 를 지나 Z 축으로 본 겉면의 z. front 면 앞(+Z)에서 본 가장 앞, 아니면 뒤에서 본 가장 뒤. 없으면 None."""
    ax, ay = tris[:, 0, 0], tris[:, 0, 1]
    bx, by = tris[:, 1, 0], tris[:, 1, 1]
    cx, cy = tris[:, 2, 0], tris[:, 2, 1]
    den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
    ok = np.abs(den) > 1e-9
    den = np.where(ok, den, 1.0)
    l0 = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / den
    l1 = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / den
    l2 = 1.0 - l0 - l1
    hit = ok & (l0 >= -1e-6) & (l1 >= -1e-6) & (l2 >= -1e-6)
    if not hit.any():
        return None
    z = l0 * tris[:, 0, 2] + l1 * tris[:, 1, 2] + l2 * tris[:, 2, 2]
    return float(z[hit].max() if front else z[hit].min())


def drape(tris, pts, front=True, lift=1.5):
    """2D 점들을 겉면에 올려 3D 로. 겉면을 벗어난 점은 가장 가까운 이웃 점의 깊이를 빌림."""
    zs = [z_surface(tris, p[0], p[1], front) for p in pts]
    known = [(p, z) for p, z in zip(pts, zs) if z is not None]
    out = []
    for p, z in zip(pts, zs):
        if z is None:
            if known:
                z = min(known, key=lambda q: (q[0][0] - p[0]) ** 2 + (q[0][1] - p[1]) ** 2)[1]
            else:
                # 조각 전체가 겉면 밖: 둘레를 조금씩 넓혀 가며 가장 가까운 겉면을 찾음
                z = 0.0
                for r in (6.0, 14.0, 28.0, 50.0):
                    near = [z_surface(tris, p[0] + dx * r, p[1] + dy * r, front) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
                    near = [q for q in near if q is not None]
                    if near:
                        z = max(near) if front else min(near)
                        break
        out.append([p[0], p[1], z + (lift if front else -lift)])
    return np.array(out)


def _face(m, a, b, c, col, front):
    n = np.cross(b - a, c - a)
    if (n[2] > 0) != front:
        b, c = c, b
    m.tri(a, b, c, col)


def decal_poly(tris, poly, col, front=True, lift=1.5, step=22.0):
    """볼록한 2D 다각형을 겉면에 붙임 (잘게 나눠 면의 굴곡을 따라감)."""
    m = Mesh()
    poly = [np.array(p, float) for p in poly]
    cen = sum(poly) / len(poly)
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        k = max(1, int(math.ceil(max(np.linalg.norm(a - cen), np.linalg.norm(b - cen), np.linalg.norm(a - b)) / step)))

        def pt(u, v):
            return cen + (a - cen) * (u / k) + (b - cen) * (v / k)
        for u in range(k):
            for v in range(k - u):
                q = drape(tris, [pt(u, v), pt(u + 1, v), pt(u, v + 1)], front, lift)
                _face(m, q[0], q[1], q[2], col, front)
                if u + v < k - 1:
                    q = drape(tris, [pt(u + 1, v), pt(u + 1, v + 1), pt(u, v + 1)], front, lift)
                    _face(m, q[0], q[1], q[2], col, front)
    return m


def decal_line(tris, pts, width, col, front=True, lift=1.5, step=18.0):
    """2D 꺾은선을 따라가는 띠. width 는 숫자 하나 또는 점마다의 반폭."""
    pts = [np.array(p, float) for p in pts]
    ws = [width] * len(pts) if np.isscalar(width) else list(width)
    fine, fw = [pts[0]], [ws[0]]
    for i in range(len(pts) - 1):
        n = max(1, int(math.ceil(np.linalg.norm(pts[i + 1] - pts[i]) / step)))
        for j in range(1, n + 1):
            f = j / n
            fine.append(pts[i] + (pts[i + 1] - pts[i]) * f)
            fw.append(ws[i] + (ws[i + 1] - ws[i]) * f)
    left, right = [], []
    for i, p in enumerate(fine):
        d = fine[min(len(fine) - 1, i + 1)] - fine[max(0, i - 1)]
        d = d / max(1e-6, np.linalg.norm(d))
        nrm = np.array([-d[1], d[0]])
        left.append(p + nrm * fw[i])
        right.append(p - nrm * fw[i])
    L = drape(tris, left, front, lift)
    R = drape(tris, right, front, lift)
    m = Mesh()
    for i in range(len(fine) - 1):
        _face(m, L[i], R[i], R[i + 1], col, front)
        _face(m, L[i], R[i + 1], L[i + 1], col, front)
    return m
