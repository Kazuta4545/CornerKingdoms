extends Node2D
## Drawn above a dungeon's darkness: torch flames (they glow), the boss's red
## swing warning, and the HP bars (always for soldiers; for enemies only when
## they stand in some light, so the dark still hides them). Whole tiles and
## whole pixels only.

const TILE := 16
const DIR := "res://assets/sprites/dungeon/"
const TORCH_FPS := 8.0
const TORCH_FRAMES := 3
const WARN_FILL := Color(0.71, 0.28, 0.22, 0.35)     ## palette red2, see-through
const WARN_FILL_HI := Color(0.85, 0.44, 0.29, 0.55)  ## palette red3 (blink)
const WARN_EDGE := Color("d9714a")                    ## palette red3

var dungeon: Node2D             ## dungeon.gd
var _cache: Dictionary = {}


func _tex(file: String) -> Texture2D:
	if not _cache.has(file):
		var p := DIR + file
		_cache[file] = load(p) if ResourceLoader.exists(p) else null
	return _cache[file]


func _draw() -> void:
	if dungeon == null:
		return
	var f := floori(dungeon.time * TORCH_FPS)
	for i in dungeon.torches.size():
		var t: Vector2i = dungeon.torches[i]
		var tex := _tex("torch_%d.png" % posmod(f + i, TORCH_FRAMES))
		if tex:
			draw_texture(tex, Vector2(t * TILE) + Vector2(8 - tex.get_width() / 2, 16 - tex.get_height()))
	var army: Node2D = dungeon.army
	for u in army.units:
		if u.get("windup", 0.0) > 0.0:
			_draw_warning(army.swing_tiles(u))
	army.draw_bars(self, func(u): return u.side == "player" or dungeon.light_at(u.pos + Vector2(0, -4)) > 0)


## Red tiles where the big swing will land; blinks 10 times a second.
func _draw_warning(tiles: Array[Vector2i]) -> void:
	var hi := floori(dungeon.time * 10.0) % 2 == 0
	var inside := {}
	for c in tiles:
		inside[c] = true
	for c in tiles:
		var p := Vector2(c * TILE)
		draw_rect(Rect2(p, Vector2(TILE, TILE)), WARN_FILL_HI if hi else WARN_FILL)
		if not inside.has(c + Vector2i.UP):
			draw_rect(Rect2(p, Vector2(TILE, 1)), WARN_EDGE)
		if not inside.has(c + Vector2i.DOWN):
			draw_rect(Rect2(p + Vector2(0, TILE - 1), Vector2(TILE, 1)), WARN_EDGE)
		if not inside.has(c + Vector2i.LEFT):
			draw_rect(Rect2(p, Vector2(1, TILE)), WARN_EDGE)
		if not inside.has(c + Vector2i.RIGHT):
			draw_rect(Rect2(p + Vector2(TILE - 1, 0), Vector2(1, TILE)), WARN_EDGE)
