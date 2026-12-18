#!/usr/bin/env python3
"""태국어 글꼴 만들기: GNU Unifont 에서 태국 문자만 추리고, 다른 도트 글꼴과 점 크기가 같아지게 키움.

  python3 tools/make_thai_font.py /usr/share/fonts/opentype/unifont/unifont.otf assets/fonts/lang/UnifontThai.ttf

Unifont 는 16칸짜리 비트맵 글꼴이고 게임의 다른 글꼴(Galmuri11 등)은 12칸짜리라, 같은 글씨 크기로 쓰면 태국어만 3/4 로 작게 나옵니다.
그래서 글꼴 안의 "한 글자 칸 크기(unitsPerEm)" 를 3/4 로 줄여, 같은 글씨 크기에서 점 하나의 크기가 같아지게 합니다 (획 모양은 그대로).
Unifont 는 SIL OFL 1.1 (GPL 2+ 와 이중)이고 예약된 글꼴 이름이 없어 이렇게 고친 것을 같이 배포할 수 있습니다.
"""
import sys

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont, newTable

KEEP = "U+0E00-0E7F,U+200B-200D,U+25CC"       # 태국 문자만. 숫자·문장 부호·빈칸은 게임 기본 글꼴 것을 씀


# 뒤에 위·아래 부호가 붙지 않는 모음·기호: 칸을 글자 폭에 맞게 좁힘.
# Unifont 는 모든 글자가 같은 폭(8칸)이라 "เ" 처럼 가는 글자 양옆이 비어 "เ ครื่อง" 처럼 벌어져 보임.
# 자음은 그대로 둠: 위·아래 부호가 "앞 글자 칸이 8칸"이라고 보고 그려져 있어서, 자음 칸을 줄이면 부호가 어긋남
TIGHT = [0x0E2F, 0x0E30, 0x0E32, 0x0E40, 0x0E41, 0x0E42, 0x0E43, 0x0E44, 0x0E45, 0x0E46]


def tighten(font):
    px = font["head"].unitsPerEm // 16
    cmap = font.getBestCmap()
    glyf = font["glyf"]
    for cp in TIGHT:
        name = cmap.get(cp)
        if not name:
            continue
        g = glyf[name]
        g.recalcBounds(glyf)
        if g.numberOfContours <= 0:
            continue
        dx = px - g.xMin                    # 왼쪽 여백 1칸
        g.coordinates.translate((dx, 0))
        g.recalcBounds(glyf)
        font["hmtx"][name] = (g.xMax + px, g.xMin)      # 오른쪽 여백 1칸


def main(src, dst):
    font = TTFont(src)
    opt = Options()
    opt.layout_features = ["*"]
    opt.name_IDs = ["*"]
    opt.notdef_outline = True
    sub = Subsetter(opt)
    unis = []
    for part in KEEP.split(","):
        a, _, b = part[2:].partition("-")
        unis += range(int(a, 16), int(b or a, 16) + 1)
    sub.populate(unicodes=unis)
    sub.subset(font)
    # CFF 윤곽 → TrueType 윤곽 (점으로만 된 글꼴이라 모양은 똑같음)
    order = font.getGlyphOrder()
    gs = font.getGlyphSet()
    glyf = newTable("glyf")
    glyf.glyphOrder = order
    glyf.glyphs = {}
    for name in order:
        pen = TTGlyphPen(gs)
        gs[name].draw(Cu2QuPen(pen, 1.0, reverse_direction=True))
        glyf.glyphs[name] = pen.glyph()
    font["glyf"] = glyf
    font["loca"] = newTable("loca")
    del font["CFF "]
    if "VORG" in font:
        del font["VORG"]
    font.sfntVersion = "\x00\x01\x00\x00"
    maxp = font["maxp"]
    maxp.tableVersion = 0x00010000
    for k in ["maxZones", "maxTwilightPoints", "maxStorage", "maxFunctionDefs", "maxInstructionDefs", "maxStackElements",
              "maxSizeOfInstructions", "maxComponentElements", "maxPoints", "maxContours", "maxCompositePoints",
              "maxCompositeContours", "maxComponentDepth"]:
        setattr(maxp, k, 1 if k == "maxZones" else 0)
    font["post"].formatType = 3.0
    font["post"].extraNames = []
    font["post"].mapping = {}
    tighten(font)
    font["head"].unitsPerEm = int(round(font["head"].unitsPerEm * 3 / 4))
    font["head"].indexToLocFormat = 0
    font.save(dst)
    print(dst, "글자", len(order), "unitsPerEm", font["head"].unitsPerEm)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
