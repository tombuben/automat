shader_type canvas_item;
render_mode blend_add;
// Ghost trail, step 2: adds a glow where the trail buffer says things have been moving.

uniform vec4 glow_color : source_color = vec4(0.31, 0.99, 0.0, 1.0);
// Overall glow brightness. 0 = off.
uniform float intensity : hint_range(0.0, 3.0) = 1.0;

void fragment() {
	float trail = texture(TEXTURE, UV).g;
	COLOR = vec4(glow_color.rgb * trail * intensity, 1.0);
}
