#!/usr/bin/env python3
"""캐릭터 옷 그림(신체·검사복·일상복 × 정면·후면)을 게임 안에서 손실 압축(WebP)으로 들고 가게 .import 설정을 바꿉니다.

캐릭터 그림은 색이 수만 가지라 무손실로 넣으면 한 명에 약 3MB → 99명이면 실행 파일이 300MB를 넘습니다.
품질 0.9 손실 압축이면 한 장 약 40~60KB (한 명 약 0.3MB)로, 확대해도 거의 구분이 안 됩니다 (2026-12-10 비교).
투명도(누끼)는 그대로 유지됩니다. 액세서리(acc/)와 _cover 그림은 손대지 않습니다.
시네마틱 컷 그림(assets/story, 1280x548 46장)도 같은 방식: 무손실 한 장 약 700KB → 손실 0.9 로 다운로드 용량을 줄임 (2026-12-10).

  python3 tools/char_import_settings.py            # 바꾼 파일 수를 출력
그 뒤 godot --headless --import 을 한 번 더 돌리면 바뀐 설정으로 다시 가져옵니다.
"""
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
DIRS = [os.path.join(ROOT, "assets", "characters"), os.path.join(ROOT, "assets", "characters_special")]
RX = re.compile(r"_(신체|검사복|일상복)_(정면|후면)\.png\.import$")
STORY_DIR = os.path.join(ROOT, "assets", "story")
STORY_RX = re.compile(r"^story_.*\.png\.import$")
QUALITY = "0.9"


def main():
    changed = 0
    for base, rx in [(d, RX) for d in DIRS] + [(STORY_DIR, STORY_RX)]:
        for dp, _, fns in os.walk(base):
            if os.path.basename(dp) == "acc":
                continue
            for f in fns:
                if not rx.search(f):
                    continue
                p = os.path.join(dp, f)
                s = open(p, encoding="utf-8").read()
                t = re.sub(r"(?m)^compress/mode=\d+$", "compress/mode=1", s)
                t = re.sub(r"(?m)^compress/lossy_quality=[\d.]+$", "compress/lossy_quality=" + QUALITY, t)
                if t != s:
                    open(p, "w", encoding="utf-8").write(t)
                    changed += 1
    print("바꾼 설정:", changed)
    return changed


if __name__ == "__main__":
    sys.exit(0 if main() >= 0 else 1)
