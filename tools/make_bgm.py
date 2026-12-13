#!/usr/bin/env python3
"""⚠ 2026-12-13: 게임 배경음은 사용자 제공 3곡(assets/audio/bgm_first_shift 등)으로 바뀌어 이 도구의 곡은 더 쓰지 않음. 기록용으로 남김.

배경음(BGM) 만들기: 코드로 합성한 칩튠 루프 5곡 → assets/audio/bgm_*.ogg

2026-12-11 사용자: "10일차마다 써먹을 bgm". 톤은 기획대로 도트/칩튠, 삭막하고 차가운 느낌.
  title  : 타이틀·급여명세서 (느리고 텅 빈 병원 복도)
  work1  : 출근 1~10일차 (낯선 새 직장, 가볍지만 차갑게)
  work2  : 11~20일차 (일이 손에 붙고 속도가 붙음)
  work3  : 21일차~ (어두워짐)
  final  : 마지막 주, 근무일 D20(26일차)부터 (긴장)
곡은 전부 Claude 가 쓴 것. 실행: python3 tools/make_bgm.py  (numpy, scipy, ffmpeg 필요)
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy.io import wavfile

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
FLAT = {"Db": "C#", "Eb": "D#", "Gb": "F#", "Ab": "G#", "Bb": "A#"}


def hz(note: str) -> float:
    name, octv = note[:-1], int(note[-1])
    name = FLAT.get(name, name)
    return 440.0 * 2 ** ((NAMES.index(name) - 9) / 12 + (octv - 4))


def env(n: int, a=0.004, d=0.08, s=0.6, r=0.03) -> np.ndarray:
    t = np.arange(n) / SR
    dur = n / SR
    e = np.where(t < a, t / a, s + (1 - s) * np.exp(-(t - a) / d))
    rel = np.clip((dur - t) / r, 0, 1)
    return e * rel


def pulse(f: float, n: int, duty=0.5, vib=0.0) -> np.ndarray:
    t = np.arange(n) / SR
    ph = f * t + (vib * np.sin(2 * np.pi * 5.5 * t) if vib else 0)
    return np.where((ph % 1.0) < duty, 1.0, -1.0)


def tri(f: float, n: int) -> np.ndarray:
    t = np.arange(n) / SR
    return 4 * np.abs((f * t) % 1.0 - 0.5) - 1


def noise(n: int, rng, hold=1) -> np.ndarray:
    v = rng.uniform(-1, 1, n // hold + 1)
    return np.repeat(v, hold)[:n]


class Song:
    def __init__(self, bpm: float, bars: int, seed=1):
        self.step = 60.0 / bpm / 4            # 16분음표 길이(초)
        self.bars = bars
        self.n = int(round(bars * 16 * self.step * SR))
        self.buf = np.zeros(self.n * 2)        # 두 바퀴를 깔아 꼬리(잔향)가 앞머리로 넘어오게
        self.rng = np.random.default_rng(seed)

    def at(self, bar: int, st: float) -> int:
        return int(round((bar * 16 + st) * self.step * SR))

    def put(self, bar: int, st: float, wave: np.ndarray) -> None:
        for rep in (0, 1):
            i = self.at(bar, st) + rep * self.n
            j = min(i + len(wave), len(self.buf))
            if i < len(self.buf):
                self.buf[i:j] += wave[: j - i]

    def note(self, bar, st, length, note, kind="p50", vol=0.2, vib=0.0, a=0.004, d=0.08, s=0.6):
        n = int(length * self.step * SR)
        f = hz(note)
        if kind == "tri":
            w = tri(f, n)
        else:
            w = pulse(f, n, {"p50": 0.5, "p25": 0.25, "p12": 0.125}[kind], vib)
        self.put(bar, st, w * env(n, a, d, s) * vol)

    def hat(self, bar, st, vol=0.05, length=0.5):
        n = int(length * self.step * SR)
        w = noise(n, self.rng) * np.exp(-np.arange(n) / (0.012 * SR))
        self.put(bar, st, w * vol)

    def snare(self, bar, st, vol=0.09):
        n = int(1.6 * self.step * SR)
        w = noise(n, self.rng, 3) * np.exp(-np.arange(n) / (0.05 * SR))
        self.put(bar, st, w * vol)

    def kick(self, bar, st, vol=0.26):
        n = int(0.11 * SR)
        t = np.arange(n) / SR
        f = 150 * np.exp(-t / 0.03) + 42
        w = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.045)
        self.put(bar, st, w * vol)

    def render(self, echo_steps=3.0, fb=0.28, wet=0.3, lp=7000.0) -> np.ndarray:
        x = self.buf.copy()
        dly = int(echo_steps * self.step * SR)
        y = x.copy()
        for k in range(1, 5):                   # 메아리 4번
            g = wet * fb ** (k - 1)
            y[k * dly:] += x[: len(x) - k * dly] * g
        out = y[self.n:]                         # 두 번째 바퀴 = 끊김 없이 도는 구간
        a = 1 - np.exp(-2 * np.pi * lp / SR)     # 한 번 걸러 모서리를 살짝 무디게
        z = np.zeros_like(out)
        acc = out[-1]
        for i in range(len(out)):
            acc += (out[i] - acc) * a
            z[i] = acc
        return z / max(1e-9, np.abs(z).max()) * 0.7


CH = {  # 코드 구성음 (낮은 음부터)
    "Am": ["A", "C", "E"], "F": ["F", "A", "C"], "Dm": ["D", "F", "A"], "E": ["E", "G#", "B"],
    "Bb": ["Bb", "D", "F"], "C": ["C", "E", "G"], "Gm": ["G", "Bb", "D"], "A": ["A", "C#", "E"],
    "Em": ["E", "G", "B"], "G": ["G", "B", "D"], "D": ["D", "F#", "A"], "B": ["B", "D#", "F#"],
    "Cm": ["C", "Eb", "G"], "Ab": ["Ab", "C", "Eb"], "Fm": ["F", "Ab", "C"], "Eb": ["Eb", "G", "Bb"],
    "Ddim": ["D", "F", "Ab"],
}


def tones(ch: str, base_oct: int):
    """코드 구성음을 한 옥타브 안에서 위로 쌓음"""
    out, octv, last = [], base_oct, -1
    for nm in CH[ch]:
        idx = NAMES.index(FLAT.get(nm, nm))
        if idx < last:
            octv += 1
        last = idx
        out.append(f"{nm}{octv}")
    return out


def lead(song: Song, bar: int, notes, kind="p50", vol=0.16, vib=0.004):
    for st, ln, nt in notes:
        song.note(bar, st, ln * 0.92, nt, kind, vol, vib, d=0.12, s=0.55)


def make_title() -> np.ndarray:
    s = Song(66, 8, 11)
    prog = ["Am", "F", "Dm", "E", "Am", "F", "Dm", "E"]
    pings = [[(0, 2, "E6"), (8, 2, "A5")], [(0, 2, "C6"), (10, 2, "F5")], [(0, 2, "A5"), (8, 2, "D6")], [(4, 2, "B5"), (12, 2, "E5")],
             [(0, 2, "E6"), (6, 2, "C6"), (12, 2, "A5")], [(0, 2, "F5"), (8, 2, "C6")], [(2, 2, "D6"), (10, 2, "F5")], [(0, 2, "G#5"), (8, 4, "E5")]]
    for b, ch in enumerate(prog):
        t = tones(ch, 2)
        s.note(b, 0, 15.5, t[0], "tri", 0.24, a=0.05, d=0.6, s=0.8)
        up = tones(ch, 3)
        for i, st in enumerate([0, 4, 8, 12]):
            s.note(b, st, 3.6, up[[0, 2, 1, 2][i]], "p25", 0.045, d=0.25, s=0.3)
        for st, ln, nt in pings[b]:
            s.note(b, st, ln, nt, "p12", 0.085, d=0.09, s=0.15)
    return s.render(echo_steps=3.0, fb=0.45, wet=0.5, lp=5200)


def backing(s: Song, prog, a_bars, bass_pat, arp_pat, hat_pat, kick_pat, snare_pat, arp_kind="p25", arp_vol=0.06, bass_vol=0.25):
    for b, ch in enumerate(prog):
        t2, t3 = tones(ch, 2), tones(ch, 3) + tones(ch, 4)
        sparse = b >= a_bars and b < a_bars + 2      # B 구간 첫머리는 숨을 고름
        for st, ln, deg in bass_pat:
            s.note(b, st, ln, [t2[0], t2[2], tones(ch, 3)[0]][deg], "tri", bass_vol, d=0.2, s=0.75)
        for i, st in enumerate(range(0, 16, 16 // len(arp_pat))):
            s.note(b, st, (16 / len(arp_pat)) * 0.8, t3[arp_pat[i]], arp_kind, arp_vol * (0.7 if sparse else 1.0), d=0.06, s=0.25)
        for st in hat_pat:
            s.hat(b, st, 0.05 if st % 4 else 0.035)
        if not sparse:
            for st in kick_pat:
                s.kick(b, st)
            for st in snare_pat:
                s.snare(b, st)


def make_work1() -> np.ndarray:
    s = Song(96, 16, 21)
    prog = ["Dm", "Dm", "Bb", "C", "Dm", "Dm", "Gm", "A"] * 2
    backing(s, prog, 8, [(0, 2, 0), (4, 2, 0), (8, 2, 1), (12, 2, 0)], [0, 1, 2, 3, 2, 1, 2, 3],
            [2, 6, 10, 14], [0, 8], [])
    a = [[(0, 4, "D5"), (4, 2, "F5"), (6, 2, "E5"), (8, 4, "D5"), (12, 4, "A4")],
         [(4, 2, "C5"), (6, 2, "D5"), (8, 6, "E5")],
         [(0, 4, "D5"), (4, 2, "F5"), (6, 2, "G5"), (8, 4, "F5"), (12, 4, "D5")],
         [(0, 6, "E5"), (6, 2, "C5"), (8, 8, "G4")],
         [(0, 4, "D5"), (4, 2, "F5"), (6, 2, "E5"), (8, 4, "D5"), (12, 4, "A4")],
         [(0, 2, "A5"), (2, 2, "G5"), (4, 4, "F5"), (8, 4, "E5"), (12, 4, "D5")],
         [(0, 4, "Bb4"), (4, 4, "D5"), (8, 6, "G5")],
         [(0, 4, "E5"), (4, 4, "C#5"), (8, 8, "A4")]]
    for b, notes in enumerate(a):
        lead(s, b, notes, "p50", 0.13)
    # B: 선율이 빠지고 모니터 신호음 같은 높은 점만
    for b in range(8, 16):
        ch = tones(prog[b], 5)
        s.note(b, 0, 2, ch[2], "p12", 0.07, d=0.08, s=0.15)
        if b % 2:
            s.note(b, 10, 2, ch[0], "p12", 0.06, d=0.08, s=0.15)
        if b >= 12:
            s.note(b, 6, 2, ch[1], "p12", 0.05, d=0.08, s=0.15)
    return s.render(echo_steps=3.0, fb=0.3, wet=0.32, lp=6500)


def make_work2() -> np.ndarray:
    s = Song(106, 16, 31)
    prog = ["Em", "C", "G", "D", "Em", "C", "Am", "B"] * 2
    backing(s, prog, 8, [(0, 2, 0), (2, 2, 2), (4, 2, 0), (8, 2, 0), (10, 2, 1), (12, 2, 0), (14, 2, 2)],
            [0, 2, 1, 2, 3, 2, 1, 2], [2, 6, 10, 14, 15], [0, 6, 8], [4, 12], arp_vol=0.055)
    a = [[(0, 2, "E5"), (2, 2, "G5"), (4, 4, "B5"), (8, 2, "A5"), (10, 2, "G5"), (12, 4, "E5")],
         [(0, 4, "G5"), (4, 4, "E5"), (8, 4, "C5"), (12, 4, "E5")],
         [(0, 2, "D5"), (2, 2, "G5"), (4, 4, "B5"), (8, 4, "A5"), (12, 4, "G5")],
         [(0, 6, "F#5"), (6, 2, "D5"), (8, 8, "A4")],
         [(0, 2, "E5"), (2, 2, "G5"), (4, 4, "B5"), (8, 2, "D6"), (10, 2, "B5"), (12, 4, "G5")],
         [(0, 4, "E5"), (4, 4, "G5"), (8, 6, "C6")],
         [(0, 2, "A5"), (2, 2, "C6"), (4, 2, "A5"), (6, 2, "E5"), (8, 4, "C5"), (12, 4, "E5")],
         [(0, 4, "D#5"), (4, 4, "F#5"), (8, 8, "B4")]]
    for b, notes in enumerate(a):
        lead(s, b, notes, "p25", 0.13)
    for b in range(8, 16):       # B: 한 옥타브 아래에서 긴 음으로 되받음
        ch = tones(prog[b], 4)
        s.note(b, 0, 7, ch[2], "p50", 0.07, 0.004, d=0.3, s=0.5)
        s.note(b, 8, 7, ch[1 if b % 2 else 0], "p50", 0.07, 0.004, d=0.3, s=0.5)
    return s.render(echo_steps=3.0, fb=0.28, wet=0.28, lp=6800)


def make_work3() -> np.ndarray:
    s = Song(112, 16, 41)
    prog = ["Cm", "Ab", "Fm", "G", "Cm", "Eb", "Ddim", "G"] * 2
    backing(s, prog, 8, [(0, 2, 0), (3, 1, 0), (4, 2, 2), (8, 2, 0), (11, 1, 0), (12, 2, 1)],
            [0, 3, 1, 4, 2, 5, 1, 4], [0, 2, 4, 6, 8, 10, 12, 14], [0, 7, 8], [4, 12], arp_kind="p12", arp_vol=0.06, bass_vol=0.27)
    a = [[(0, 4, "C5"), (4, 4, "Eb5"), (8, 2, "G5"), (10, 2, "F5"), (12, 4, "Eb5")],
         [(0, 6, "C5"), (6, 2, "Ab4"), (8, 8, "Eb5")],
         [(0, 2, "F5"), (2, 2, "Ab5"), (4, 4, "G5"), (8, 4, "F5"), (12, 4, "C5")],
         [(0, 4, "D5"), (4, 4, "B4"), (8, 8, "G4")],
         [(0, 2, "C5"), (2, 2, "G5"), (4, 4, "Eb5"), (8, 2, "C5"), (10, 2, "D5"), (12, 4, "Eb5")],
         [(0, 4, "G5"), (4, 4, "Bb5"), (8, 4, "G5"), (12, 4, "Eb5")],
         [(0, 4, "F5"), (4, 4, "Ab5"), (8, 8, "D5")],
         [(0, 2, "B4"), (2, 2, "D5"), (4, 4, "G5"), (8, 8, "B5")]]
    for b, notes in enumerate(a):
        lead(s, b, notes, "p25", 0.12, vib=0.006)
    for b in range(8, 16):       # B: 반음 부딪히는 두 음이 번갈아 (불안)
        ch = tones(prog[b], 4)
        for st in (0, 8):
            s.note(b, st, 3, ch[0], "p50", 0.06, d=0.2, s=0.4)
            s.note(b, st + 4, 3, ch[1], "p50", 0.055, d=0.2, s=0.4)
        if b >= 12:
            s.note(b, 14, 2, tones(prog[b], 5)[2], "p12", 0.06, d=0.08, s=0.15)
    return s.render(echo_steps=3.0, fb=0.3, wet=0.3, lp=6200)


def make_final() -> np.ndarray:
    s = Song(128, 16, 51)
    prog = ["Am", "Am", "Bb", "Bb", "Am", "Am", "F", "E"] * 2
    bass = [(i, 1, [0, 0, 2, 0][i % 4]) for i in range(16)]       # 16분음표로 몰아치는 베이스
    backing(s, prog, 8, bass, [0, 2, 1, 2, 3, 2, 1, 2, 0, 2, 4, 2, 3, 2, 1, 2],
            list(range(0, 16, 2)) + [15], [0, 4, 8, 12], [4, 12], arp_kind="p12", arp_vol=0.05, bass_vol=0.24)
    a = [[(0, 2, "A5"), (4, 2, "A5"), (8, 2, "E5"), (10, 2, "F5"), (12, 4, "E5")],
         [(0, 2, "A5"), (4, 2, "A5"), (8, 2, "C6"), (10, 2, "B5"), (12, 4, "A5")],
         [(0, 2, "Bb5"), (4, 2, "Bb5"), (8, 2, "F5"), (10, 2, "G5"), (12, 4, "F5")],
         [(0, 4, "D6"), (4, 4, "Bb5"), (8, 8, "F5")],
         [(0, 2, "A5"), (4, 2, "A5"), (8, 2, "E5"), (10, 2, "F5"), (12, 4, "E5")],
         [(0, 4, "E6"), (4, 4, "C6"), (8, 4, "A5"), (12, 4, "E5")],
         [(0, 2, "F5"), (2, 2, "A5"), (4, 4, "C6"), (8, 4, "A5"), (12, 4, "F5")],
         [(0, 4, "G#5"), (4, 4, "B5"), (8, 6, "E6")]]
    for b, notes in enumerate(a):
        lead(s, b, notes, "p50", 0.12, vib=0.005)
    for b in range(8, 16):       # B: 경보처럼 두 음이 오르내림
        hi = "F6" if prog[b] in ("Am", "F") else "F6"
        lo = "E6" if prog[b] != "Bb" else "D6"
        for st in range(0, 16, 4):
            s.note(b, st, 1.6, hi if (st // 4) % 2 == 0 else lo, "p12", 0.06, d=0.06, s=0.2)
        ch = tones(prog[b], 4)
        s.note(b, 0, 15, ch[0], "p25", 0.045, a=0.05, d=0.5, s=0.7)
    return s.render(echo_steps=3.0, fb=0.25, wet=0.25, lp=7000)


def save(name: str, data: np.ndarray) -> None:
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(data, -1, 1) * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        wav = f.name
    wavfile.write(wav, SR, pcm)
    dst = os.path.join(OUT, f"bgm_{name}.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "3", dst], check=True)
    os.remove(wav)
    print(f"{dst}  {len(data) / SR:.1f}초  {os.path.getsize(dst) // 1024}KB")


if __name__ == "__main__":
    only = sys.argv[1:]
    for nm, fn in [("title", make_title), ("work1", make_work1), ("work2", make_work2), ("work3", make_work3), ("final", make_final)]:
        if not only or nm in only:
            save(nm, fn())
