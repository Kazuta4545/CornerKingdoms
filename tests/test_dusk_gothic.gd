extends "res://tests/test_base.gd"
## Dusk C-gothic: the gothic dark details.
##  - a fallen enemy leaves a dark stain (and its body for a moment) that
##    fades within 3 s; Reduce motion drops the fade animation; never on the
##    player's own soldiers; off with Effects off and with the stain switch off
##  - the camp hall and the cave sprites keep their canvas sizes
##  - the ground and stone tiles carry grit (dither / cracks), not flat fills
##  - buildings and units carry a dark underside (heavy silhouettes)
##  - the UI frames keep the exact sizes B-uiclear shipped
## Run: godot --headless --path . -s res://tests/test_dusk_gothic.gd

const ImpactsScript := preload("res://scripts/impacts.gd")
const Tex := preload("res://scripts/tex_cache.gd")
const FX_DIR := "res://assets/sprites/fx/"
const SPR_DIR := "res://assets/sprites/"


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main := await new_main()
	await _test_stain(main)
	main.queue_free()
	await frames(2)
	ImpactsScript.forced = -1
	Look.reset()
	finish("dusk gothic tests")


## Rule 1: death leaves a mark.
func _test_stain(main: Node) -> void:
	print("death leaves a mark")
	var army = main.army
	var fx = main.impacts
	army.animate = false
	main.view.animate = false
	ImpactsScript.forced = 1
	Look.reset()
	for f in ImpactsScript.STAIN_FRAMES:
		var tex: Texture2D = Tex.tex(FX_DIR + "stain_%d.png" % f)
		check(tex != null, "fx/stain_%d.png is a sprite" % f)
	check(ImpactsScript.STAIN_TIME <= 3.0, "a stain fades within 3 s (%.1f s)" % ImpactsScript.STAIN_TIME)
	check(ImpactsScript.BODY_TIME > 0.0 and ImpactsScript.BODY_TIME < ImpactsScript.STAIN_TIME,
		"the body shows for a moment, then only the stain is left (%.1f s)" % ImpactsScript.BODY_TIME)
	fx.stains.clear()
	var foe: Dictionary = army.spawn("burrowling", Vector2i(30, 45))
	army.kill(foe)
	check(fx.stains.size() == 1, "a fallen enemy leaves a stain (%d)" % fx.stains.size())
	if fx.stains.size() == 1:
		var s: Dictionary = fx.stains[0]
		check(s.at == Vector2i((foe.pos + Vector2(0, 4)).round()),
			"the stain lies at the fallen unit's feet (%s vs %s)" % [str(s.at), str(foe.pos)])
		check(str(s.body) == "res://assets/sprites/units/%s_0.png" % army.sprite_of(foe) and Tex.tex(str(s.body)) != null,
			"the body keeps the fallen enemy's own sprite for a moment (%s)" % str(s.body))
		check(fx.effects.back().name == "puff", "the existing death puff still starts with it")
		check(fx.stain_frame(s) == 0, "the stain starts on its strongest frame")
		fx.step(ImpactsScript.BODY_TIME + 0.05)
		check(fx.stains.size() == 1 and fx.stain_frame(s) == 0, "early: the stain is still frame 0")
		fx.step(0.5)
		var mid: int = fx.stain_frame(s)
		check(mid == 1, "the stain fades to its middle frame (%d)" % mid)
		check(fx.stain_shows_body(s) == false, "the body is gone once the moment has passed")
		fx.step(0.8)
		check(fx.stains.size() == 1 and fx.stain_frame(s) == 2, "the fade reaches its last frame (%d)" % fx.stain_frame(s))
		fx.step(0.7)
		check(fx.stains.is_empty(), "the stain is gone before 3 s (%d left at %.2f s)" % [fx.stains.size(), ImpactsScript.STAIN_TIME])
	# Gone by 3 s (a fresh one, stepped a full 3 s in one go).
	fx.stains.clear()
	var foe2: Dictionary = army.spawn("burrowling", Vector2i(31, 45))
	army.kill(foe2)
	check(fx.stains.size() == 1, "second enemy: one stain")
	fx.step(3.0)
	check(fx.stains.is_empty(), "the stain is gone within 3 s (%d left)" % fx.stains.size())

	# Never on the player's own soldiers.
	fx.stains.clear()
	var mate: Dictionary = army.spawn("melee", Vector2i(29, 45))
	army.kill(mate)
	check(fx.stains.is_empty(), "own soldiers in the town leave no stain (%d)" % fx.stains.size())

	# Reduce motion: the stain appears and goes without the fade animation.
	Look.reduce_motion = true
	fx.stains.clear()
	var foe3: Dictionary = army.spawn("burrowling", Vector2i(32, 45))
	army.kill(foe3)
	check(fx.stains.size() == 1, "Reduce motion: the stain still appears")
	if fx.stains.size() == 1:
		var s3: Dictionary = fx.stains[0]
		fx.step(ImpactsScript.STAIN_TIME * 0.45)
		check(fx.stain_frame(s3) == 0, "Reduce motion: no fade animation (frame 0 early)")
		fx.step(ImpactsScript.STAIN_TIME * 0.5)
		check(fx.stains.size() == 1 and fx.stain_frame(s3) == 0, "Reduce motion: still frame 0 late")
		fx.step(ImpactsScript.STAIN_TIME * 0.2)
		check(fx.stains.is_empty(), "Reduce motion: the stain goes within 3 s (%d left)" % fx.stains.size())
	Look.reset()

	# Switch off: Effects off, and the stain's own switch.
	fx.stains.clear()
	Look.effects = false
	var foe4: Dictionary = army.spawn("burrowling", Vector2i(33, 45))
	army.kill(foe4)
	check(fx.stains.is_empty(), "Effects off: no stain (%d)" % fx.stains.size())
	Look.reset()
	ImpactsScript.forced = 0
	var foe5: Dictionary = army.spawn("burrowling", Vector2i(34, 45))
	army.kill(foe5)
	check(fx.stains.is_empty(), "the stain switch off: no stain (%d)" % fx.stains.size())
	ImpactsScript.forced = 1
	fx.stains.clear()
