#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
coverage_report.py — katvuse aruanne.

Loeb linkide nimekirjad (master.txt, community.txt) ja koostab ülevaate, mitu
URL-i on igas põhikategoorias ja koondgrupis ning millised domeenid domineerivad.
Aitab märgata üle-/alaesindatud valdkondi ja suunata uute linkide kogumist.

Kasutamine:
    python3 coverage_report.py [--files "master.txt community.txt"]
                               [--out exports/coverage.json]

Väljund:
    - exports/coverage.json (masinloetav)
    - kokkuvõte terminalis
"""
from __future__ import annotations

import argparse
import json
import os
import re
from collections import Counter, defaultdict
from urllib.parse import urlparse

TOP_RE = re.compile(r"^# ===== (.+?) =====$")
COH_RE = re.compile(r"^# === (.+?) ===$")


def parse_lists(files: list[str]) -> list[dict]:
    rows: list[dict] = []
    for path in files:
        if not os.path.isfile(path):
            continue
        is_community = os.path.basename(path) == "community.txt"
        top: str | None = None
        cohort: str | None = None
        sub: str | None = None
        with open(path, encoding="utf-8") as fh:
            for raw in fh:
                line = raw.strip()
                if not line:
                    continue
                if line.startswith("#"):
                    m_top = TOP_RE.match(line)
                    m_coh = COH_RE.match(line)
                    if m_top:
                        top = m_top.group(1)
                        cohort = None
                        sub = None
                    elif m_coh:
                        cohort = m_coh.group(1)
                        sub = None
                    elif top is not None:
                        # alakategooria või selgitav kommentaar koondgrupi sees
                        sub = line.lstrip("#").strip()
                    continue

                url = line
                if " # " in line:
                    url = line.split(" # ", 1)[0].strip()
                if not re.match(r"^https?://", url):
                    continue
                rows.append({
                    "url": url,
                    "top": top or ("Kogukonna lingid" if is_community else "(määramata)"),
                    "cohort": cohort or "",
                    "sub": sub or "",
                })
    return rows


def aggregate(rows: list[dict]):
    by_top: dict = defaultdict(lambda: {"urlid": 0, "koondgrupid": defaultdict(int)})
    domains: Counter = Counter()
    for r in rows:
        by_top[r["top"]]["urlid"] += 1
        if r["cohort"]:
            by_top[r["top"]]["koondgrupid"][r["cohort"]] += 1
        d = urlparse(r["url"]).netloc.lower()
        if d.startswith("www."):
            d = d[4:]
        if d:
            domains[d] += 1
    return by_top, domains


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--files", default="master.txt community.txt")
    ap.add_argument("--out", default="exports/coverage.json")
    args = ap.parse_args()

    rows = parse_lists(args.files.split())
    by_top, domains = aggregate(rows)
    total = len(rows)

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    payload = {
        "kokku": total,
        "pohikategooriad": {
            k: {"urlid": v["urlid"], "koondgrupid": dict(v["koondgrupid"])}
            for k, v in sorted(by_top.items(), key=lambda kv: -kv[1]["urlid"])
        },
        "top_domeenid": [list(p) for p in domains.most_common(20)],
    }
    with open(args.out, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, ensure_ascii=False, indent=2)

    print(f"Katvuse aruanne — URL-e kokku: {total}\n")
    for k, v in sorted(by_top.items(), key=lambda kv: -kv[1]["urlid"]):
        pct = (100.0 * v["urlid"] / total) if total else 0.0
        print(f"{k}: {v['urlid']} ({pct:.0f}%)")
        for c, n in sorted(v["koondgrupid"].items(), key=lambda kv: -kv[1]):
            print(f"    {c}: {n}")
    print("\nTop domeenid:")
    for d, n in domains.most_common(15):
        print(f"    {d}: {n}")
    print(f"\nMasinloetav väljund: {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
