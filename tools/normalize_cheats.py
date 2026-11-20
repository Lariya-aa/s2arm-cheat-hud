#!/usr/bin/env python3
"""Rewrite community Atmosphere cheat files into a shape S2Arm can compile into a game package.

S2Arm cannot patch code pages while a game runs: code cheats only work when its packer compiles them in,
and the packer only takes entries made purely of plain "store to main" lines. Three common community
layouts defeat that, and this tool rewrites them WITHOUT changing any instruction or address:

  1. offset register that is never written (e.g. `080E0000 ...`)        -> register 0
  2. Breeze layout: `[X]` = guard + hook write, `[X]` again under "[code cave]" = cave body,
     `[X (off)]` = restore                                              -> one `[X]` = cave body + hook write
  3. one entry mixing code writes with pointer/conditional lines        -> two same-named entries

usage: normalize_cheats.py <game folder> [file.txt ...]
       reads <game>/cheats/*.txt (or only the named files) and writes <stem>-s2arm.txt next to them.
       Two authors' files usually reuse the same code-cave space, so rewrite only the one you want compiled in.
"""
import os, re, struct, sys

SUFFIX = "-s2arm"
T0 = re.compile(r"^0([1248])([0-9A-Fa-f])([0-9A-Fa-f])00([0-9A-Fa-f]{2})$")
FOLD = re.compile(r"^20[0-9A-Fa-f]{6}$")
HEX8 = re.compile(r"^[0-9A-Fa-f]{8}$")


def ro_start(game):
    with open(os.path.join(game, "image/mac/exefs/main"), "rb") as f:
        h = f.read(0x40)
    if h[:4] != b"NSO0": raise SystemExit("exefs/main is not an NSO")
    return struct.unpack_from("<I", h, 0x24)[0]          # .rodata memory offset: everything below is code + padding


def parse(text):
    entries, cur = [], None
    for raw in text.splitlines():
        s = raw.strip()
        if not s or s.startswith("//") or s.startswith("#"): continue
        if s[0] in "[{" and s[-1] == ("]" if s[0] == "[" else "}"):
            cur = {"master": s[0] == "{", "name": s[1:-1].strip(), "lines": []}; entries.append(cur)
        elif cur is not None:
            cur["lines"].append(" ".join(s.split()))
    return entries


def store(line):
    """plain store line -> (width, region, register, address, value words) or None"""
    w = line.split(); m = T0.match(w[0]) if len(w) in (3, 4) and all(HEX8.match(x) for x in w) else None
    if not m or len(w) != (4 if m.group(1) == "8" else 3): return None
    return int(m.group(1)), int(m.group(2), 16), int(m.group(3), 16), int(m.group(4) + w[1], 16), w[2:]


def registers_written(entries):
    out = set()
    for e in entries:
        for l in e["lines"]:
            op = l.split()[0].upper()
            if store(l) or FOLD.match(op) or op[0] in "0128F": continue
            if not HEX8.match(op): return set(range(16))
            if op[0] in "34579": out.add(int(op[3], 16))
            elif op[0] in "6A": out |= {int(op[3], 16)} if op[4] != "0" else set()
            elif op[:2] == "C0": pass                     # register compare: reads only
            else: return set(range(16))
    return out


def is_code(line, ro):
    s = store(line); return bool(s and s[1] == 0 and s[2] == 0 and s[3] < ro)


