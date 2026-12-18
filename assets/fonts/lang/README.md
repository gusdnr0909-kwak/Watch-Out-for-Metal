# 언어별 글꼴

설정 > 언어 목록에서 언어 이름을 그 나라 글꼴로 쓰는 데 쓰고, 본문 번역이 들어오면 그 언어 화면의 글꼴로 씁니다.
어느 언어가 어느 글꼴을 쓰는지는 `scripts/ui/lang.gd` 의 `FONTS` · `FALLBACKS`.
모두 상업적 이용과 재배포가 허용된 무료 글꼴입니다.

| 언어 | 파일 | 글꼴 | 라이선스 | 받은 곳 |
| --- | --- | --- | --- | --- |
| 한국어, 라틴 문자 8개 언어, 러시아어 · 우크라이나어 | `../Galmuri11.ttf` (게임 기본 글꼴) | Galmuri11 | SIL OFL 1.1 | https://github.com/quiple/galmuri |
| 일본어 | `PixelMplus12-Regular.ttf` | PixelMplus12 (2013-06-02) | M+ FONTS LICENSE | https://github.com/itouhiro/PixelMplus |
| 중국어 간체 | `ark-pixel-12px-proportional-zh_hans.ttf` | Ark Pixel 12px 方舟像素字体 (2026.11.10) | SIL OFL 1.1 | https://github.com/TakWolf/ark-pixel-font |
| 중국어 번체 | `Cubic_11.ttf` | Cubic 11 俐方體11號 (1.451) | SIL OFL 1.1 | https://github.com/ACh-K/Cubic-11 |
| 태국어 | `UnifontThai.ttf` | GNU Unifont 15.1.01 에서 태국 문자만 추리고 점 크기를 맞춘 것 | SIL OFL 1.1 (GPL 2+ 와 이중) | https://unifoundry.com/unifont/ |

`UnifontThai.ttf` 다시 만들기 (Unifont 는 16칸, 다른 글꼴은 12칸이라 같은 글씨 크기에서 점 크기가 같아지게 키움):

```
python3 tools/make_thai_font.py unifont.otf assets/fonts/lang/UnifontThai.ttf
```

굵은 글씨는 Galmuri11-Bold 에 글자가 다 있는 언어(한국어 · 영어 · 스페인어 · 포르투갈어 · 독일어 · 이탈리아어 · 프랑스어)만 그 글꼴을 쓰고,
나머지 언어는 보통 글꼴을 굵게 그려서 씁니다 (`Lang.ui_font`).

태국어는 도트 전용 무료 글꼴이 드물어 16칸 비트맵인 Unifont 를 씁니다. 더 어울리는 태국어 도트 글꼴을 구하면 `FONTS["th"]` 한 줄만 바꾸면 됩니다.
