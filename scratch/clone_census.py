#!/usr/bin/env python3
"""Rank repeated code blocks across the test suites.

Reads every tests/**/*.sh, normalizes each line (comments, blank lines and
indentation dropped, quoted strings and numbers folded), and reports every
run of at least WINDOW normalized lines that occurs in two or more places,
longest and most-repeated first. A hit is a candidate for a harness helper
or a shared fixture; the ranking is the starting list for a simplify pass,
not a verdict.

Run from the checkout root:

    python3 -I scratch/clone_census.py [--window N] [--top N] [--same-file]

--same-file also counts repeats inside one file (off by default: a suite's
cases often share a setup line or two on purpose); --fold-strings treats
every quoted string as equal, which finds structural clones at the price of
pairing unrelated fixtures. Output is text on stdout; redirect under local/
to keep it.
"""

import argparse
import os
import re
import sys
from collections import defaultdict

SKIP = re.compile(r"^\s*(#|$)")
STR = re.compile(r"'[^']*'|\"[^\"]*\"")
NUM = re.compile(r"\b\d+\b")
WS = re.compile(r"\s+")
args_keep_strings = True
TRIVIAL = {
    "fi",
    "done",
    "}",
    "{",
    "else",
    "then",
    "do",
    "esac",
    ";;",
    "return 0",
    "return 1",
    "S",
    "",
}


def normalize(line):
    line = line.strip()
    if SKIP.match(line):
        return None
    if not args_keep_strings:
        line = STR.sub("S", line)
    line = NUM.sub("0", line)
    return WS.sub(" ", line)


def load(root):
    files = {}
    for dirpath, _, names in os.walk(root):
        for name in sorted(names):
            if not name.endswith(".sh"):
                continue
            path = os.path.join(dirpath, name)
            rows = []
            with open(path, encoding="utf-8", errors="replace") as fh:
                for lineno, raw in enumerate(fh, 1):
                    norm = normalize(raw)
                    if norm is None:
                        continue
                    rows.append((lineno, norm, raw.rstrip("\n")))
            files[os.path.relpath(path)] = rows
    return files


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--window", type=int, default=6)
    ap.add_argument("--top", type=int, default=40)
    ap.add_argument("--same-file", action="store_true")
    ap.add_argument(
        "--fold-strings", action="store_true", help="treat every quoted string as equal"
    )
    ap.add_argument("--root", default="tests")
    args = ap.parse_args()
    global args_keep_strings
    args_keep_strings = not args.fold_strings

    files = load(args.root)
    w = args.window
    seen = defaultdict(list)
    for path, rows in files.items():
        for i in range(len(rows) - w + 1):
            key = tuple(r[1] for r in rows[i : i + w])
            if sum(1 for k in key if k not in TRIVIAL) < w // 2 + 1:
                continue
            seen[key].append((path, i))

    # Grow each repeated window to its maximal extent so one clone is one row.
    groups = []
    used = set()
    for key, places in seen.items():
        if len(places) < 2:
            continue
        if not args.same_file and len({p for p, _ in places}) < 2:
            continue
        first = places[0]
        if first in used:
            continue
        kept = []
        for path, i in places:
            if any(p == path and abs(i - j) < w for p, j in kept):
                continue
            kept.append((path, i))
        places = kept
        if len(places) < 2:
            continue
        length = w
        while True:
            ext = []
            ok = True
            for path, i in places:
                rows = files[path]
                if i + length >= len(rows):
                    ok = False
                    break
                ext.append(rows[i + length][1])
            if not ok or len(set(ext)) != 1:
                break
            length += 1
        for path, i in places:
            for j in range(i, i + length - w + 1):
                used.add((path, j))
        groups.append((length, places))

    groups.sort(key=lambda g: (g[0] * len(g[1]), g[0]), reverse=True)
    total = sum((g[0]) * (len(g[1]) - 1) for g in groups)
    print(
        f"{len(groups)} clone groups, {total} duplicated lines beyond the first copy (window {w})\n"
    )
    for length, places in groups[: args.top]:
        print(f"== {length} lines x {len(places)} places")
        for path, i in places:
            rows = files[path]
            print(f"   {path}:{rows[i][0]}-{rows[i + length - 1][0]}")
        path, i = places[0]
        for row in files[path][i : i + min(length, 8)]:
            print(f"   | {row[2]}")
        if length > 8:
            print(f"   | ... ({length - 8} more)")
        print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
