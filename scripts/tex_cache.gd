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
