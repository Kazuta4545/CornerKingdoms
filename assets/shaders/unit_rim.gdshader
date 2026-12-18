shader_type canvas_item;
// Dusk B-lights (K15): a 1 px cold rim light on the top-left edge of unit
// silhouettes at night, so units never go full black outside the light pools
// ("Units never go full black: a 1 px rim light / outline at night outside
// light pools"). Applied to the unit-drawing CanvasItems (army.gd, walkers,
// carriers) at the Full and Simple levels, with `rim` following the night
// glow (0 by day: the sprite draws exactly as without this shader). It also
// carries the stepped 4-band light() the other world items get, so units are
// lit by the real lights the same way.
uniform float rim = 0.0;                                  // 0 by day .. strength at night
uniform vec4 rim_color : source_color = vec4(0.275, 0.776, 0.804, 1.0);   // palette ice1

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float a = texture(TEXTURE, UV).a;
	if (rim > 0.0 && a > 0.0) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		// Light comes from the top-left: the rim sits on the left and top edges.
		float l = texture(TEXTURE, UV - vec2(px.x, 0.0)).a;
		float u = texture(TEXTURE, UV - vec2(0.0, px.y)).a;
		if (l <= 0.0 || u <= 0.0) {
			c.rgb = mix(c.rgb, rim_color.rgb, clamp(rim, 0.0, 1.0));
		}
	}
	COLOR = c;
}

void light() {
	float ndl = max(0.0, dot(NORMAL, LIGHT_DIRECTION));
	float k = LIGHT_COLOR.a * LIGHT_ENERGY * ndl;
	float band = floor(k * 4.0 + 0.5) / 4.0;
	LIGHT = vec4(COLOR.rgb * LIGHT_COLOR.rgb * band, 1.0);
}
