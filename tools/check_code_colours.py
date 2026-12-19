"""Dusk B-codecolours: every colour written in code is a Dusk palette colour.

Scans scripts/**/*.gd for colour literals -- Color("hex"), Color8(r, g, b),
Color(r, g, b[, a]) with number/expression channels, Color.NAME constants and
hex colour strings such as the flag colour table or a default "c2493a" -- and
prints every one with file:line. Each literal's RGB must be one of the 64 Dusk
colours in tools/sprites/core.py PALETTE (alpha is free).

Outside the palette, and outside the palette file itself:
  * pure white / black shade written with an alpha (Color(1, 1, 1, a),
    Color(0, 0, 0, a)) -- a modulate or alpha mask;
  * opaque Color.WHITE / Color(1, 1, 1) / Color(0, 0, 0) used only as a
    modulate or alpha mask, listed in ALLOW with the one-line reason;
  * the files owned by another Dusk job (OWNED_ELSEWHERE) are listed and
    skipped here; the orchestrator maps them after those jobs merge.

    python tools/check_code_colours.py

Prints "code colour check: PASS" / "FAIL"; exit 0 only when it passes. Also
run by tests/test_code_colours.gd (the gate).
"""
from __future__ import annotations

import ast
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"

# Files owned by another Dusk job running at the same time: (glob, job).
OWNED_ELSEWHERE = [
    # (empty: B-lights and C-ruins merged and were mapped by the orchestrator, 2026-12-18)
]

# Opaque pure white / black used only as a modulate or alpha mask.
# (file, literal text as written, one-line reason)
ALLOW = [
    ("scripts/hud.gd", "Color(1, 1, 1)", "modulate: the selected flag's button icon, un-dimmed"),
    ("scripts/hud.gd", "Color.WHITE", "modulate: people button's normal (no alert) tint"),
    ("scripts/phone_deck.gd", "Color.WHITE", "modulate: an un-dimmed button or icon in its normal state"),
    ("scripts/toolbar.gd", "Color.WHITE", "modulate: an un-dimmed toolbar button"),
    ("scripts/transition.gd", "Color.WHITE", "transition cover base: the shader paints the ink colour over it (mask)"),
    ("scripts/terrain_view.gd", "Color.WHITE", "white block in the tile atlas, tinted when drawn (alpha mask)"),
    ("scripts/night_lights.gd", "Color.WHITE", "neutral CanvasModulate / world modulate: no darkening by day (multiplier)"),
    ("scripts/day_night.gd", "Color.WHITE", "base of the screen-pass rect: its shader writes every pixel (mask)"),
    ("scripts/dungeon_light.gd", "Color.WHITE", "dungeon light mask drawn white, tinted by the light (alpha mask)"),
    ("scripts/torches.gd", "Color(1, 1, 1, 1)", "the 1 px white atlas cell embers, smoke and haze are drawn with, modulated to a palette colour (mask)"),
]

# Godot's named Color constants (only those the scripts may use).
NAMED = {
    "WHITE": (255, 255, 255), "BLACK": (0, 0, 0), "RED": (255, 0, 0),
    "GREEN": (0, 255, 0), "BLUE": (0, 0, 255), "YELLOW": (255, 255, 0),
    "CYAN": (0, 255, 255), "MAGENTA": (255, 0, 255), "GRAY": (128, 128, 128),
    "GREY": (128, 128, 128), "ORANGE": (255, 165, 0), "PURPLE": (160, 32, 240),
    "TRANSPARENT": (255, 255, 255),
}

COLOR_RE = re.compile(r"\bColor\s*\(")
COLOR8_RE = re.compile(r"\bColor8\s*\(")
NAMED_RE = re.compile(r"\bColor\.([A-Za-z_]+)\b")
STRHEX_RE = re.compile(r'"(#?)([0-9a-fA-F]{6}|[0-9a-fA-F]{8})"')


