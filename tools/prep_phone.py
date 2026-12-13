#!/usr/bin/env python3
"""사용자가 준 스마트폰(통화 중) 그림을 게임용으로 정리합니다 (장비회사 콜 연출).

배경 잡티를 지우고(가장 큰 덩어리만, 알파 0/255) 꼭 맞게 자른 뒤,
원하는 높이로 부드럽게 줄입니다 (원본 도트 격자가 고르지 않아 칸 단위로 줄이면 작은 글자·아이콘이 뭉개짐).

usage: prep_phone.py source.png out.png [height_px]
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage


def main():
    src, out = sys.argv[1], sys.argv[2]
    out_h = int(sys.argv[3]) if len(sys.argv) > 3 else 240
    a = np.array(Image.open(src).convert("RGBA"))
    m = a[:, :, 3] >= 128
    lab, k = ndimage.label(m)
    sizes = ndimage.sum(m, lab, range(1, k + 1))
    keep = ndimage.binary_fill_holes(lab == (int(np.argmax(sizes)) + 1))
    a[:, :, 3] = np.where(keep, 255, 0)
    ys, xs = np.where(keep)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = a.shape[:2]
    im = Image.fromarray(a, "RGBA").resize((int(round(w * out_h / h)), out_h), Image.LANCZOS)
    im.save(out, optimize=True)
    print(out, im.size)


if __name__ == "__main__":
    main()
