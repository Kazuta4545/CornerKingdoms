extends "res://tests/test_base.gd"
## Screenshots of building sites (the chunked build, 2026-12-14). A real window:
##   godot --path . -s res://tests/site_chunks_shot.gd -- --out=<dir>
## Writes <dir>/sites_overview.png (a House, a Woodcutter, a Market, a Barracks
## and a Monument at different stages, 1x) and <dir>/<type>_<percent>.png (one
## House and one Monument going 0 -> 95 %, 2x, the site in the middle). Uses
## only construction.gd's records, so it also runs on code before the chunks.

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")

const KEEP_AT := Vector2i(22, 38)

var m: Node
var dir := "."


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(dir)
	SettingsStore.default_path = "user://site_chunks_shot.cfg"
	Village.forced = 1
	ConstructionScript.forced = 1
	m = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	m.show_message("", 0.0)
	m.territory.bonus = 60.0
	m.economy.base_storage = -1.0
	for r in m.economy.resources.ids:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0
	m.economy.base_population = 200
	m.economy.impress_lock = Callable()
	m.economy.try_place(m.catalog.get_type("keep"), KEEP_AT)
	# The overview: five sites, each at its own stage (delivered, built).
	var plan := [["house", 0.66, 0.35], ["woodcutter", 1.0, 0.5], ["market", 0.75, 0.45],
		["barracks", 0.5, 0.25], ["monument", 0.6, 0.55]]
	var ids := []
	var at_sum := Vector2.ZERO
	for p in plan:
		var id := place(str(p[0]))
		set_stage(id, float(p[1]), float(p[2]))
		ids.append(id)
		at_sum += site_center(id)
	m.camera.set_zoom_index(m.camera.index_of(1.0))
	m.camera.jump_to(at_sum / ids.size())
	await settle()
	save("sites_overview.png")
	for id in ids:
		m.economy.try_remove(m.model.get_building(id).origin)
	# One House and one Monument going up, 2x, centred.
	for type_id in ["house", "monument"]:
		var id := place(type_id)
		m.camera.set_zoom_index(m.camera.index_of(2.0))
		m.camera.jump_to(site_center(id))
		for pct in [0, 20, 40, 60, 80, 95]:
			set_stage(id, minf(1.0, pct / 100.0 + 0.15), pct / 100.0)
			await settle()
			save("%s_%02d.png" % [type_id, pct])
		m.economy.try_remove(m.model.get_building(id).origin)
	m.free()
	ConstructionScript.forced = -1
	Village.forced = -1
	finish("site chunks shot")


func place(type_id: String) -> int:
	var t: Dictionary = m.catalog.get_type(type_id)
	for ring in range(2, 30):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := KEEP_AT + Vector2i(dx, dy)
				if m.model.can_place(at + Vector2i(-1, -1), t.size + Vector2i(2, 2)) and m.economy.try_place(t, at) == "":
					return m.model.building_at(at)
	return -1


## `delivered` of the cost brought, `built` of the work done (both 0..1).
func set_stage(id: int, delivered: float, built: float) -> void:
	var c = m.town.construction
	var rec: Dictionary = c.record_of(id)
	var d := {}
	for r in rec.cost:
		d[r] = floori(float(rec.cost[r]) * delivered)
	rec.delivered = d
	rec.done = float(rec.need) * minf(built, c.delivered_fraction(id))


func site_center(id: int) -> Vector2:
	var info: Dictionary = m.model.get_building(id)
	return Vector2(info.origin * 16) + Vector2(info.size * 16) * 0.5


func settle() -> void:
	await create_timer(0.5).timeout
	m.impacts.effects.clear()   # placing/demolishing dust would stay frozen in a still
	m.impacts.queue_redraw()
	m.view.queue_redraw()
	for _i in 3:
		await RenderingServer.frame_post_draw


func save(name: String) -> void:
	var path := dir.path_join(name)
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)
