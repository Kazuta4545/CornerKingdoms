class_name Sfx
extends Node
## Plays the game's sound effects (assets/sfx/<key>.wav, made by
## tools/make_sfx.py) through the "SFX" bus, so the SFX volume slider (and 0% =
## muted) controls every one of them.
##
## play(key, at) asks for one sound. `at` is a world position (pixels) for map
## events; leave it out for UI sounds. Rules:
##   - World sounds are refused while the game is paused. UI sounds (menu
##     clicks, slider ticks) still play: the menu only exists while paused.
##     Sounds already playing are allowed to finish.
##   - On screen = full volume. Off screen up to FAR px beyond the view edge =
##     quieter; further away = skipped (you can't hear a fight across the map).
##   - Voice limits: each key has its own limit of sounds playing at once, at
##     most PER_FRAME starts of one key per frame, a global pool of WORLD_VOICES
##     voices for map sounds plus UI_VOICES kept for the UI. When a limit is hit
##     a world sound is skipped (nothing gets cut off); a UI sound with every
##     voice busy replaces the oldest UI sound.
##   - Small random pitch/volume changes so repeated hits don't sound robotic.
## Every request is logged in `requests` (tests check them; nothing is ever
## heard in headless runs).

const DIR := "res://assets/sfx/"
const BUS := "SFX"
const WORLD_VOICES := 12
const UI_VOICES := 4
const PER_FRAME := 2
const FAR := 160.0          ## px beyond the view edge where world sounds stop
const OFFSCREEN_DB := -6.0  ## extra quietness just off screen (fades to -14 dB at FAR)

## key -> volume (dB), voice limit, pitch variation (+/-), ui, min gap (ms)
const SOUNDS := {
	"melee_hit":     {"db": 0.0,  "limit": 4, "pitch": 0.07},
	"arrow_fire":    {"db": -2.0, "limit": 3, "pitch": 0.06},
	"arrow_hit":     {"db": -1.0, "limit": 3, "pitch": 0.07},
	"soldier_death": {"db": 0.0,  "limit": 2, "pitch": 0.04},
	"enemy_death":   {"db": 0.0,  "limit": 2, "pitch": 0.05},
	"wave_start":    {"db": -1.0, "limit": 1, "pitch": 0.03},
	"cave_cleared":  {"db": 0.0,  "limit": 1, "pitch": 0.0},
	"coins":         {"db": -2.0, "limit": 1, "pitch": 0.02},
	"build":         {"db": -1.0, "limit": 3, "pitch": 0.06},
	"demolish":      {"db": -1.0, "limit": 2, "pitch": 0.05},
	"trained":       {"db": -1.0, "limit": 1, "pitch": 0.0},
	"blocked":       {"db": 0.0,  "limit": 1, "pitch": 0.03, "ui": true, "gap": 150},
	"click":         {"db": 0.0,  "limit": 2, "pitch": 0.04, "ui": true},
	"hover":         {"db": 0.0,  "limit": 1, "pitch": 0.05, "ui": true, "gap": 40},
	"menu_open":     {"db": 0.0,  "limit": 1, "pitch": 0.0,  "ui": true},
	"menu_close":    {"db": 0.0,  "limit": 1, "pitch": 0.0,  "ui": true},
	"slider_tick":   {"db": 0.0,  "limit": 2, "pitch": 0.0,  "ui": true, "gap": 30},
}
## Dungeon sounds (same fields). Kept in their own list so SOUNDS stays the
## original 17 town sounds.
const EXTRA_SOUNDS := {
	"bone_rattle":   {"db": 0.0,  "limit": 2, "pitch": 0.06},
	"bolt_cast":     {"db": -2.0, "limit": 2, "pitch": 0.05},
	"bolt_hit":      {"db": -1.0, "limit": 3, "pitch": 0.06},
	"cleave_windup": {"db": 0.0,  "limit": 1, "pitch": 0.02},
	"cleave":        {"db": 0.0,  "limit": 1, "pitch": 0.03},
	"door_hit":      {"db": -1.0, "limit": 3, "pitch": 0.06},
	"door_break":    {"db": 0.0,  "limit": 1, "pitch": 0.02},
	"stairs":        {"db": -3.0, "limit": 2, "pitch": 0.05},
}
## Raid + biome sounds (raids + biomes chat), their own list too.
const RAID_SOUNDS := {
	"building_hit":      {"db": -2.0, "limit": 3, "pitch": 0.07},
	"building_collapse": {"db": 0.0,  "limit": 1, "pitch": 0.03},
	"raid_horn":         {"db": 0.0,  "limit": 1, "pitch": 0.0},
	"object_break":      {"db": -1.0, "limit": 2, "pitch": 0.05},
	"research_done":     {"db": -1.0, "limit": 1, "pitch": 0.0},
}
## The great wolf (ALIVE stage 7): its own list, so the older lists keep their pins.
const WOLF_SOUNDS := {
	"howl":              {"db": -2.0, "limit": 1, "pitch": 0.03},
}
## Building sites built in chunks (2026-12-14): a block lands with a soft tok.
## Many blocks land at once in a busy town, so it is quiet and at most one every
## 330 ms (about 3 a second, Jamie).
const SITE_SOUNDS := {
	"tok":               {"db": -8.0, "limit": 2, "pitch": 0.10, "gap": 330},
}
## Dusk UI sounds (A-ui): screen transitions, the Esc menu's throw, exit and
## the save badge. Their own list too, so SOUNDS stays the original 17.
## All quiet (their WAVs peak at -13 / -14 dBFS, under menu_open's -10).
const DUSK_SOUNDS := {
	"transition_whoosh": {"db": 0.0, "limit": 1, "pitch": 0.0, "ui": true},
	"menu_throw":        {"db": 0.0, "limit": 1, "pitch": 0.0, "ui": true},
	"exit_close":        {"db": 0.0, "limit": 1, "pitch": 0.0, "ui": true},
	"save_chime":        {"db": 0.0, "limit": 1, "pitch": 0.0, "ui": true},
}
## Dusk C-torches: the quiet flame crackle played near the camera at night.
## Its WAV peaks at -19 dBFS, under menu_open's -10.
const TORCH_SOUNDS := {
	"crackle": {"db": -4.0, "limit": 1, "pitch": 0.12, "gap": 700},
}
## Dusk C-weather-fx: the weather loops and thunder, its own list too, so the
## older lists keep their pins. "rain" and "wind" are loops ("loop": true),
## driven by set_loop(key, level) with the weather's intensity; "thunder" is a
## one-shot played by play("thunder") with the lightning. All quiet (their
## WAVs peak at -18 / -19 / -9 dBFS, under menu_open's -10) and on the SFX
## bus, behind the Sound settings.
const WEATHER_SOUNDS := {
	"rain":    {"db": -6.0,  "limit": 1, "pitch": 0.0, "loop": true},
	"wind":    {"db": -6.0,  "limit": 1, "pitch": 0.0, "loop": true},
	"thunder": {"db": -4.0,  "limit": 1, "pitch": 0.05},
}

