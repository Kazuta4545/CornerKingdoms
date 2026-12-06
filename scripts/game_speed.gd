class_name GameSpeed
extends RefCounted
## Game speed x1 / x2 / x3 (Settings > Game speed) is Engine.time_scale: the
## delta every game rule sees in _process is multiplied by it, so the economy,
## production, carriers, walkers, trees, army, raids, dungeons, build and
## research timers all speed up together.
##
## The UI must NOT: camera scrolling, touch panning, status-line messages,
## tooltips, fades, button flashes and the pause menu keep real seconds, so
## they hand their _process delta through `real_delta()` first.



## `delta` was already scaled by Engine.time_scale; give the real seconds back.
static func real_delta(delta: float) -> float:
	return delta / maxf(Engine.time_scale, 0.001)
