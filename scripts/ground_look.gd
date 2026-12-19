extends RefCounted
class_name GroundLook
## Dusk C-ground: the switch for the ground's new look layer (terrain_view.gd):
##   - W8 clumped scatter: grass tufts, stones, moss and mushrooms in patches,
##     with calm clearings between them (terrain_view.gd decor_at)
##   - W4 / W5 soft seams: the dithered band where rock or water meets ground
##     (rock_mask / water_mask + the dither_<mask> / seam_<mask> tiles)
##   - hollow fog, and the bones half buried on the volcanic ash lands
##   - P1 shore foam (the stepped 1 px foam line, moves with Reduce motion off)
##   - P7 still reflections of the trees on the shore tiles
##   - S2 the 1 px darker ground ring under each building footprint
## The ground tiles and sprites themselves are always the new art; this switch
## only turns the extras drawn on top of them on and off.
## -1 = the real rule (on only in the real game: the main loop has no script),
## 0 = off (suites and sims run without it unless they set forced = 1), 1 = on.
## Tests that turn it on set it back to -1 when they are done.

static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	return Engine.get_main_loop().get_script() == null
