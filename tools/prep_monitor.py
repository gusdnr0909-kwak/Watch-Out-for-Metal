#!/usr/bin/env python3
"""사용자가 준 엑스레이 열람 모니터 그림(꺼짐·켜짐)을 게임용으로 정리합니다.

두 그림을 같은 틀로 꼭 맞게 자르고(알파 0/255, 가장 큰 덩어리만), 화면의 검은 칸 자리를 찾아 알려 줍니다.
출력된 SCREEN 값을 scripts/work/xray_monitor.gd 의 SCREEN 에 옮겨 적습니다.

usage: prep_monitor.py 꺼짐.png 켜짐.png <출력 폴더>      (xray_monitor_off.png / xray_monitor_on.png 로 저장)
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage


def biggest(mask):
    lab, k = ndimage.label(mask)
    sizes = ndimage.sum(mask, lab, range(1, k + 1))
    return lab == (int(np.argmax(sizes)) + 1)


def main():
    off, on, out = sys.argv[1], sys.argv[2], sys.argv[3]
    imgs = [np.array(Image.open(f).convert("RGBA")) for f in (off, on)]
    keep = ndimage.binary_fill_holes(biggest(imgs[0][:, :, 3] >= 128) | biggest(imgs[1][:, :, 3] >= 128))
    ys, xs = np.where(keep)
    x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    for a, name in zip(imgs, ("xray_monitor_off.png", "xray_monitor_on.png")):
        a[:, :, 3] = np.where(keep, 255, 0)
        im = Image.fromarray(a[y0:y1, x0:x1], "RGBA")
        im.save(f"{out}/{name}")
        print(f"{out}/{name}", im.size)
    # 화면 칸: 완전히 검은 가장 큰 덩어리
    a = imgs[0][y0:y1, x0:x1]
    black = biggest((a[:, :, 3] > 0) & (a[:, :, :3].max(axis=2) < 8))
    ys, xs = np.where(black)
    print("SCREEN = Rect2(%d, %d, %d, %d)" % (xs.min(), ys.min(), xs.max() - xs.min() + 1, ys.max() - ys.min() + 1))


if __name__ == "__main__":
    main()
