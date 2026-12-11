shader_type canvas_item;
// Day and night (stage D1): one full-screen pass over the world canvas only.
// Every pixel is pushed toward grey (sat), multiplied by the phase's tint and
// capped at `lift` (snow and stone stay dim at night); the light pools of the
// buildings bring back the day colour, warmed, in two stepped bands like the
// dungeon's pools. The HUD lives on CanvasLayers above this one and is never
// tinted. Numbers come from data/day_night.json (scripts/day_night.gd).
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec4 tint = vec4(1.0);        // multiply, per phase
uniform float sat = 1.0;              // 0 = grey, 1 = the day colour
uniform float lift = 1.0;             // brightness cap (snow stays dim at night)
uniform vec2 screen_px = vec2(256.0); // the canvas in whole pixels
uniform vec4 lights[64];              // x, y (screen px), radius (screen px), unused
uniform int light_count = 0;
uniform float pool = 0.0;             // how much a light pool brings back the day colour

void fragment() {
	vec3 day = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(day, vec3(0.299, 0.587, 0.114));
	vec3 night = min(mix(vec3(g), day, sat) * tint.rgb, vec3(lift));
	// Whole screen pixels, so the pools never shimmer while the camera moves.
	vec2 px = floor(SCREEN_UV * screen_px) + 0.5;
	float lit = 0.0;
	for (int i = 0; i < light_count; i++) {
		float d = distance(px, lights[i].xy);
		float r = lights[i].z;
		// Two stepped bands, like the dungeon's pools: inner full, outer half.
		lit = max(lit, d < r * 0.55 ? 0.8 : (d < r ? 0.4 : 0.0));
	}
	vec3 warm = day * vec3(1.0, 0.93, 0.80);
	COLOR = vec4(mix(night, warm, lit * pool), 1.0);
}
