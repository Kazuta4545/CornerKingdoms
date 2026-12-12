extends "res://tests/test_base.gd"
## Probe (not a suite): why does test_sfx's "every voice busy" check sometimes
## see fewer than 16 playing voices? Fills all voices with wave_start, then
## counts at different points and with a stalled frame.
##   godot --headless --path . -s res://tests/probe_sfx_voices.gd

func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main := await new_main()
	var sfx = main.sfx
	print("voices=", sfx.voices.size(), " wave_start len=", sfx.streams["wave_start"].get_length())
	var longest := 0.0
	for k in sfx.streams:
		longest = maxf(longest, sfx.streams[k].get_length())
	print("longest stream=", longest)

	# 1: count in the same frame the plays were issued
	fill(sfx)
	print("A same frame: ", sfx.playing_count(), "/", sfx.voices.size())
	await frames(1)
	print("B after 1 frame: ", sfx.playing_count(), "/", sfx.voices.size())

	# 2: how long until the plays end?
	for i in 40:
		await frames(1)
		var c: int = sfx.playing_count()
		if c < sfx.voices.size():
			print("C fell to ", c, " after ", i + 1, " more frames; deltas:")
			break
	sfx.stop_all()
	await frames(2)

	# 3: a stalled frame (a loaded machine can do this to the real suite)
	fill(sfx)
	OS.delay_msec(250)
	print("D after a 250 ms stall: ", sfx.playing_count(), "/", sfx.voices.size())
	sfx.stop_all()
	await frames(2)

	fill(sfx)
	OS.delay_msec(2000)
	print("E after a 2000 ms stall: ", sfx.playing_count(), "/", sfx.voices.size())
	sfx.stop_all()
	await frames(2)

	# 4: does play() report playing immediately?
	var p: AudioStreamPlayer = sfx.voices[0]
	p.stream = sfx.streams["wave_start"]
	print("F before play: ", p.playing, " playing=", p.playing)
	p.play()
	print("G right after play(): ", p.playing)
	await frames(1)
	print("H one frame later: ", p.playing)
	sfx.stop_all()
	await create_timer(0.2).timeout
	print("probe done")


func fill(sfx) -> void:
	for v in sfx.voices:
		v.stream = sfx.streams["wave_start"]
		v.play()