def normalize(entries, ro, notes):
    written = registers_written(entries)
    for e in entries:                                     # 1. dead offset register
        for i, l in enumerate(e["lines"]):
            s = store(l)
            if s and s[2] and s[2] not in written:
                w = l.split(); e["lines"][i] = " ".join([w[0][:3] + "0" + w[0][4:]] + w[1:]); notes["reg"] += 1

    by_name = {}
    for e in entries: by_name.setdefault(e["name"], []).append(e)
    drop = set()
    for e in entries:                                     # 2. Breeze guard + cave + (off)
        L = e["lines"]
        if e["master"] or len(L) < 3 or L[0][0] != "1" or not FOLD.match(L[-1]) or not all(is_code(x, ro) for x in L[1:-1]): continue
        g = L[0].split()
        if len(g) != 3 or g[0][1] != "4" or g[0][2] != "0" or g[0][3] != "5": continue          # 4-byte "== value" on main
        gaddr, gval = int(g[0][6:8] + g[1], 16), g[2].upper()
        caves = [c for c in by_name[e["name"]] if c is not e and c["lines"] and all(is_code(x, ro) for x in c["lines"])]
        if len(caves) != 1 or not any(store(x)[3] == gaddr and store(x)[4] == [gval] for x in caves[0]["lines"]): continue
        hooks = L[1:-1]
        e["lines"] = caves[0]["lines"] + hooks; drop.add(id(caves[0])); notes["merged"] += 1
        sites = {store(x)[3] for x in hooks}
        for o in by_name.get(e["name"] + " (off)", []):
            if o["lines"] and all(is_code(x, ro) and store(x)[3] in sites for x in o["lines"]): drop.add(id(o)); notes["off"] += 1
    entries = [e for e in entries if id(e) not in drop]

    out = []
    for e in entries:                                     # 3. code writes + other lines in one entry
        L = e["lines"]; depth = 0; code, rest = [], []
        for l in L:
            op = l.split()[0].upper()
            if depth == 0 and is_code(l, ro): code.append(l); continue
            rest.append(l)
            if FOLD.match(op): depth = max(0, depth - 1)
            elif not store(l) and (op[0] in "18" or op[:2] == "C0"): depth += 1
        real_rest = [l for l in rest if not FOLD.match(l.split()[0])]
        if e["master"] or not code or not real_rest: out.append(e); continue
        out.append(dict(e, lines=code)); out.append(dict(e, lines=rest)); notes["split"] += 1

    # folders that lost every member (Breeze "[code cave]" ... "[code cave end]")
    keep = []
    for e in out:
        marker = e["lines"] and all(FOLD.match(l) for l in e["lines"])
        if marker and e["name"].endswith(" end") and keep and keep[-1]["name"] == e["name"][:-4] \
                and all(FOLD.match(l) for l in keep[-1]["lines"]):
            keep.pop(); continue
        keep.append(e)
    return keep


def main(game, only=()):
    ro = ro_start(game); cheats = os.path.join(game, "cheats"); made = []
    for f in sorted(os.listdir(cheats)):
        if only and f not in only: continue
        stem, ext = os.path.splitext(f)
        if ext.lower() != ".txt" or f.startswith(("._", "_")) or f in ("enabled.txt", "status.txt") or stem.endswith(SUFFIX): continue
        text = open(os.path.join(cheats, f), encoding="utf-8", errors="replace").read()
        bid = re.search(r"BID\s*[=:]\s*([0-9A-Fa-f]{16})", text) or re.match(r"^([0-9A-Fa-f]{16})", stem)
        if not bid: print(f"skip {f}: no build id"); continue
        notes = dict(reg=0, merged=0, off=0, split=0)
        entries = normalize(parse(text), ro, notes)
        if not any(notes.values()): print(f"{f}: nothing to rewrite"); continue
        body = [f"[S2Arm-ready rewrite of {f} BID={bid.group(1).upper()}]", ""]
        for e in entries:
            if not e["lines"]: continue
            body.append(("{%s}" if e["master"] else "[%s]") % e["name"]); body += e["lines"] + [""]
        dst = os.path.join(cheats, stem + SUFFIX + ".txt"); tmp = dst + ".tmp"
        with open(tmp, "w", encoding="utf-8") as o: o.write("\n".join(body))
        os.replace(tmp, dst); made.append(dst)
        print(f"{f} -> {os.path.basename(dst)}: offset register cleared on {notes['reg']} lines, "
              f"{notes['merged']} hook+cave pairs merged, {notes['off']} '(off)' entries dropped, {notes['split']} entries split")
    return made


if __name__ == "__main__":
    if len(sys.argv) < 2: sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
