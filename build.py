#!/usr/bin/env python3
"""data/patterns.csv を埋め込んで dist/index.html を生成する。

    python3 build.py

CSV は thefifthmatt さんの「Elden Ring Nightreign map patterns」スプレッドシートの
Patterns シートを CSV で書き出したもの（1 行目: 種別、2 行目: 場所名、3 行目以降: パターン）。
"""
import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "src" / "template.html"
CSV = ROOT / "data" / "patterns.csv"
OUT = ROOT / "dist" / "index.html"
LAST_COL = 67  # Nightlord(1) 〜 Scale-Bearing Merchant(67)


def build_data() -> dict:
    with CSV.open(encoding="utf-8", newline="") as f:
        rows = list(csv.reader(f))
    cat_row, loc_row, body = rows[0], rows[1], rows[2:]

    values = [""]          # 文字列を番号に置き換えて詰める（0 は空欄）
    index = {"": 0}

    def vid(s: str) -> int:
        if s not in index:
            index[s] = len(values)
            values.append(s)
        return index[s]

    cols = [{"c": c, "cat": cat_row[c], "loc": loc_row[c]} for c in range(1, LAST_COL + 1)]
    data = [[int(r[0])] + [vid(r[c]) for c in range(1, LAST_COL + 1)] for r in body if r and r[0].strip()]
    return {"cols": cols, "V": values, "rows": data}


def main() -> None:
    data = build_data()
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")
    html = SRC.read_text(encoding="utf-8")
    if html.count("__DATA__") != 1:
        raise SystemExit("template.html に __DATA__ がちょうど 1 つ必要です")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(html.replace("__DATA__", payload), encoding="utf-8")
    print(f"{OUT.relative_to(ROOT)}: {len(data['rows'])} patterns, {OUT.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
