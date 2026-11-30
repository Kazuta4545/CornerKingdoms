# Corner Kingdoms

A tiny pixel-art kingdom builder that lives in a 256 x 256 window in the corner of your screen. Build a town, train soldiers, clear monster caves, explore torch-lit dungeons, research techs, and defend your buildings from revenge raids. 20 maps across 12 biomes.

## Play

### In your browser
https://corner-kingdoms-site.vercel.app/play (no download; sound starts after your first click)

### On Windows (64-bit)
1. Download **[CornerKingdoms_win64.zip](https://github.com/Kazuta4545/CornerKingdoms/raw/main/build/CornerKingdoms_win64.zip)** (about 37 MB).
2. Right click the zip > **Extract All...** > **Extract**.
3. Open the extracted folder and double-click **CornerKingdoms.exe**.
4. If Windows shows "Windows protected your PC", click **More info**, then **Run anyway** (the game isn't code-signed).

The window opens in the bottom-right corner. Drag the six-dot grip (bottom right, next to the pin) to move it. Settings and saves are kept in `%APPDATA%\Godot\app_userdata\Corner Kingdoms`.

## Controls
| Key / mouse | Does |
|---|---|
| 1-9 or toolbar | pick a building, left click to place |
| X | Demolish tool (half refund) |
| Left click / drag | select soldiers |
| Right click | move / attack; on a cleared cave: send soldiers into its dungeon |
| Q / E | select all melee / ranged soldiers |
| Arrows / WASD, middle drag, minimap | move the camera |
| M | hide/show the minimap |
| T / L | town/dungeon view / leave the dungeon |
| Tab | hide/show the toolbar |
| Esc | pause menu: save, load, new game (map picker), settings |

Touch screens: tap = click, hold = right click, two fingers = scroll.

## Build from source
1. Install [Godot 4.7.2](https://godotengine.org/) (standard build).
2. Clone this repo and open `project.godot` in Godot, then press F5.
3. Tests: `godot --headless --path . -s res://tests/test_raids.gd` (and the other `tests/test_*.gd` files).
4. Art and sounds are generated: `python tools/make_sprites.py` (needs Pillow) and `python tools/make_sfx.py`.

## License
CC0 1.0 (public domain), see [LICENSE](LICENSE). All art, sounds and code are original.
