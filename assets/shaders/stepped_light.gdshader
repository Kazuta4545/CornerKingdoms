shader_type canvas_item;
// Dusk B-lights (K15): the stepped 4-band light() the Full and Simple Lights
// levels put on the world CanvasItems (scripts/night_lights.gd). Every real
// PointLight2D's contribution is quantised to four brightness bands so the
// light stays pixel art (the probe's STEP_SHADER, PROGRESS-DUSK.md K15).
// With no light in range light() is never called: the item draws exactly as
// without this material.
void light() {
	float ndl = max(0.0, dot(NORMAL, LIGHT_DIRECTION));
	float k = LIGHT_COLOR.a * LIGHT_ENERGY * ndl;
	float band = floor(k * 4.0 + 0.5) / 4.0;
	LIGHT = vec4(COLOR.rgb * LIGHT_COLOR.rgb * band, 1.0);
}
