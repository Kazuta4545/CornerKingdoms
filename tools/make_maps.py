"""Corner Kingdoms map writer + quick checker.

Writes data/maps/<id>.json for maps 2-20 (map 1, meadow.json, is hand-kept: it
is the original map) and data/maps/maps.json (the order), then checks every
map the same way tests/test_maps.gd does, in a few milliseconds:
  - Keep (3x3) fits at the start tile, far enough from every cave
  - every cave mouth reachable on foot (map objects count as breakable)
  - the nearest cave reachable WITHOUT breaking anything
  - every object on a free tile
All maps are 48 x 40. Run:  python tools/make_maps.py
"""
from __future__ import annotations

import json
import math
import sys
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "data" / "maps"
W, H = 48, 40
KEEP_NEED = 8 + 7 + 2   # keep influence + leash + clearance (data: buildings.json influence, cave leash_radius, caves.json keep_clearance)


def cave(cid, name, tile, waves, reward, dungeon, dname, leash=7, spawn=3):
    return {"id": cid, "name": name, "tile": list(tile), "waves": waves, "spawn_radius": spawn,
            "leash_radius": leash, "reward": reward, "dungeon": dungeon, "dungeon_name": dname}


def obj(kind, x, y):
    return {"type": kind, "tile": [x, y]}


