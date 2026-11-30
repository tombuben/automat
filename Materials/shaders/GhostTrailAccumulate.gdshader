shader_type canvas_item;
render_mode blend_disabled;
// Ghost trail, step 1: remembers where the image has been changing.
// Runs in a small buffer that is never cleared, so the screen texture is last frame's result.
// Stores red = this frame's brightness, green = trail strength (fades each frame).
// Idea from "Ghost Trail Compositor Effect" by ProfesorShader (godotshaders.com, CC0),
// rebuilt for the Compatibility renderer: brightness changes stand in for motion vectors.

uniform sampler2D scene_tex : filter_linear;
uniform sampler2D history : hint_screen_texture, filter_linear;
// How strongly a change in brightness counts as movement.
uniform float gain = 6.0;
// How much of the trail is kept each frame. Set by code from the trail length.
uniform float decay = 0.9;

void fragment() {
	vec3 now = texture(scene_tex, UV).rgb;
	float brightness = dot(now, vec3(0.299, 0.587, 0.114));
	vec4 before = texture(history, SCREEN_UV);
	float movement = clamp(abs(brightness - before.r) * gain, 0.0, 1.0);
	float trail = max(movement, before.g * decay);
	COLOR = vec4(brightness, trail, 0.0, 1.0);
}
