"""Mockup branch only: render the Storehouse at 1x1/2x2/3x3 beside a Keep and a
House, then restore data/buildings.json. Not part of the shipped game.

    python tools/run_size_shots.py
"""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data" / "buildings.json"
GODOT = r"C:\Users\jamie\Documents\Projects for Deepseek\tools\godot\Godot_v4.7.2-stable_win64_console.exe"
OUT = Path(r"C:\Users\jamie\AppData\Local\Temp\claude\s\641594124976\scratchpad\hermes_sizes")
OUT.mkdir(parents=True, exist_ok=True)

orig = DATA.read_text(encoding="utf-8")
try:
    for n in (1, 2, 3):
        txt = orig.replace('"size": [4, 4]', '"size": [%d, %d]' % (n, n))
        txt = txt.replace(
            '"sprite": "storehouse_yard", "icon": "storehouse_yard", "yard": true',
            '"sprite": "storehouse_%dx%d", "icon": "storehouse_%dx%d", "yard": false' % (n, n, n, n))
        assert txt != orig, "targeted replace found nothing"
        DATA.write_text(txt, encoding="utf-8")
        out = OUT / ("size_%dx%d.png" % (n, n))
        r = subprocess.run(
            [GODOT, "--path", str(ROOT), "--rendering-driver", "opengl3",
             "-s", "res://tests/sizes_shot.gd", "--", "--out=%s" % out.as_posix()],
            capture_output=True, text=True, timeout=150)
        print("=== %dx%d exit %d ===" % (n, n, r.returncode))
        for line in (r.stdout + r.stderr).splitlines():
            if "SHOT" in line or "place " in line or "ERROR" in line or "SCRIPT" in line:
                print("  " + line)
finally:
    DATA.write_text(orig, encoding="utf-8")
    print("restored data/buildings.json")