MAPS = [
    dict(id="whispering_woods", name="Whispering Woods", biome="forest", start=[24, 20],
         water=[[30, 10, 3, 2], [8, 33, 3, 2]],
         obstacles=[[8, 10, 4, 3], [34, 26, 5, 3], [14, 28, 3, 4], [36, 8, 3, 3], [18, 3, 2, 5], [28, 33, 4, 2]],
         caves=[cave("thicket", "Thorn Thicket", (3, 3), [3, 4], {"wood": 20, "stone": 25, "gold": 15}, "den", "Root Tomb"),
                cave("stump", "Old Stump Den", (42, 34), [3, 4, 5], {"stone": 40, "gold": 30}, "hollow", "Stump Crypt"),
                cave("brook", "Brook Burrow", (43, 18), [4, 5, 5], {"gold": 50, "stone": 40}, "pit", "Mossy Vault")],
         objects=[obj("crate", 20, 12), obj("crate", 31, 24), obj("barrel", 12, 22)]),
    dict(id="frostmere", name="Frostmere", biome="tundra", start=[24, 22],
         water=[[16, 13, 5, 4], [30, 27, 6, 3], [9, 33, 3, 2]],
         obstacles=[[6, 22, 8, 2], [34, 6, 2, 8], [22, 4, 6, 2]],
         caves=[cave("rime", "Rime Hollow", (40, 4), [3, 4], {"stone": 30, "gold": 20}, "hollow", "Frost Crypt"),
                cave("drift", "Snowdrift Den", (4, 4), [3, 4, 5], {"stone": 40, "gold": 30, "food": 20}, "den", "Icebound Barrow")],
         objects=[obj("rock", 28, 16), obj("rock", 18, 26), obj("rock", 38, 18)]),
    dict(id="sunscar_dunes", name="Sunscar Dunes", biome="desert", start=[22, 18],
         water=[[22, 6, 3, 2]],
         obstacles=[[10, 8, 6, 2], [30, 30, 8, 2], [36, 12, 2, 6], [12, 26, 2, 5]],
         caves=[cave("scorch", "Scorch Pit", (42, 3), [3, 4], {"stone": 30, "gold": 25}, "pit", "Sunken Vault"),
                cave("sandmaw", "Sandmaw", (3, 34), [3, 4, 5], {"stone": 40, "gold": 30, "food": 20}, "den", "Dune Barrow"),
                cave("glare", "Glare Hole", (42, 34), [4, 5, 5], {"gold": 50, "stone": 50}, "hollow", "Glass Crypt")],
         objects=[obj("barrel", 28, 12), obj("barrel", 16, 22), obj("barrel", 30, 22)]),
    dict(id="mirefen", name="Mirefen", biome="swamp", start=[24, 20],
         water=[[10, 10, 3, 3], [16, 27, 4, 2], [31, 13, 3, 4], [36, 25, 4, 3], [6, 30, 3, 2], [28, 4, 4, 2]],
         obstacles=[[18, 8, 2, 2], [40, 12, 2, 3], [24, 32, 3, 2]],
         caves=[cave("bogmouth", "Bogmouth", (3, 3), [3, 4], {"stone": 30, "gold": 20}, "den", "Sunken Barrow"),
                cave("reed", "Reed Warren", (43, 35), [3, 4, 5], {"stone": 45, "gold": 35}, "pit", "Drowned Vault")],
         objects=[obj("crate", 20, 14), obj("crate", 28, 26), obj("barrel", 14, 20)]),
    dict(id="ashfall_caldera", name="Ashfall Caldera", biome="volcanic", start=[24, 20],
         water=[[20, 4, 8, 3], [38, 20, 4, 6], [6, 16, 4, 5]],
         obstacles=[[14, 31, 10, 2], [30, 11, 2, 5], [16, 9, 2, 3]],
         caves=[cave("cinder", "Cinder Mouth", (3, 3), [3, 4], {"stone": 30, "gold": 25}, "pit", "Ember Vault"),
                cave("smoke", "Smoke Vent", (42, 4), [3, 4, 5], {"stone": 40, "gold": 30}, "hollow", "Ash Crypt"),
                cave("slag", "Slag Pit", (3, 34), [4, 4, 5], {"gold": 40, "stone": 40, "food": 20}, "den", "Slag Barrow"),
                cave("magma", "Magma Hollow", (42, 34), [4, 5, 5], {"gold": 60, "stone": 50}, "pit", "Molten Vault")],
         objects=[obj("rock", 26, 13), obj("rock", 12, 24), obj("barrel", 34, 28), obj("rock", 30, 24)]),
    dict(id="greycrag_pass", name="Greycrag Pass", biome="mountain", start=[14, 20],
         water=[[20, 30, 4, 3]],
         obstacles=[[31, 0, 1, 19], [31, 20, 1, 15], [31, 36, 1, 4], [8, 8, 4, 2], [18, 12, 3, 3]],
         caves=[cave("scree", "Scree Hollow", (3, 3), [3, 4], {"stone": 35, "gold": 20}, "hollow", "Scree Crypt"),
                cave("crag", "Crag Den", (42, 3), [3, 4, 5], {"stone": 40, "gold": 35}, "den", "High Barrow"),
                cave("eyrie", "Eyrie Pit", (42, 34), [4, 5, 5], {"gold": 55, "stone": 50}, "pit", "Peak Vault")],
         objects=[obj("door", 31, 19), obj("rock", 31, 35), obj("crate", 24, 10)]),
    dict(id="saltwind_isles", name="Saltwind Isles", biome="coast", start=[16, 20],
         water=[[30, 0, 4, 18], [30, 22, 4, 18], [12, 5, 5, 3], [17, 31, 4, 3], [0, 0, 3, 2]],
         obstacles=[[8, 14, 2, 3], [40, 18, 3, 2]],
         caves=[cave("tide", "Tidecave", (3, 34), [3, 4], {"stone": 30, "gold": 20, "food": 10}, "den", "Tide Barrow"),
                cave("gull", "Gull Grotto", (42, 4), [3, 4, 5], {"stone": 40, "gold": 30}, "hollow", "Brine Crypt"),
                cave("wreck", "Wreck Hole", (42, 33), [4, 5, 5], {"gold": 55, "stone": 45}, "pit", "Coral Vault")],
         objects=[obj("crate", 24, 16), obj("barrel", 36, 20), obj("crate", 37, 12)]),
    dict(id="redrock_mesas", name="Redrock Mesas", biome="badlands", start=[24, 22],
         water=[[26, 30, 3, 2]],
         obstacles=[[8, 6, 5, 4], [30, 4, 4, 5], [12, 26, 4, 6], [34, 28, 6, 3], [18, 35, 4, 3], [38, 13, 3, 5]],
         caves=[cave("mesa", "Mesa Hole", (3, 3), [3, 4], {"stone": 35, "gold": 20}, "hollow", "Red Crypt"),
                cave("gulch", "Gulch Den", (43, 18), [3, 4, 5], {"stone": 40, "gold": 30}, "den", "Dust Barrow"),
                cave("butte", "Butte Pit", (21, 1), [4, 5, 5], {"gold": 50, "stone": 45}, "pit", "Butte Vault")],
         objects=[obj("rock", 20, 14), obj("rock", 30, 20), obj("barrel", 16, 18)]),
    dict(id="amberleaf_vale", name="Amberleaf Vale", biome="autumn", start=[26, 18],
         water=[[8, 14, 4, 4], [34, 6, 5, 3], [28, 30, 4, 4]],
         obstacles=[[16, 6, 3, 3], [40, 26, 3, 4], [18, 28, 2, 3]],
         caves=[cave("acorn", "Acorn Hollow", (3, 3), [3, 4], {"stone": 30, "gold": 20, "food": 10}, "hollow", "Leaf Crypt"),
                cave("russet", "Russet Den", (42, 34), [3, 4, 5], {"stone": 40, "gold": 30}, "den", "Amber Barrow"),
                cave("hollowoak", "Hollow Oak", (3, 34), [4, 4, 5], {"gold": 45, "stone": 45}, "pit", "Oak Vault")],
         objects=[obj("crate", 22, 22), obj("crate", 32, 14)]),
    dict(id="heatherdown", name="Heatherdown", biome="heath", start=[24, 20],
         water=[[22, 7, 4, 2], [22, 31, 4, 2]],
         obstacles=[[10, 10, 2, 2], [36, 10, 2, 2], [12, 30, 2, 2], [34, 30, 2, 2], [30, 18, 1, 3]],
         caves=[cave("barrow", "Stone Barrow", (3, 18), [3, 4], {"stone": 30, "gold": 25}, "den", "Heath Barrow"),
                cave("cairn", "Cairn Hole", (42, 3), [3, 4, 5], {"stone": 40, "gold": 30}, "hollow", "Cairn Crypt"),
                cave("moor", "Moor Pit", (42, 34), [4, 5, 5], {"gold": 50, "stone": 50}, "pit", "Moor Vault")],
         objects=[]),
    dict(id="whitepan_flats", name="Whitepan Flats", biome="saltflat", start=[24, 16],
         water=[[14, 12, 6, 2], [28, 26, 6, 2]],
         obstacles=[[36, 16, 2, 2], [10, 24, 2, 2]],
         caves=[cave("crust", "Crust Hole", (3, 3), [3, 4], {"stone": 30, "gold": 20}, "hollow", "Salt Crypt"),
                cave("brine", "Brine Den", (43, 3), [3, 4], {"stone": 30, "gold": 25}, "den", "Brine Barrow"),
                cave("pan", "Pan Pit", (3, 35), [3, 4, 5], {"stone": 40, "gold": 30, "food": 20}, "pit", "Pan Vault"),
                cave("glint", "Glint Hollow", (43, 35), [4, 5, 5], {"gold": 50, "stone": 45}, "hollow", "Glint Crypt"),
                cave("mirage", "Mirage Mouth", (22, 36), [4, 5, 5], {"gold": 50, "stone": 50}, "den", "Mirage Barrow")],
         objects=[obj("barrel", 30, 10), obj("barrel", 18, 20), obj("barrel", 32, 20)]),
    dict(id="deepbark_hollow", name="Deepbark Hollow", biome="forest", start=[24, 20],
         water=[[22, 4, 4, 2]],
         obstacles=[[0, 12, 14, 3], [34, 12, 14, 3], [0, 26, 14, 3], [34, 26, 14, 3], [20, 33, 2, 3]],
         caves=[cave("bramble", "Bramble Den", (3, 3), [3, 4], {"stone": 30, "gold": 20, "wood": 10}, "den", "Bramble Barrow"),
                cave("owl", "Owl Hollow", (43, 3), [3, 4, 5], {"stone": 40, "gold": 30}, "hollow", "Owl Crypt"),
                cave("fern", "Fern Pit", (3, 35), [3, 4, 5], {"stone": 40, "gold": 30}, "pit", "Fern Vault"),
                cave("elder", "Elder Root", (43, 35), [4, 5, 5], {"gold": 55, "stone": 50}, "hollow", "Elder Crypt")],
         objects=[obj("crate", 16, 20), obj("crate", 31, 20), obj("rock", 24, 30)]),
    dict(id="glacier_teeth", name="Glacier Teeth", biome="tundra", start=[24, 20],
         water=[[12, 32, 4, 3], [36, 4, 3, 2]],
         obstacles=[[8, 8, 2, 10], [38, 22, 2, 10], [18, 31, 12, 2], [18, 7, 12, 2],
                    [32, 0, 1, 11], [33, 10, 7, 1], [41, 10, 7, 1]],
         caves=[cave("fang", "Fang Hollow", (3, 34), [3, 4], {"stone": 35, "gold": 20}, "hollow", "Fang Crypt"),
                cave("berg", "Berg Den", (43, 3), [4, 4, 5], {"stone": 45, "gold": 40}, "den", "Glacier Barrow")],
         objects=[obj("rock", 30, 14), obj("rock", 16, 26), obj("door", 40, 10)]),
    dict(id="glasswind_wastes", name="Glasswind Wastes", biome="desert", start=[24, 20],
         water=[[6, 30, 3, 3]],
         obstacles=[[14, 14, 2, 8], [32, 18, 2, 8], [20, 30, 8, 2], [20, 8, 8, 2]],
         caves=[cave("gust", "Gust Hole", (3, 3), [3, 4], {"stone": 30, "gold": 20}, "pit", "Gust Vault"),
                cave("shard", "Shard Den", (43, 3), [3, 4, 5], {"stone": 40, "gold": 30}, "den", "Shard Barrow"),
                cave("ember", "Ember Hollow", (43, 35), [4, 5, 5], {"gold": 50, "stone": 50}, "hollow", "Ember Crypt")],
         objects=[obj("barrel", 28, 14), obj("crate", 18, 26), obj("barrel", 36, 30)]),
    dict(id="blackwater_bog", name="Blackwater Bog", biome="swamp", start=[24, 22],
         water=[[16, 2, 16, 5], [6, 14, 3, 3], [38, 16, 3, 3], [20, 34, 5, 2]],
         obstacles=[[12, 24, 2, 2], [34, 26, 2, 2]],
         caves=[cave("murk", "Murk Den", (3, 34), [3, 4], {"stone": 30, "gold": 20, "food": 15}, "den", "Murk Barrow"),
                cave("sludge", "Sludge Pit", (43, 34), [3, 4, 5], {"stone": 40, "gold": 30}, "pit", "Sludge Vault"),
                cave("gloom", "Gloom Hollow", (43, 3), [4, 5, 5], {"gold": 50, "stone": 45}, "hollow", "Gloom Crypt")],
         objects=[obj("rock", 30, 18), obj("crate", 18, 18)]),
    dict(id="cinder_steps", name="Cinder Steps", biome="volcanic", start=[24, 20],
         water=[[0, 12, 20, 2], [28, 26, 20, 2], [22, 32, 3, 3]],
         obstacles=[[34, 8, 2, 4], [12, 30, 4, 2]],
         caves=[cave("flare", "Flare Hole", (3, 3), [3, 4], {"stone": 30, "gold": 25}, "pit", "Flare Vault"),
                cave("char", "Char Den", (43, 3), [3, 4, 5], {"stone": 40, "gold": 30}, "hollow", "Char Crypt"),
                cave("scald", "Scald Pit", (43, 35), [4, 5, 5], {"gold": 55, "stone": 50}, "den", "Scald Barrow")],
         objects=[obj("rock", 20, 12), obj("rock", 27, 27), obj("barrel", 30, 16)]),
    dict(id="highwatch_ridge", name="Highwatch Ridge", biome="mountain", start=[24, 24],
         water=[[30, 30, 4, 3]],
         obstacles=[[0, 10, 22, 1], [23, 10, 17, 1], [41, 10, 7, 1], [14, 28, 3, 3]],
         caves=[cave("ledge", "Ledge Den", (3, 35), [3, 4], {"stone": 35, "gold": 20}, "den", "Ledge Barrow"),
                cave("summit", "Summit Hollow", (10, 2), [3, 4, 5], {"stone": 40, "gold": 35}, "hollow", "Summit Crypt"),
                cave("watch", "Watch Pit", (36, 2), [4, 5, 5], {"gold": 55, "stone": 50}, "pit", "Watch Vault")],
         objects=[obj("door", 22, 10), obj("rock", 40, 10), obj("crate", 30, 18)]),
    dict(id="gullrock_bay", name="Gullrock Bay", biome="coast", start=[24, 18],
         water=[[14, 30, 20, 10], [0, 14, 6, 8]],
         obstacles=[[36, 22, 2, 3], [10, 8, 3, 2]],
         caves=[cave("cove", "Cove Hole", (3, 3), [3, 4], {"stone": 30, "gold": 20}, "hollow", "Cove Crypt"),
                cave("spray", "Spray Den", (43, 3), [3, 4], {"stone": 35, "gold": 25}, "den", "Spray Barrow"),
                cave("reef", "Reef Pit", (43, 34), [4, 5, 5], {"gold": 50, "stone": 45}, "pit", "Reef Vault"),
                cave("kelp", "Kelp Warren", (3, 34), [4, 4, 5], {"gold": 45, "stone": 40, "food": 20}, "den", "Kelp Barrow")],
         objects=[obj("barrel", 30, 24), obj("crate", 12, 26), obj("barrel", 20, 26)]),
    dict(id="dustbowl_canyons", name="Dustbowl Canyons", biome="badlands", start=[24, 20],
         water=[[22, 33, 3, 2]],
         obstacles=[[10, 0, 2, 14], [10, 18, 2, 22], [36, 0, 2, 22], [36, 26, 2, 14], [24, 6, 3, 2]],
         caves=[cave("dry", "Dry Wash", (3, 18), [3, 4], {"stone": 30, "gold": 25}, "den", "Wash Barrow"),
                cave("canyon", "Canyon Mouth", (43, 4), [3, 4, 5], {"stone": 40, "gold": 30}, "hollow", "Canyon Crypt"),
                cave("sink", "Sinkhole", (43, 34), [4, 5, 5], {"gold": 50, "stone": 50}, "pit", "Sink Vault")],
         objects=[obj("rock", 10, 15), obj("rock", 11, 15), obj("barrel", 30, 24), obj("barrel", 18, 12)]),
]


