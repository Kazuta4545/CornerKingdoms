// Dungeon darkness with hard-edged light rings (crisp pixel art, no gradients).
// Drawn as one rectangle over the whole dungeon by scripts/dungeon_light.gd.
// For every WORLD pixel (whole pixels: the position is floored to the pixel
// centre) it takes the brightest light level from up to MAX_LIGHTS lights.
// A light has 3 rings: inside 50 % of its radius = level 3 (no darkness),
// 75 % = level 2, 100 % = level 1; outside = level 0 (darkest). `strength`
// caps a light's level (a small bolt only reaches level 2). Only 4 alpha
// values ever come out, so the picture stays banded and sharp at any scale.
shader_type canvas_item;
render_mode unshaded;

const int MAX_LIGHTS = 64;
uniform int light_count = 0;
uniform vec4 lights[64];   // x, y (world px), radius (px), strength (1-3)
uniform vec4 dark_color : source_color = vec4(0.102, 0.078, 0.125, 1.0);  // palette "outline"
uniform vec4 level_alpha = vec4(0.86, 0.62, 0.34, 0.0);  // darkness at level 0, 1, 2, 3

varying vec2 world;

void vertex() {
	world = VERTEX;   // the node sits at the world origin, so local = world pixels
}

void fragment() {
	vec2 px = floor(world) + vec2(0.5);
	float best = 0.0;
	for (int i = 0; i < MAX_LIGHTS; i++) {
		if (i >= light_count) {
			break;
		}
		vec4 l = lights[i];
		float d = distance(px, l.xy);
		float lv = 0.0;
		if (d < l.z * 0.5) {
			lv = 3.0;
		} else if (d < l.z * 0.75) {
			lv = 2.0;
		} else if (d < l.z) {
			lv = 1.0;
		}
		best = max(best, min(lv, l.w));
	}
	float a = level_alpha.x;
	if (best > 2.5) {
		a = level_alpha.w;
	} else if (best > 1.5) {
		a = level_alpha.z;
	} else if (best > 0.5) {
		a = level_alpha.y;
	}
	COLOR = vec4(dark_color.rgb, a);
}
