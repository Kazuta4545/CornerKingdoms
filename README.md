# Corner Kingdoms

A tiny pixel-art kingdom builder that lives in a 256 x 256 window in the corner of your screen. Build a town, train soldiers, clear monster caves, explore torch-lit dungeons, research techs, and defend your buildings from revenge raids. 3 maps across 12 biomes.

## Play

### In your browser
https://corner-kingdoms-site.vercel.app/play (no download; sound starts after your first click)

### On Windows (64-bit)
1. Download **[CornerKingdoms_win64.zip](https://github.com/Kazuta4545/CornerKingdoms/raw/main/build/CornerKingdoms_win64.zip)** (about 37 MB).
2. Right click the zip > **Extract All...** > **Extract**.
3. Open the extracted folder and double-click **CornerKingdoms.exe**.
4. If Windows shows "Windows protected your PC", click **More info**, then **Run anyway** (the game isn't code-signed).

The window opens in the bottom-right corner. Drag the six-dot grip (bottom right, next to the pin) to move it. Settings and saves are kept in `%APPDATA%\Godot\app_userdata\Corner Kingdoms`.

The start screen's **Map** button opens on a random one of the three maps each launch; tap it to cycle them.

## Controls
| Key / mouse | Does |
|---|---|
| 1-9 or toolbar | pick a building, left click to place |
| X | Demolish tool (half refund) |
| Left click a flag (world or corner) | select its army; a second click moves the camera to it |
| Click a Barracks / Archery Range, click it again, then drag | pull a flag: how far you drag sets how many men, paid for and queued at that building |
| Drag a flag onto its own Barracks / Archery Range | disband the army and refund its still-queued orders |
| Right click | the whole selected army: move / attack; on a cleared cave: send it into its dungeon |
| Shift + right click | queue a ground waypoint: the army walks the route in order |
| Q / E | select the next Shieldman / Archer army |
| Arrows / WASD, middle drag, minimap | move the camera |
| M | hide/show the minimap |
| V | People panel: send idle villagers to work (also the People button) |
| T / L | town/dungeon view / leave the dungeon |
| Tab | hide/show the toolbar |
| Esc | pause menu: save, load, new game (map picker), settings |

Touch screens: tap = click, hold = right click, two-finger hold = queue a waypoint, two-finger drag = scroll.

**Window modes**: **F11**, or Esc > Settings > **Window**: **Corner** (today's small window in the corner), a resizable **Window**, or **Full screen** (in a browser: Normal / Full screen). The **Size** row picks how many screen pixels each game pixel takes (Auto keeps about 360 game px tall); Reset puts the corner window back in the bottom-right. The mode is saved.

Soldiers are only ever commanded as armies: a soldier can't be selected or ordered on his own. Each army has one kind (Shieldmen or Archers, picked by the building the flag came from), its own colour, and its count above the flag. A military building shows a small flag on its roof with the number of soldiers it can hand over right now; click the building, click it again and drag to pull an army (the drag sets its size, paid for and queued there); drag the flag back onto that building to disband it.

### Villagers, jobs, impressiveness and desires
- **Villagers are a pool.** Farms, Woodcutters, Quarries and Markets only offer job slots (Farmer, Woodcutter, Miner, Trader). A Woodcutter also needs a grown tree within 3 tiles to work (it says so in its info), wherever it stands. Press **V** (or the People button, which shows how many are idle) and use **+ / -** (hold to repeat) to send villagers to work; a job makes what its filled slots make. Newcomers start idle.
- **Auto** (button in the People panel title row): one press gives every idle villager a job, one at a time, to the job with the best score right now: Food first (a Farmer while Food income is short or the stock is low), then the resource you have least of (Wood, Stone, Gold, counting what the cheapest building you cannot afford yet is waiting for), never a resource whose storage is full, nothing for slots in buildings that do not work, and a little less for job groups with low mood. It never takes anybody off a job. **Always OFF/ON** (next to it) does the same for newcomers and new slots, at most every 3 seconds, and is saved with the city. The numbers are in `data/auto_jobs.json`. Press **G** (or the Auto button) to give jobs.
- **The village grows** while there is free House room, a Food surplus (at least 10 Food in the store and income for one more mouth) and enough impressiveness; a new villager arrives about every 20 seconds. People leave slowly (one at a time) when Houses are missing, when Food runs out, or when a job group stays very unhappy. Soldiers stay at the Barracks and share House room and Food.
- **Impressiveness** (the star meter next to Pop): what stands (every building type has its own value, repeats count less, variety counts) plus what happened (techs, cleared caves, won camps, raiders killed, the **Monument**), scaled by how many villagers saw it, fading slowly when nothing happens. Levels Unknown / Noticed / Admired / Legendary raise the villager limit and arrival speed, add influence tiles and unlock the Monument at Admired.
- **Desires**: each job group wants a home, food, firewood, safety after a raid, a Market and rest (Ponds). Unmet wants show as red icons in the People panel and lower that group's mood and output; meeting them again raises impressiveness.

### Soldiers, walls and raids
- **Training**: the **Barracks** trains Shieldmen (7 Food, 5 Wood) and the **Archery Range** trains Archers (7 Food, 9 Wood), one at a time, 4 seconds each. Both unlock with 2 Houses. The building a flag is pulled from decides the army's kind.
- **Armies**: there is no training panel — the roof flag is the only way to get soldiers, and it shows how many the building can give right now. Click a Barracks or Archery Range, click it again and drag the flag off the roof: the drag sets how many men the army will hold (up to 10 in one army), paid for and queued at that building, and the flag fills as they finish training. Up to 8 armies of 10, each in its own colour; click a flag (in the world or the corner) to select it. Drag a flag onto its own military building to disband it and refund its still-queued orders. Every soldier belongs to the army that ordered him, from the moment he is paid for.
- **Walls**: the Wall (5 Wood, on the toolbar after the Road) blocks walking, but your soldiers can climb a wall and walk along connected sections, one soldier per section. Archers get +1 range on a wall.
- **Tech tree**: build a Research hall and study techs (click it; tabs Tier 1 / 2 / 3). Tier 2 and 3 techs each need two earlier techs. **Stone Walls** unlocks the Stone Wall (2 Stone, 70 HP) and the **Gate**: soldiers and villagers walk through a Gate, raiders can't, so they break a wall or the gate instead. **Watchtowers** unlocks the Watchtower (shoots raiders within 5 tiles). Also: Granary (Storehouses +50%), Veterans (soldiers +2 HP), Field Medics (soldiers heal twice as fast), Delving (dungeon rewards +25%), Bulk Orders (buildings cost 15% less), Wide Banners (influence +1 tile).
- **Enemies**: **Zombies** guard the monster caves (18 HP, slow but tough to chew through), and each cave's dungeon is held by **Skeletons** (quick and fragile) and **Bone Callers**, under their Grave Warden.
- **Orc raids**: the **Ironjaw Clan** lives in the Black Crag at the top of the map, and its parties are **Orc Warriors** (12 HP, hard hitters) and **Orc Archers**, who shoot your soldiers from 4.5 tiles away but have to walk up to a wall to break it. About five minutes after you place your Keep it starts sending parties (2 raiders at first, 3 on Expert, growing to 6, every 2-3 minutes) at the nearest neutral camp or your Keep. Idle soldiers fight raiders that come within about 10 tiles of their post or march on a building that close, then walk back to their post; select their flag (Q / E or the corner) and right click to send them somewhere else. The neutral camps are orc camps too: their **Orc Guard** and **Orc Lookout** hold the ring until you beat them.

### The growing map
- **One map that grows.** Clear every cave of the land (the Black Crag doesn't count) and the land grows by itself on all four sides, with one short message: 48 x 40 tiles, then 72 x 60, 96 x 80, 120 x 100, 144 x 120 and 168 x 140 (at most 5 growths). Nothing moves: your buildings, your soldiers and the camera stay where they are, and the minimap keeps its size and zooms out.
- **New land, new caves.** Each growth brings 3-5 new caves, a neutral camp, lakes, rocks and crates. Its enemies are tougher (HP and damage +20% per growth, one more enemy per wave every second growth) and its rewards bigger (+25% per growth). Clear them all and the land grows again. You can build on the new land where your influence reaches.
- **Settlements are gone.** An older save that had Settlements still loads: your home city comes back whole and the game says "Settlements are gone."

## Build from source
1. Install [Godot 4.7.2](https://godotengine.org/) (standard build).
2. Clone this repo and open `project.godot` in Godot, then press F5.
3. Tests: `godot --headless --path . -s res://tests/test_raids.gd` (and the other `tests/test_*.gd` files).
4. Art and sounds are generated: `python tools/make_sprites.py` (needs Pillow) and `python tools/make_sfx.py`.

## Map editor

A map-making tool that lives in this repo: it draws the game's real tiles and writes
the same map files the game reads. It is a separate scene you launch yourself, not a
page in the game's start screen.

- **Open it:** double-click `tools\edit_maps.bat` (Windows). It needs Godot 4.7.2 in
  `..\tools\godot\` beside this folder; if yours is somewhere else, set `GODOT` to the
  Godot executable first. On other systems run `tools/edit_maps.sh`.
- **Tools:** `W` Water, `R` Rock, `E` Erase, `C` Cave, `O` Object (press O again for
  rock / crate / barrel / door), `S` Start (where the Keep goes). Drag on the canvas to
  paint a rectangle; click to place a cave, an object or the start.
- **Look around:** `1` / `2` / `3` zoom, `-` / `=` step it, arrow keys or a middle drag
  pan the map. `Ctrl+Z` undo, `Ctrl+Y` redo.
- **Shortcuts:** `Ctrl+S` Save, `Ctrl+Shift+S` Save as, `Ctrl+N` New, `Ctrl+O` the Open
  menu, `F5` Play — the same as the bar buttons. None of them acts while a text field has
  the keyboard.
- **The window** can be dragged bigger or maximised; it never goes under 960 x 720. The
  palette stays on the left, the inspector 300 px on the right (it scrolls), and the canvas
  takes the rest.
- **Inspector (right side):** the map's id, name, info and biome; the selected cave's
  waves, radii, rewards and dungeon; the objects list; the problems list (each problem
  wraps over several lines) — click a problem to jump to its tile — and a small picture of
  the whole map at the bottom: click it to go to that part of the map.
- **Save / Save as:** writes `data\maps\<id>.json` (Save as asks for a new id). Saving over
  one of the game's own maps asks once: "Overwrite the shipped map '…'?". New and Open ask
  "Discard unsaved changes?" first if the map has unsaved changes.
- **Play:** starts the real game on the map as saved. A map must have no problems, no
  unsaved changes, and be saved in the game's map folder before Play will run it.
- **Add to New game list:** puts the saved map on the start screen's New game page
  (writes `data\maps\maps.json`).

The editor writes nothing until you press Save or Add to New game list.

## License
CC0 1.0 (public domain), see [LICENSE](LICENSE). All art, sounds and code are original,
except the font.

## Credits
- Font: [Pixelify Sans](https://github.com/eifetx/Pixelify-Sans) by Stefie Justprince, from
  [Google Fonts](https://fonts.google.com/specimen/Pixelify+Sans). Licensed under the SIL Open Font
  License 1.1, not CC0: see `assets/fonts/pixelify_sans/OFL.txt`. The game uses it unmodified, with
  1 px less space above the capitals (`assets/fonts/pixelify_sans/pixelify_ui.tres`).
