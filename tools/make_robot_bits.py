#!/usr/bin/env python3
"""103번 로봇을 누르면 튀어나오는 조각 그림(나사·볼트·너트·스프링·톱니·와셔)을 만듭니다.

    python3 tools/make_robot_bits.py        →  assets/fx/robot_bit_0..5.png

액세서리류 작은 도트라 Claude 가 직접 찍음 (2026-12-12 코디네이터 메모: 나사 조각은 직접 그려도 됨).
글자 하나가 한 칸. 색은 아래 PAL.
"""
import os
from PIL import Image

PAL = {
    ".": (0, 0, 0, 0),
    "k": (46, 25, 32, 255),      # 외곽선 (캐릭터 외곽선과 같은 색)
    "w": (240, 244, 246, 255),   # 반짝임
    "l": (201, 206, 211, 255),   # 밝은 쇠
    "m": (150, 158, 166, 255),   # 쇠
    "d": (98, 106, 116, 255),    # 어두운 쇠
    "o": (242, 122, 34, 255),    # 로봇 주황
    "b": (176, 84, 24, 255),     # 어두운 주황
    "y": (228, 190, 80, 255),    # 황동
    "n": (168, 130, 46, 255),    # 어두운 황동
}

BITS = [
    # 0 십자 나사
    ["..kkkkkk..",
     ".kllwwllk.",
     "klllkklllk",
     "kmlkkkklmk",
     "kmmlkklmmk",
     ".kkmmmmkk.",
     "...kmlk...",
     "...kdmk...",
     "...kmlk...",
     "...kdmk...",
     "...kmlk...",
     "....kk...."],
    # 1 육각 볼트
    [".kkkkkkkk.",
     "kowwooobbk",
     "kooooooobk",
     ".kkkkkkkk.",
     "...klmk...",
     "...kddk...",
     "...klmk...",
     "...kddk...",
     "...klmk...",
     "...kddk...",
     "....kk...."],
    # 2 너트
    ["...kkkk...",
     ".kkyyyykk.",
     "kywyyyyynk",
     "kyyykkyynk",
     "kyyk..kynk",
     "kyyk..kynk",
     "kyyykkynnk",
     "knyyyynnnk",
     ".kknnnnkk.",
     "...kkkk..."],
    # 3 스프링
    ["..kkkkkk..",
     ".kllllllk.",
     ".kkkkkkmk.",
     ".kllllllk.",
     ".kmkkkkkk.",
     ".kllllllk.",
     ".kkkkkkmk.",
     ".kllllllk.",
     ".kmkkkkkk.",
     ".kllllllk.",
     "..kkkkkk.."],
    # 4 톱니
    ["....kk....",
     ".kk.kok.kk",
     "kokkoookok",
     ".koooooook",
     "kkoookkook",
     "kooook.kok",
     "kkoookkook",
     ".koooobbok",
     "kokkobbkok",
     ".kk.kbk.kk",
     "....kk...."],
    # 5 와셔
    ["..kkkkkk..",
     ".klwllllk.",
     "klllkkmmmk",
     "kllk..kmmk",
     "kllk..kmdk",
     "klmmkkmddk",
     ".kmmmdddk.",
     "..kkkkkk.."],
]


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, "assets", "fx")
    os.makedirs(out, exist_ok=True)
    for i, rows in enumerate(BITS):
        w = max(len(r) for r in rows)
        im = Image.new("RGBA", (w, len(rows)), (0, 0, 0, 0))
        for y, r in enumerate(rows):
            for x, ch in enumerate(r):
                im.putpixel((x, y), PAL[ch])
        im.save(os.path.join(out, "robot_bit_%d.png" % i))
    print("조각 %d개 →" % len(BITS), out)


if __name__ == "__main__":
    main()