var streams: Dictionary = {}           ## key -> AudioStream (null if the file is missing)
var voices: Array[AudioStreamPlayer] = []
var loop_players: Dictionary = {}       ## key -> the looping weather AudioStreamPlayer
var loop_levels: Dictionary = {}        ## key -> its level 0..1 now (tests)
var requests: Array[String] = []        ## every play() call, in order
var played: Array[String] = []          ## the ones that really started
var camera: Camera2D                    ## camera_rig.gd; optional (positions ignored without it)
var _rng := RandomNumberGenerator.new() ## own generator: never touches the game's randomness
var _frame_starts: Dictionary = {}      ## key -> starts this frame
var _frame := -1
var _last_ms: Dictionary = {}           ## key -> Time.get_ticks_msec() of the last start


func _init() -> void:
	name = "Sfx"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 4545
	for key in SOUNDS.keys() + EXTRA_SOUNDS.keys() + RAID_SOUNDS.keys() + WOLF_SOUNDS.keys() + SITE_SOUNDS.keys() + DUSK_SOUNDS.keys() + TORCH_SOUNDS.keys() + WEATHER_SOUNDS.keys():
		var path: String = DIR + key + ".wav"
		streams[key] = load(path) if ResourceLoader.exists(path) else null
	for i in WORLD_VOICES + UI_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		p.process_mode = Node.PROCESS_MODE_ALWAYS   # sounds already playing may finish during pause
		p.set_meta("key", "")
		voices.append(p)
		add_child(p)


func _enter_tree() -> void:
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	stop_all()


## Stop every voice (game closing): no playback is left behind at exit.
func stop_all() -> void:
	for p in voices:
		p.stop()
		p.stream = null
	for key in loop_players:
		var lp: AudioStreamPlayer = loop_players[key]
		lp.stop()
		loop_levels[key] = 0.0


## Ask for sound `key`. `at` = world position (map events) or Vector2.INF (UI).
## Returns true if it started.
func play(key: String, at: Vector2 = Vector2.INF) -> bool:
	requests.append(key)
	var spec: Dictionary = SOUNDS.get(key, EXTRA_SOUNDS.get(key, RAID_SOUNDS.get(key, WOLF_SOUNDS.get(key, SITE_SOUNDS.get(key, DUSK_SOUNDS.get(key, TORCH_SOUNDS.get(key, WEATHER_SOUNDS.get(key, {}))))))))
	if spec.is_empty() or not is_inside_tree():
		return false
	var ui := bool(spec.get("ui", false))
	if not ui and get_tree().paused:
		return false
	var db := float(spec.db)
	if at != Vector2.INF:
		var d := offscreen_distance(at)
		if d > FAR:
			return false
		if d > 0.0:
			db += OFFSCREEN_DB - 8.0 * d / FAR
	if streams.get(key) == null:
		return false
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		_frame_starts.clear()
	if int(_frame_starts.get(key, 0)) >= PER_FRAME:
		return false
	if playing_count(key) >= int(spec.limit):
		return false
	var now := Time.get_ticks_msec()
	if spec.has("gap") and _last_ms.has(key) and now - int(_last_ms[key]) < int(spec.gap):
		return false
	var p := _free_voice(ui)
	if p == null:
		return false
	_frame_starts[key] = int(_frame_starts.get(key, 0)) + 1
	_last_ms[key] = now
	p.stream = streams[key]
	p.volume_db = db + _rng.randf_range(-1.0, 1.0)
	var v := float(spec.pitch)
	p.pitch_scale = 1.0 + _rng.randf_range(-v, v)
	p.set_meta("key", key)
	p.play()
	played.append(key)
	return true