def load_palette():
    sys.path.insert(0, str(ROOT / "tools"))
    from sprites import core
    out = {}
    for name, hexv in core.PALETTE:
        rgb = tuple(int(hexv[i:i + 2], 16) for i in (0, 2, 4))
        out[rgb] = name
    return out


def strip_comment(line: str) -> str:
    out = []
    instr = False
    i = 0
    while i < len(line):
        ch = line[i]
        if instr:
            out.append(ch)
            if ch == "\\" and i + 1 < len(line):
                out.append(line[i + 1])
                i += 2
                continue
            if ch == '"':
                instr = False
        else:
            if ch == '"':
                instr = True
                out.append(ch)
            elif ch == "#":
                break
            else:
                out.append(ch)
        i += 1
    return "".join(out)


def find_close(s: str, op: int) -> int:
    depth = 0
    instr = False
    i = op
    while i < len(s):
        ch = s[i]
        if instr:
            if ch == "\\":
                i += 2
                continue
            if ch == '"':
                instr = False
        else:
            if ch == '"':
                instr = True
            elif ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0:
                    return i
        i += 1
    return -1


def split_args(s: str):
    depth = 0
    cur = ""
    out = []
    instr = False
    for ch in s:
        if instr:
            cur += ch
            if ch == '"':
                instr = False
            continue
        if ch == '"':
            instr = True
            cur += ch
        elif ch in "([":
            depth += 1
            cur += ch
        elif ch in ")]":
            depth -= 1
            cur += ch
        elif ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def parse_num(expr: str):
    try:
        node = ast.parse(expr.strip(), mode="eval")
    except Exception:
        return None
    for n in ast.walk(node):
        if isinstance(n, ast.Constant):
            if not isinstance(n.value, (int, float)):
                return None
        elif not isinstance(n, (ast.Expression, ast.BinOp, ast.UnaryOp,
                                ast.Add, ast.Sub, ast.Mult, ast.Div, ast.USub, ast.UAdd)):
            return None
    try:
        return float(eval(compile(node, "<x>", "eval")))
    except Exception:
        return None


def scan_line(line: str):
    """Every colour literal in one GDScript line (comments stripped).

    Returns [(col, kind, rgb, alpha, raw, has_alpha_arg)] where rgb is an
    8-bit RGB tuple, alpha 0..255 or None when opaque/not a literal value.
    """
    code = strip_comment(line)
    res = []
    spans = []
    # bare hex strings first, remembering their spans
    str_spans = []
    for m in STRHEX_RE.finditer(code):
        str_spans.append((m.start(), m.end(), m))
    color_calls = []
    for rx, kind in ((COLOR8_RE, "Color8"), (COLOR_RE, "Color")):
        for m in rx.finditer(code):
            if any(a <= m.start() < b for a, b in spans):
                continue
            op = code.find("(", m.start())
            cl = find_close(code, op)
            if cl < 0:
                continue
            spans.append((m.start(), cl + 1))
            color_calls.append((m.start(), cl + 1, kind, op, cl, m))
    for start, end, kind, op, cl, m in sorted(color_calls):
        inner = code[op + 1:cl]
        raw = code[m.start():cl + 1]
        args = split_args(inner)
        if kind == "Color8":
            vals = [parse_num(x) for x in args[:3]]
            if len(args) in (3, 4) and all(v is not None for v in vals):
                rgb = tuple(max(0, min(255, int(round(v)))) for v in vals)
                has_a = len(args) == 4
                alpha = None
                if has_a:
                    av = parse_num(args[3])
                    alpha = None if av is None else max(0, min(255, int(round(av))))
                res.append((start, "Color8", rgb, alpha, raw, has_a))
            else:
                # hex strings inside a dynamic call (e.g. default colour)
                for a, b, sm in str_spans:
                    if start <= a < end:
                        h = sm.group(2)
                        res.append((a, "Str", tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)),
                                    None, sm.group(0), False))
        else:
            if len(args) == 1:
                mm = re.fullmatch(r'"(#?)([0-9a-fA-F]{6}|[0-9a-fA-F]{8})"', args[0])
                if mm:
                    h = mm.group(2)
                    rgb = tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
                    alpha = int(h[6:8], 16) if len(h) == 8 else None
                    res.append((start, "Color", rgb, alpha, raw, len(h) == 8))
                    continue
            elif len(args) in (3, 4):
                vals = [parse_num(x) for x in args[:3]]
                if all(v is not None for v in vals):
                    rgb = tuple(max(0, min(255, int(round(v * 255)))) for v in vals)
                    has_a = len(args) == 4
                    alpha = None
                    if has_a:
                        av = parse_num(args[3])
                        alpha = None if av is None else max(0, min(255, int(round(av * 255))))
                    res.append((start, "Color", rgb, alpha, raw, has_a))
                    continue
            # dynamic Color(...): any hex string defaults inside are literals
            for a, b, sm in str_spans:
                if start <= a < end:
                    h = sm.group(2)
                    res.append((a, "Str", tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)),
                                None, sm.group(0), False))
    for m in NAMED_RE.finditer(code):
        if any(a <= m.start() < b for a, b in spans):
            continue
        if m.group(1) in NAMED:
            res.append((m.start(), "Named", NAMED[m.group(1)], None,
                        code[m.start():m.end()], False))
    for a, b, sm in str_spans:
        if any(s <= a < e for s, e in spans):
            continue
        if any(r[0] == a for r in res):
            continue
        h = sm.group(2)
        res.append((a, "Str", tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)),
                    None, sm.group(0), False))
    res.sort(key=lambda r: r[0])
    return res


