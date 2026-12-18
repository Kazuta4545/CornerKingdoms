"""Mechanical check for the sprite maker refactor: output must not change.

Runs tools/make_sprites.py into the real folders, then compares the sha256 of
every file under assets/sprites/, assets/palette/ and tools/sprite_hashes.json
against the saved list in tools/sprite_hashes_before.txt.

Prints IDENTICAL and exits 0 when nothing changed, otherwise prints every
changed / new / missing file and exits 1.

    python tools/check_sprites_identical.py
"""
from __future__ import annotations

import hashlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BEFORE = Path(__file__).resolve().parent / "sprite_hashes_before.txt"
WATCH_DIRS = ("assets/sprites", "assets/palette")
EXTRA_FILES = ("tools/sprite_hashes.json",)


def current_hashes() -> dict[str, str]:
    files: list[Path] = []
    for d in WATCH_DIRS:
        base = ROOT / d
        if base.is_dir():
            files += [p for p in base.rglob("*") if p.is_file()]
    files += [ROOT / f for f in EXTRA_FILES if (ROOT / f).is_file()]
    out: dict[str, str] = {}
    for p in files:
        out[p.relative_to(ROOT).as_posix()] = hashlib.sha256(p.read_bytes()).hexdigest()
    return out


def saved_hashes() -> dict[str, str]:
    out: dict[str, str] = {}
    for line in BEFORE.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line:
            continue
        digest, rel = line.split(None, 1)
        out[rel.strip()] = digest
    return out


def main() -> int:
    if not BEFORE.exists():
        print(f"missing before list: {BEFORE}")
        return 1
    res = subprocess.run([sys.executable, str(ROOT / "tools" / "make_sprites.py")],
                         cwd=str(ROOT), capture_output=True, text=True)
    if res.returncode != 0:
        sys.stdout.write(res.stdout)
        sys.stderr.write(res.stderr)
        print(f"make_sprites.py exited {res.returncode}")
        return 1
    if "palette check: PASS" not in res.stdout:
        sys.stdout.write(res.stdout)
        sys.stderr.write(res.stderr)
        print("make_sprites.py did not print 'palette check: PASS'")
        return 1
    for line in res.stdout.splitlines():
        if "SKIPPED" in line:
            print("maker printed:", line.strip())

    want = saved_hashes()
    have = current_hashes()
    changed = sorted(k for k in want if k in have and want[k] != have[k])
    new = sorted(k for k in have if k not in want)
    missing = sorted(k for k in want if k not in have)
    if not (changed or new or missing):
        print(f"IDENTICAL ({len(want)} files)")
        return 0
    for k in changed:
        print(f"CHANGED {k}")
    for k in new:
        print(f"NEW     {k}")
    for k in missing:
        print(f"MISSING {k}")
    print(f"DIFFERENT: {len(changed)} changed, {len(new)} new, {len(missing)} missing")
    return 1


if __name__ == "__main__":
    sys.exit(main())
