class_name SettingsStore
extends RefCounted
## Player settings saved to user://settings.cfg (a plain INI-style ConfigFile):
##   [audio]   sfx = 0..100, bgm = 0..100   (percent; 0 mutes the bus)
##   [display] scale = 1..4                 (window = 256 x scale pixels)
##             shake = true/false           (1 px screen shake on deaths / cave clears)
## On Windows the file is %APPDATA%\Godot\app_userdata\Corner Kingdoms\settings.cfg.
## Missing or broken values fall back to the defaults below.
## Tests set `SettingsStore.default_path` to a different file first, so they
## never change Jamie's real settings.

const SFX_BUS := "SFX"
const BGM_BUS := "BGM"
const DEFAULT_VOLUME := 80
const DEFAULT_SCALE := 1
const DEFAULT_SHAKE := true

static var default_path := "user://settings.cfg"

var path: String
var sfx := DEFAULT_VOLUME
var bgm := DEFAULT_VOLUME
var scale := DEFAULT_SCALE
var screen_shake := DEFAULT_SHAKE


func _init(p_path: String = "") -> void:
	path = p_path if p_path != "" else default_path


## Reads the file. Returns false (and keeps the defaults) if it doesn't exist.
func load_file() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	sfx = _percent(cfg.get_value("audio", "sfx", DEFAULT_VOLUME))
	bgm = _percent(cfg.get_value("audio", "bgm", DEFAULT_VOLUME))
	var s = cfg.get_value("display", "scale", DEFAULT_SCALE)
	scale = clampi(int(s), 1, WindowSizer.MAX_SCALE) if (s is int or s is float) else DEFAULT_SCALE
	var sh = cfg.get_value("display", "shake", DEFAULT_SHAKE)
	screen_shake = sh if sh is bool else DEFAULT_SHAKE
	return true


func save() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("audio", "bgm", bgm)
	cfg.set_value("display", "scale", scale)
	cfg.set_value("display", "shake", screen_shake)
	return cfg.save(path)


## Push both volumes to the audio buses.
func apply_audio() -> void:
	set_bus_percent(SFX_BUS, sfx)
	set_bus_percent(BGM_BUS, bgm)


## 100% = 0 dB, 50% = about -6 dB, 0% = muted.
static func set_bus_percent(bus: String, percent: int) -> void:
	var idx := ensure_bus(bus)
	AudioServer.set_bus_mute(idx, percent <= 0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(percent, 0.01) / 100.0))


## Index of the bus, creating it (sending to Master) if the layout lacks it.
static func ensure_bus(bus: String) -> int:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus)
		AudioServer.set_bus_send(idx, "Master")
	return idx


static func _percent(v) -> int:
	if v is int or v is float:
		return clampi(int(v), 0, 100)
	return DEFAULT_VOLUME
