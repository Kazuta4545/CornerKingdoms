#!/usr/bin/env python3
"""Build the Corner Kingdoms Windows release zip (v0.10.1; v0.10.0 was the Dusk pass).

Exports the "Windows Desktop" preset with Godot 4.7.2 and writes
  build/release/CornerKingdoms-v0.10.1-windows.zip
  build/release/CornerKingdoms-v0.10.1-windows.zip.sha256
The zip holds CornerKingdoms.exe, CornerKingdoms.pck, Map Editor.bat and
README.txt at its root. It never uploads anything: the GitHub Release is a
separate, manual step after Jamie's own yes.

Godot is taken from $GODOT, else from ../tools/godot/ beside this repo (the
same place tools/edit_maps.* look). The Windows export templates must be at
%APPDATA%\\Godot\\export_templates\\4.7.2.stable (Windows: set APPDATA to
C:\\Users\\<you>\\AppData\\Roaming if it is overridden).

Run from anywhere:
  python3 tools/make_release.py
"""
import hashlib
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

VERSION = "v0.10.1"
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "build" / "release"
STAGE = OUT / "_stage"
PRESET = "Windows Desktop"
EXE = "CornerKingdoms.exe"
PCK = "CornerKingdoms.pck"
BAT = "Map Editor.bat"
README = "README.txt"
ZIP_NAME = "CornerKingdoms-%s-windows.zip" % VERSION
GODOT_VERSION = "4.7.2.stable"
BAT_TEXT = 'start "" "%~dp0CornerKingdoms.exe" -- --editor\r\n'

README_TEXT = """Corner Kingdoms %(version)s (Windows 64-bit)
================================================

How to play
-----------
Double-click CornerKingdoms.exe.
If Windows SmartScreen shows "Windows protected your PC", click "More info",
then "Run anyway".

On the start screen pick Map, Bot and Start game (or Load game / Load
autosave / Settings). Press Esc in a map for the menu: New game, Save game,
Load game, Settings, Achievements, Exit. The game autosaves every 2 minutes.

Settings, saves and your own maps are kept in
  %%APPDATA%%\\Godot\\app_userdata\\Corner Kingdoms\\
Press Esc, then Settings, for sound volume, screen shake, difficulty, window
size / full screen and the Graphics look (lights, shadows, effects).

How to make and play your own map
---------------------------------
Double-click Map Editor.bat, or press "Map editor" on the start screen.
The editor opens a built-in map (New, Open, Save, Save as, Play):
  - pick a biome and paint lakes and rock lines on the canvas
  - place caves with their waves and rewards, objects (rock, crate, barrel,
    door) and the start (where the Keep stands): the tools are on the left
  - the problems list on the right jumps to anything that must be fixed
  - Save as gives the map an id (a-z, 0-9, _); Play tests the saved map in the
    real game.
Your maps are saved as JSON files in
  %%APPDATA%%\\Godot\\app_userdata\\Corner Kingdoms\\maps\\
and New game lists them after the built-in maps, under "Your maps" (the Map
button / the New game page cycles through them). A broken map file is skipped
with a one-line reason on the start screen instead of stopping the game.

Credit
------
Corner Kingdoms by Kazuta.

Unknown map files put in the maps folder are yours; copy them to another PC by
copying that folder. The editor run from the game's folder never changes the
built-in maps.
"""


def find_godot() -> Path:
    env = os.environ.get("GODOT", "").strip()
    if env:
        p = Path(env)
        if p.is_file():
            return p
        sys.exit("make_release: GODOT is set to %s, which is not a file" % env)
    candidates = [
        ROOT.parent / "tools" / "godot" / "Godot_v4.7.2-stable_win64_console.exe",
        ROOT.parent / "tools" / "godot" / "Godot_v4.7.2-stable_win64.exe",
        ROOT / "tools" / "godot" / "Godot_v4.7.2-stable_win64_console.exe",
    ]
    for c in candidates:
        if c.is_file():
            return c
    sys.exit("make_release: Godot 4.7.2 was not found beside the repo; set GODOT to the exe")


def templates_dir() -> Path:
    appdata = os.environ.get("APPDATA", "")
    if appdata:
        return Path(appdata) / "Godot" / "export_templates" / GODOT_VERSION
    return Path.home() / "AppData" / "Roaming" / "Godot" / "export_templates" / GODOT_VERSION


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    godot = find_godot()
    tpl = templates_dir()
    if not (tpl / "windows_release_x86_64.exe").is_file():
        sys.exit("make_release: Windows export templates are not installed at\n  %s\n"
                 "Set APPDATA to the folder that holds Godot\\export_templates (Windows: "
                 "C:\\Users\\<you>\\AppData\\Roaming) and run again." % tpl)
    print("make_release: %s, Godot %s" % (VERSION, godot))
    print("make_release: templates %s" % tpl)

    OUT.mkdir(parents=True, exist_ok=True)
    if STAGE.exists():
        shutil.rmtree(STAGE)
    STAGE.mkdir(parents=True)
    exe_path = STAGE / EXE

    cmd = [str(godot), "--headless", "--path", str(ROOT),
           "--export-release", PRESET, str(exe_path)]
    print("make_release: exporting (%s)" % " ".join(cmd))
    rc = subprocess.run(cmd).returncode
    if rc != 0:
        sys.exit("make_release: the Godot export failed (exit %d); run it again once "
                 "(the first export after a change can fail)" % rc)
    if not exe_path.is_file():
        sys.exit("make_release: the export wrote no %s" % EXE)
    pck_path = STAGE / PCK
    if not pck_path.is_file():
        sys.exit("make_release: the export wrote no %s (is binary_format/embed_pck false "
                 "in export_presets.cfg?)" % PCK)
    # The console wrapper is for logs, not for the zip: the four files below only.
    for extra in STAGE.iterdir():
        if extra.name not in (EXE, PCK):
            extra.unlink()

    (STAGE / BAT).write_bytes(BAT_TEXT.encode("utf-8"))
    (STAGE / README).write_bytes((README_TEXT % {"version": VERSION}).replace("\n", "\r\n").encode("utf-8"))

    zip_path = OUT / ZIP_NAME
    if zip_path.exists():
        zip_path.unlink()
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for name in (EXE, PCK, BAT, README):
            z.write(STAGE / name, arcname=name)
    digest = sha256_of(zip_path)
    sha_path = OUT / (ZIP_NAME + ".sha256")
    sha_path.write_text("%s  %s\n" % (digest, ZIP_NAME), encoding="utf-8")

    shutil.rmtree(STAGE)
    print("make_release: wrote %s (%d bytes)" % (zip_path, zip_path.stat().st_size))
    print("make_release: sha256 %s  (%s)" % (digest, sha_path.name))
    print("make_release: NOT uploaded: the GitHub Release %s is a separate manual "
          "step after Jamie's yes." % VERSION)
    return 0


if __name__ == "__main__":
    sys.exit(main())