def order_by_distance(m):
    """Give the easiest waves (and their reward) to the cave nearest the start,
    the next easiest to the next nearest, and so on: the first cave a new town
    meets is always the gentle one."""
    sx, sy = m["start"]
    kc = (sx + 0.5, sy + 0.5)
    caves = sorted(m["caves"], key=lambda c: math.dist(kc, (c["tile"][0] + 1, c["tile"][1] + 1)))
    packs = sorted(((c["waves"], c["reward"]) for c in m["caves"]), key=lambda p: (sum(p[0]), len(p[0])))
    for c, (waves, reward) in zip(caves, packs):
        c["waves"], c["reward"] = waves, reward


def solid_cells(m):
    s = {}
    for k in ("water", "obstacles"):
        for x, y, w, h in m.get(k, []):
            for yy in range(y, y + h):
                for xx in range(x, x + w):
                    s[(xx, yy)] = k
    for c in m["caves"]:
        tx, ty = c["tile"]
        for dy in range(2):
            for dx in range(2):
                s[(tx + dx, ty + dy)] = "cave"
    return s


def reach(start, solid, blockers=()):
    """8-way flood fill without corner cutting (like the army's A*)."""
    seen = {start}
    q = deque([start])
    bad = lambda c: not (0 <= c[0] < W and 0 <= c[1] < H) or c in solid or c in blockers
    while q:
        x, y = q.popleft()
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if dx == dy == 0:
                    continue
                n = (x + dx, y + dy)
                if n in seen or bad(n):
                    continue
                if dx and dy and (bad((x + dx, y)) or bad((x, y + dy))):
                    continue
                seen.add(n)
                q.append(n)
    return seen


