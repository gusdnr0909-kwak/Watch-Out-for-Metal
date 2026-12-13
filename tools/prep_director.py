#!/usr/bin/env python3
"""원장 그림(사용자 제공, art_source/credits/원장_57_일상복_{정면,후면}.png)을 게임용으로 다듬습니다.
마지막 주(근무일 D20~)에 원장이 화면 왼쪽 아래로 들어와 한마디 하고 돌아서 나가는 연출에 씁니다 (2026-12-12 사용자 승인).
여백을 잘라 내고 절반 크기로 줄여 assets/credits/director_{front,back}.png 로 저장합니다. 두 그림은 같은 틀(같은 크기·발 위치)로 자릅니다.

    python3 tools/prep_director.py
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art_source" / "credits"
OUT = ROOT / "assets" / "credits"
SCALE = 0.5
PAD = 4


def main() -> None:
    imgs = {v: Image.open(SRC / f"원장_57_일상복_{k}.png").convert("RGBA") for k, v in (("정면", "front"), ("후면", "back"))}
    boxes = [im.getchannel("A").point(lambda a: 255 if a > 16 else 0).getbbox() for im in imgs.values()]
    box = (min(b[0] for b in boxes) - PAD, min(b[1] for b in boxes) - PAD, max(b[2] for b in boxes) + PAD, max(b[3] for b in boxes) + PAD)
    for view, im in imgs.items():
        c = im.crop(box)
        size = (round(c.width * SCALE), round(c.height * SCALE))
        c = c.resize(size, Image.NEAREST)
        # 흐린 가장자리 정리: 거의 투명한 점은 지움
        a = c.getchannel("A").point(lambda v: 0 if v < 40 else 255)
        c.putalpha(a)
        c.save(OUT / f"director_{view}.png")
        print(view, c.size)


if __name__ == "__main__":
    main()
