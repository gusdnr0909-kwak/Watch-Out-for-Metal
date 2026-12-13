#!/usr/bin/env python3
"""캐릭터 전용 대사(tools/char_lines/*.txt) → scripts/data/char_lines.json (+ 목록 md).

원고 형식:
    #01 한 줄 인물 메모
    job: 차트 직업 칸에 적힐 말 (없으면 나이에 맞춰 자동: 학생 등)
    enter: 대사 | 대사 | 대사
    change: … / item: … / wrong: … / angry: … / refer: … / idle: …
상황마다 정확히 3줄. 번호는 roster.json 에 있어야 함.

    python3 tools/build_char_lines.py [목록.md]
"""
import glob, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KINDS = ["enter", "change", "item", "wrong", "angry", "refer", "idle"]
KIND_KO = {"enter": "들어올 때", "change": "검사복 갈아입을 때", "item": "물건 뗄 때", "wrong": "엉뚱한 곳을 눌렀을 때",
           "angry": "화나서 나갈 때", "refer": "진료과로 이관할 때", "idle": "오래 기다릴 때"}
PER_KIND = 3
MAX_LEN = 34


def main():
    roster = json.load(open(os.path.join(ROOT, "art_source/characters/roster.json"), encoding="utf-8"))
    out, notes, errors = {}, {}, []
    cur = None
    for path in sorted(glob.glob(os.path.join(ROOT, "tools/char_lines/*.txt"))):
        for n, raw in enumerate(open(path, encoding="utf-8"), 1):
            line = raw.strip()
            if not line:
                continue
            where = "%s:%d" % (os.path.basename(path), n)
            if line.startswith("#"):
                head = line[1:].split(None, 1)
                cur = head[0]
                if cur in out:
                    errors.append("%s 번호 중복 %s" % (where, cur))
                if cur not in roster:
                    errors.append("%s 명단에 없는 번호 %s" % (where, cur))
                out[cur] = {}
                notes[cur] = head[1] if len(head) > 1 else ""
                continue
            kind, _, body = line.partition(":")
            kind = kind.strip()
            if kind == "job" and cur is not None:
                out[cur]["job"] = body.strip()
                continue
            if cur is None or kind not in KINDS:
                errors.append("%s 알 수 없는 줄: %s" % (where, line[:30]))
                continue
            lines = [t.strip() for t in body.split("|") if t.strip()]
            if len(lines) != PER_KIND:
                errors.append("%s %s %s: %d줄 (3줄이어야 함)" % (where, cur, kind, len(lines)))
            for t in lines:
                if len(t) > MAX_LEN:
                    errors.append("%s %s %s: 너무 김(%d자) %s" % (where, cur, kind, len(t), t))
            out[cur][kind] = lines
    for cid, d in out.items():
        for k in KINDS:
            if k not in d:
                errors.append("%s: %s 없음" % (cid, k))
    missing = [c for c in sorted(roster) if c not in out and c != "100"]
    if missing:
        errors.append("대사 없는 캐릭터: %s" % ", ".join(missing))
    seen = {}
    for cid, d in out.items():
        for k, ls in d.items():
            if k == "job":
                continue
            for t in ls:
                if t in seen and seen[t] != cid:
                    errors.append("같은 대사가 두 캐릭터에: %s (%s, %s)" % (t, seen[t], cid))
                seen[t] = cid
    if errors:
        print("\n".join(errors))
        sys.exit(1)
    dst = os.path.join(ROOT, "scripts/data/char_lines.json")
    json.dump(dict(sorted(out.items())), open(dst, "w", encoding="utf-8"), ensure_ascii=False, indent=0)
    total = sum(len(d[k]) for d in out.values() for k in KINDS)
    print("캐릭터 %d명, 대사 %d줄 → %s" % (len(out), total, os.path.relpath(dst, ROOT)))
    if len(sys.argv) > 1:
        md = ["# 캐릭터 전용 대사 목록 (%d명 · %d줄)" % (len(out), total), "",
              "캐릭터마다 상황 7가지 × 3줄. 게임에서는 전용 대사와 공통 대사(환자_대사_목록.md)를 반반 섞어 뽑습니다. 문장과 인물 설정은 Claude 작성.", ""]
        for cid in sorted(out, key=lambda c: int(c)):
            r = roster[cid]
            md.append("## %s %s (%s %d세) — %s" % (cid, r["name"], "여" if r["sex"] == "F" else "남", r["age"], notes[cid]))
            if out[cid].get("job"):
                md.append("- **차트 직업**: %s" % out[cid]["job"])
            for k in KINDS:
                md.append("- **%s**: %s" % (KIND_KO[k], " / ".join(out[cid][k])))
            md.append("")
        open(sys.argv[1], "w", encoding="utf-8").write("\n".join(md))
        print("목록 →", sys.argv[1])


if __name__ == "__main__":
    main()