def owned_job(rel: str):
    for pat, job in OWNED_ELSEWHERE:
        if Path(rel).match(pat) or Path(rel).as_posix().startswith(pat.replace("*", "")):
            if "*" in pat:
                if Path(rel).match(pat):
                    return job
            elif rel == pat:
                return job
    return None


def check_biomes(palette: dict, fails: list) -> int:
    """data/biomes.json says its minimap block is palette colours: check it."""
    import json
    path = ROOT / "data" / "biomes.json"
    if not path.exists():
        fails.append("data/biomes.json is missing")
        return 0
    data = json.loads(path.read_text(encoding="utf-8"))
    n = 0
    for b, info in data.get("biomes", {}).items():
        for key, val in info.get("minimap", {}).items():
            n += 1
            s = str(val).lstrip("#")
            try:
                rgb = tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))
            except Exception:
                fails.append("data/biomes.json %s.minimap.%s: %r is not a hex colour" % (b, key, val))
                continue
            if rgb not in palette:
                fails.append("data/biomes.json %s.minimap.%s: %r is not a Dusk palette colour" % (b, key, val))
    print("  ok   data/biomes.json minimap colours: %d, all Dusk palette colours" % n)
    return n


def check_data_colours(palette: dict, fails: list) -> int:
    """data/buildings.json "color" (toolbar button / fallback tint of each
    building) and data/idle_fx.json "colour" / "colours" (chimney smoke,
    pennants, water glints) are drawn as they are: each must be a Dusk colour."""
    import json
    n = 0

    def one(where: str, val) -> None:
        nonlocal n
        n += 1
        s = str(val).lstrip("#")
        try:
            rgb = tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))
        except Exception:
            fails.append("%s: %r is not a hex colour" % (where, val))
            print("  FAIL %s: %r is not a hex colour" % (where, val))
            return
        if len(s) != 6 or rgb not in palette:
            fails.append("%s: %r is not a Dusk palette colour" % (where, val))
            print("  FAIL %s: %r is not a Dusk palette colour" % (where, val))

    def walk(rel: str, o, path: str, keys: tuple) -> None:
        if isinstance(o, dict):
            for k, v in o.items():
                here = "%s.%s" % (path, k) if path else k
                if k in keys:
                    for i, c in enumerate(v if isinstance(v, list) else [v]):
                        one("data/%s %s%s" % (rel, here, "[%d]" % i if isinstance(v, list) else ""), c)
                else:
                    walk(rel, v, here, keys)
        elif isinstance(o, list):
            for i, v in enumerate(o):
                walk(rel, v, "%s[%d]" % (path, i), keys)

    n0 = len(fails)
    for rel, keys in (("buildings.json", ("color",)), ("idle_fx.json", ("colour", "colours"))):
        path = ROOT / "data" / rel
        if not path.exists():
            fails.append("data/%s is missing" % rel)
            continue
        walk(rel, json.loads(path.read_text(encoding="utf-8")), "", keys)
    print("  %s data/buildings.json + data/idle_fx.json colours: %d checked" % ("ok  " if n0 == len(fails) else "FAIL", n))
    return n


