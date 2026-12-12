shader_type canvas_item;
// ALIVE stage 4 (scripts/ambience.gd): trees sway. On every tree chunk of
// trees.gd: the top edge of each tree sprite (and of its shadow, drawn from
// the same tile) moves sideways by a whole number of pixels while the bottom
// edge stays put, so the trunk base never moves and the nearest-filtered rows
// in between shift in whole pixels too (no blur, the pixel look stays). Each
// tree has its own phase from its tile. `t` is the ambience's own time
// (advanced by the script: it stops while paused, follows the game speed and
// freezes with grid_view.animate = false); `amp` grows a little in the breeze.
// Numbers in data/ambience.json ("sway").
uniform float t = 0.0;
uniform float period = 4.4;  // seconds for one sway
uniform float amp = 1.0;     // pixels at the top, either way

void vertex() {
	if (UV.y < 0.5) {
		// The sprite's top-left corner: this vertex minus its place in the texture.
		vec2 origin = VERTEX - UV / TEXTURE_PIXEL_SIZE;
		// Shadows sit (1, 2) px off the tree and a hop lifts it 2 px: +4 keeps both on its tile.
		vec2 tile = floor((origin + vec2(4.0)) / 16.0);
		float phase = fract(sin(dot(tile, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831853;
		VERTEX.x += round(amp * sin(6.2831853 * t / period + phase));
	}
}