def check(m) -> list[str]:
    errs = []
    solid = solid_cells(m)
    sx, sy = m["start"]
    keep = [(sx - 1 + dx, sy - 1 + dy) for dx in range(3) for dy in range(3)]
    if any(c in solid or not (0 <= c[0] < W and 0 <= c[1] < H) for c in keep):
        errs.append("keep blocked at start")
    kc = (sx + 0.5, sy + 0.5)
    for c in m["caves"]:
        cc = (c["tile"][0] + 1, c["tile"][1] + 1)
        d = math.dist(kc, cc)
        if d < KEEP_NEED:
            errs.append(f"keep {d:.1f} tiles from cave {c['id']} (need {KEEP_NEED})")
    objs = {tuple(o["tile"]): o["type"] for o in m.get("objects", [])}
    for t, k in objs.items():
        if t in solid or not (0 <= t[0] < W and 0 <= t[1] < H):
            errs.append(f"object {k} at {t} not on a free tile")
    with_objs = reach((sx, sy + 2), solid)            # objects breakable
    no_objs = reach((sx, sy + 2), solid, objs.keys())
    dists = []
    for c in m["caves"]:
        mouth = (c["tile"][0] + 1, c["tile"][1] + 2)
        ring = [(c["tile"][0] + dx, c["tile"][1] + dy) for dx in range(-1, 3) for dy in range(-1, 3)]
        if not any(r in with_objs for r in ring):
            errs.append(f"cave {c['id']} not reachable")
        dists.append((math.dist(kc, (c["tile"][0] + 1, c["tile"][1] + 1)), c, ring))
    dists.sort(key=lambda t: t[0])
    if dists and not any(r in no_objs for r in dists[0][2]):
        errs.append(f"nearest cave {dists[0][1]['id']} needs an object broken first")
    ids = [c["id"] for c in m["caves"]]
    if len(set(ids)) != len(ids):
        errs.append("duplicate cave ids")
    if len(m["caves"]) < 2:
        errs.append("fewer than 2 caves")
    if dists and sum(dists[0][1]["waves"]) > 7:
        errs.append(f"nearest cave {dists[0][1]['id']} has hard waves {dists[0][1]['waves']}")
    return errs