def main() -> int:
    palette = load_palette()
    allow = {}
    for f, lit, reason in ALLOW:
        allow[(f, lit)] = reason
    used_allow = set()
    total = 0
    fails = []
    owned = []
    allowed = []
    lines = []
    files = []
    for dp, _dn, fn in os.walk(SCRIPTS):
        for f in sorted(fn):
            if f.endswith(".gd"):
                files.append(Path(dp) / f)
    for p in sorted(files):
        rel = p.relative_to(ROOT).as_posix()
        job = owned_job(rel)
        try:
            text = p.read_text(encoding="utf-8")
        except Exception as e:  # noqa: BLE001
            fails.append(f"{rel}: could not read: {e}")
            continue
        for i, line in enumerate(text.splitlines(), 1):
            for (_col, kind, rgb, alpha, raw, has_a) in scan_line(line):
                total += 1
                name = palette.get(rgb)
                if job:
                    owned.append((rel, i, raw, job))
                    lines.append(f"  OWN  {rel}:{i}  {raw}  ({job} owns this file)")
                    continue
                if name is not None:
                    lines.append(f"  ok   {rel}:{i}  {raw}  ({name})")
                    continue
                # outside the palette
                black_white = rgb in ((0, 0, 0), (255, 255, 255))
                if black_white and (has_a and alpha != 255):
                    allowed.append((rel, i, raw, "translucent white/black modulate or alpha mask"))
                    lines.append(f"  ok   {rel}:{i}  {raw}  (translucent white/black modulate/mask)")
                    continue
                if (rel, raw) in allow:
                    used_allow.add((rel, raw))
                    allowed.append((rel, i, raw, allow[(rel, raw)]))
                    lines.append(f"  ok   {rel}:{i}  {raw}  (allowed: {allow[(rel, raw)]})")
                    continue
                msg = (f"{rel}:{i}  {raw}  rgb {rgb} is not a Dusk palette colour")
                fails.append(msg)
                lines.append(f"  FAIL {msg}")

    for ln in lines:
        print(ln)

    print("")
    print("colour literals: %d in %d files" % (total, len([f for f in files])))
    print("owned elsewhere: %d" % len(owned))
    for job in sorted({j for _p, j in OWNED_ELSEWHERE}):
        n = len([1 for o in owned if o[3] == job])
        print("  %s: %d literals left for the orchestrator after that job merges" % (job, n))
    print("allowed white/black use: %d" % len(allowed))
    check_biomes(palette, fails)
    check_data_colours(palette, fails)

    msgs = []
    if total == 0:
        msgs.append("no colour literals were found in scripts/")
    if fails:
        msgs.append("%d colour literals are not Dusk palette colours" % len(fails))
    for (f, lit), reason in allow.items():
        if (f, lit) not in used_allow:
            msgs.append("stale allow-list entry %s %s (no such literal left)" % (f, lit))
        if not reason.strip():
            msgs.append("allow-list entry %s %s has no reason" % (f, lit))
    for msg in msgs:
        print("  FAIL " + msg)
    ok = not msgs
    print("code colour check:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
