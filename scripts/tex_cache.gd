extends RefCounted
## One texture cache shared by everything that draws sprites every frame
## (army, town view, dungeon view/overlay, impact effects). Each path is
## loaded once; a missing file is remembered as null (the caller draws its
## fallback), so the file system isn't asked again every frame.
##   const Tex := preload("res://scripts/tex_cache.gd")
##   var t := Tex.tex("res://assets/sprites/fx/puff_0.png")

static var _cache: Dictionary = {}


static func tex(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


## The see-through ground shadow under buildings, trees and camp halls: the
## sprite's own silhouette in black, a little down and right (light comes from
## the top-left). Sprites carry no baked shadow; this is drawn under them.
const SHADOW_OFFSET := Vector2(1, 2)
const SHADOW_COLOR := Color(0, 0, 0, 0.33)


static func draw_shadow(ci: CanvasItem, t: Texture2D, rect: Rect2) -> void:
	ci.draw_texture_rect(t, Rect2(rect.position + SHADOW_OFFSET, rect.size), false, SHADOW_COLOR)


## A unit's contact shadow: a see-through pill under its feet. `x` is the
## sprite's centre column, `foot` its bottom row, `w` its width.
static func draw_contact_shadow(ci: CanvasItem, x: float, foot: float, w: int) -> void:
	var half := maxi(2, int(w * 0.3))
	ci.draw_rect(Rect2(x - half, foot, half * 2 + 1, 1), SHADOW_COLOR)
	ci.draw_rect(Rect2(x - half + 1, foot + 1, half * 2 - 1, 1), SHADOW_COLOR)