def write(m):
    out = {"id": m["id"], "name": m["name"], "biome": m["biome"], "start_camera_tile": m["start"],
           "water": m["water"], "obstacles": m["obstacles"], "caves": m["caves"], "objects": m["objects"]}
    lines = ["{"]
    keys = list(out)
    for i, k in enumerate(keys):
        end = "," if i < len(keys) - 1 else ""
        v = out[k]
        if isinstance(v, list) and v and isinstance(v[0], (list, dict)):
            lines.append(f'  "{k}": [')
            lines.append(",\n".join("    " + json.dumps(r) for r in v))
            lines.append("  ]" + end)
        else:
            lines.append(f'  "{k}": {json.dumps(v)}{end}')
    lines.append("}")
    (OUT / f"{m['id']}.json").write_bytes(("\n".join(lines) + "\n").encode("utf-8"))


def main():
    meadow = json.loads((OUT / "meadow.json").read_text(encoding="utf-8"))
    meadow["start"] = meadow["start_camera_tile"]
    bad = 0
    for m in MAPS:
        order_by_distance(m)
    for m in [meadow] + MAPS:
        errs = check(m)
        print(f"{m['id']:<18} {m['biome']:<9} caves {len(m['caves'])}  objects {len(m.get('objects', []))}  "
              + ("OK" if not errs else "PROBLEMS: " + "; ".join(errs)))
        bad += bool(errs)
    if "--check" in sys.argv:
        return 1 if bad else 0
    for m in MAPS:
        write(m)
    index = {"info": "Map order for the New game page. Map 1 (meadow) is the default: a plain start plays it.",
             "maps": ["meadow"] + [m["id"] for m in MAPS]}
    (OUT / "maps.json").write_bytes((json.dumps(index, indent=2) + "\n").encode("utf-8"))
    print(f"wrote {len(MAPS)} maps + maps.json; {bad} with problems")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