## Dusk C-weather-fx: the level (0..1) of the looping weather sound `key`
## ("rain" / "wind"). 0 stops it. Each loop has its own player outside the 16
## one-shot voices, on the same SFX bus (so the Sound settings control it),
## playing the WAV looped. The first call makes the player. A loop is a world
## sound: it pauses with the game (the pause menu) and picks up on resume.
func set_loop(key: String, level: float) -> void:
	var spec: Dictionary = WEATHER_SOUNDS.get(key, {})
	if spec.is_empty() or not is_inside_tree():
		return
	var lv := clampf(level, 0.0, 1.0)
	loop_levels[key] = lv
	var p: AudioStreamPlayer = loop_players.get(key, null)
	if lv <= 0.0:
		if p != null and p.playing:
			p.stop()
		return
	if p == null:
		p = AudioStreamPlayer.new()
		p.name = "Loop_" + key
		p.bus = BUS
		p.process_mode = Node.PROCESS_MODE_PAUSABLE   # not Sfx's ALWAYS: silent while paused
		add_child(p)
		var s = streams.get(key)
		if s is AudioStreamWAV:
			var c: AudioStreamWAV = s.duplicate()
			c.loop_mode = AudioStreamWAV.LOOP_FORWARD
			c.loop_begin = 0
			c.loop_end = int(round(c.get_length() * float(c.mix_rate)))
			p.stream = c
		loop_players[key] = p
	if p.stream == null:
		return
	p.volume_db = float(spec.get("db", 0.0)) + linear_to_db(maxf(lv, 0.001))
	if not p.playing:
		p.play()


## True while the looping weather sound `key` is playing.
func loop_playing(key: String) -> bool:
	var p = loop_players.get(key, null)
	return p != null and p is AudioStreamPlayer and p.playing


## How many voices are playing `key` right now ("" = all of them).
func playing_count(key := "") -> int:
	var n := 0
	for p in voices:
		if p.playing and (key == "" or p.get_meta("key") == key):
			n += 1
	return n


## Pixels from `at` to the visible map area (0 = on screen).
func offscreen_distance(at: Vector2) -> float:
	if camera == null:
		return 0.0
	var view := Rect2(Vector2(camera.cam), camera.visible_world() if camera.has_method("visible_world")
		else Vector2(camera.view_size.x, camera.view_size.y - camera.bottom_margin))
	var dx := maxf(view.position.x - at.x, at.x - view.end.x)
	var dy := maxf(view.position.y - at.y, at.y - view.end.y)
	return Vector2(maxf(dx, 0.0), maxf(dy, 0.0)).length()


func count(key: String) -> int:
	return requests.count(key)


func clear_log() -> void:
	requests.clear()
	played.clear()


## World voices are the first WORLD_VOICES players; UI sounds use the rest
## (and may borrow a free world voice). If every voice is busy, a UI sound
## takes over the UI voice that has played longest, so a menu click is never
## lost; a world sound is skipped instead.
func _free_voice(ui: bool) -> AudioStreamPlayer:
	var order := range(WORLD_VOICES, voices.size()) + range(WORLD_VOICES) if ui else range(WORLD_VOICES)
	for i in order:
		if not voices[i].playing:
			return voices[i]
	if not ui:
		return null
	var oldest: AudioStreamPlayer = voices[WORLD_VOICES]
	for i in range(WORLD_VOICES, voices.size()):
		if voices[i].get_playback_position() > oldest.get_playback_position():
			oldest = voices[i]
	oldest.stop()
	return oldest


## Every button in the game clicks when pressed and ticks softly on hover.
## A button with meta "sfx_click" = false stays quiet (it plays its own sound,
## e.g. the menu button opens the menu with "menu_open").
func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		watch_button(n)


func watch_button(b: BaseButton) -> void:
	if b.has_meta("sfx_watched"):
		return
	b.set_meta("sfx_watched", true)
	b.pressed.connect(func():
		if b.get_meta("sfx_click", true):
			play("click"))
	b.mouse_entered.connect(func():
		if not b.disabled:
			play("hover"))


## Hook up buttons that existed before this node joined the tree.
func watch_tree(root: Node) -> void:
	if root is BaseButton:
		watch_button(root)
	for c in root.get_children():
		watch_tree(c)
