shader_type canvas_item;
// Day and night (Dusk pass S5 + P5): one full-screen pass over the world
// canvas only. Every world pixel is looked up in a 32-step 3D table of the
// 64-colour Dusk palette (assets/palette/dusk_lut_*.png, written by
// tools/make_day_night_luts.py from data/day_night.json "palette_pass"), so
// the look at every phase stays inside the palette:
//   S5  the phase tables: day is the grey overcast afternoon (dim day), dusk
//       and dawn are a warm dim grade, night is the palette-mapped night; two
//       tables are blended per pixel through a 4 x 4 Bayer threshold on
//       lut_mix so no in-between colour ever appears. Light pools bring back
//       the day colour in three stepped, warm bands (outer, mid, inner),
//       dithered at the band edges by the same Bayer pattern.
//   P5  the biome's grade (a colour bias before the table) and a Bayer-dithered
//       night vignette: the corners fall one palette step darker (lut_dark).
// The HUD lives on CanvasLayers above this one and is never tinted. Numbers
// come from data/day_night.json (scripts/day_night.gd).

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D lut_a : filter_nearest, repeat_disable;      // phase table A
uniform sampler2D lut_b : filter_nearest, repeat_disable;      // phase table B
uniform sampler2D lut_dark : filter_nearest, repeat_disable;   // night, one step darker
uniform sampler2D lut_pool0 : filter_nearest, repeat_disable;  // pool outer band
uniform sampler2D lut_pool1 : filter_nearest, repeat_disable;  // pool mid band
uniform sampler2D lut_pool2 : filter_nearest, repeat_disable;  // pool inner band
uniform float lut_mix = 0.0;          // 0 = all table A .. 1 = all table B (Bayer)
uniform vec3 grade = vec3(1.0);       // per-biome colour bias before the table
uniform float vignette = 0.0;         // night vignette strength (0 by day)
uniform vec2 screen_px = vec2(256.0); // the canvas in whole pixels
uniform vec4 lights[64];              // x, y (screen px), radius (screen px), unused
uniform int light_count = 0;
uniform float pool = 0.0;             // how much light pools show this phase

const float LUT_STEPS = 32.0;
// 4 x 4 ordered dither threshold (Bayer), row by row, 0..15.
const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

// The table pixel for a colour: 32 steps per channel, idx = x + y*32 + z*1024,
// packed into a 256 x 128 (RGB) image, whole pixels so it never filters.
vec2 lut_uv(vec3 c) {
	ivec3 i = clamp(ivec3(floor(c * LUT_STEPS)), ivec3(0), ivec3(31));
	int idx = i.x + i.y * 32 + i.z * 1024;
	return (vec2(float(idx % 256), float(idx / 256)) + 0.5) / vec2(256.0, 128.0);
}

void fragment() {
	vec3 day = clamp(texture(screen_tex, SCREEN_UV).rgb * grade, 0.0, 1.0);
	vec2 uv = lut_uv(day);
	// Whole screen pixels: the dither never shimmers while the camera moves.
	ivec2 px = ivec2(floor(SCREEN_UV * screen_px));
	float bayer = (BAYER[(px.y % 4) * 4 + (px.x % 4)] + 0.5) / 16.0;
	vec3 ca = texture(lut_a, uv).rgb;
	vec3 cb = texture(lut_b, uv).rgb;
	vec3 outc = mix(ca, cb, step(bayer, lut_mix));
	// P5: at night the corners fall one palette step darker through a Bayer edge.
	if (vignette > 0.0) {
		float d = length((SCREEN_UV - 0.5) * 2.0);
		if (bayer < smoothstep(0.78, 1.25, d) * vignette) {
			outc = texture(lut_dark, uv).rgb;
		}
	}
	// Light pools: the nearest edge of any pool gives p 1 (centre) .. 0 (edge);
	// three Bayer-dithered steps pick the outer, mid or inner warm band.
	float p = 0.0;
	vec2 sp = vec2(px) + 0.5;
	for (int i = 0; i < light_count; i++) {
		float r = max(lights[i].z, 1.0);
		p = max(p, clamp(1.0 - distance(sp, lights[i].xy) / r, 0.0, 1.0));
	}
	float pv = p * pool * 3.0;
	int band = int(floor(pv));
	if (pv - float(band) > bayer) {
		band += 1;
	}
	if (band == 1) {
		outc = texture(lut_pool0, uv).rgb;
	} else if (band == 2) {
		outc = texture(lut_pool1, uv).rgb;
	} else if (band >= 3) {
		outc = texture(lut_pool2, uv).rgb;
	}
	COLOR = vec4(outc, 1.0);
}
