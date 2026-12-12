shader_type canvas_item;
// ALIVE stage 4 (scripts/ambience.gd): on the volcanic map the lava and the
// glowing cracks pulse. On every ground chunk and lava layer of
// terrain_view.gd: while a tile's slow wave is up, its glowing pixels step ONE
// palette step up (red0 -> red1, red1 -> red2, red3 -> gold2, gold2 -> gold3);
// the lava's base (red2) and the basalt stay as they are. Palette colours in,
// palette colours out, whole tiles: no blur, no new colour. The wave drifts
// across the map (phase from the tile), `t` is the ambience's own time (stops
// while paused, follows the game speed, freezes with animate = false). Numbers
// in data/ambience.json ("pulse").
uniform float t = 0.0;
uniform float period = 9.0;  // seconds for one pulse
uniform float lit = 0.7;     // the part of the (triangle) wave above this is lit: 30 %
uniform float wave = 0.08;   // phase step per tile (the drift across the map)

varying vec2 world;

void vertex() {
	world = VERTEX;
}

// The palette (tools/make_sprites.py PALETTE), sRGB.
const vec3 RED0 = vec3(float(0x5c), float(0x1f), float(0x2a)) / 255.0;
const vec3 RED1 = vec3(float(0x8a), float(0x2e), float(0x30)) / 255.0;
const vec3 RED2 = vec3(float(0xb5), float(0x48), float(0x38)) / 255.0;
const vec3 RED3 = vec3(float(0xd9), float(0x71), float(0x4a)) / 255.0;
const vec3 GOLD2 = vec3(float(0xe6), float(0xbf), float(0x3e)) / 255.0;
const vec3 GOLD3 = vec3(float(0xf6), float(0xe4), float(0x9a)) / 255.0;

bool is(vec3 a, vec3 b) {
	return distance(a, b) < 0.02;
}

void fragment() {
	vec3 c = COLOR.rgb;
	// Only a red or a gold pixel can step: the grey basalt (most of the map)
	// leaves here, before any wave maths (this pass runs on every ground pixel).
	if (c.r > c.b + 0.15) {
		vec2 tile = floor(world / 16.0);
		float ph = t / period + (tile.x + tile.y) * wave + fract(tile.x * 0.618 + tile.y * 0.382) * 0.15;
		// A triangle wave (no sine): 0 at the trough, 1 at the crest.
		if (abs(fract(ph) * 2.0 - 1.0) > lit) {
			if (is(c, RED0)) {
				c = RED1;
			} else if (is(c, RED1)) {
				c = RED2;
			} else if (is(c, RED3)) {
				c = GOLD2;
			} else if (is(c, GOLD2)) {
				c = GOLD3;
			}
			COLOR.rgb = c;
		}
	}
}
