// Wind trails: thin ribbons that draw in, fly with the wind on a wavy path
// (sometimes with a curl) and draw out again. All motion happens here, so it
// costs no script time and works on the Compatibility renderer.
// Settings live on the WindTrails node (wind_trails.gd); it fills these in.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 0.75);
uniform vec3 area_size = vec3(20.0, 4.0, 1.0);
uniform vec2 wind_direction = vec2(1.0, 0.08);
uniform float speed = 3.0;
uniform float speed_random = 0.3;
uniform float travel_time = 2.5;
uniform float trail_length = 2.0;
uniform float gap = 2.0;
uniform float width = 0.07;
uniform float width_random = 0.4;
uniform float edge_softness = 0.6;
uniform float fade = 0.15;
uniform float wave_height = 0.2;
uniform float wave_length = 4.0;
uniform float loop_chance = 0.35;
uniform float loop_radius = 0.3;
uniform float loop_duration = 0.6;

varying float v_alpha;
varying float v_side;

float hash(float n) {
	return fract(sin(n * 12.9898 + 78.233) * 43758.5453);
}

// Where a trail's head is, s seconds after it started (relative to its start).
vec2 path_at(float s, float spd, vec2 dir, vec2 perp, float phase, float wave_h,
		float has_loop, float loop_start) {
	float d = spd * s;
	vec2 p = dir * d + perp * wave_h * sin(6.2831853 * d / max(wave_length, 0.001) + phase);
	// A curl: swing up, back against the wind and down again.
	float k = smoothstep(loop_start, loop_start + max(loop_duration, 0.001), s);
	float a = 6.2831853 * k;
	p += (dir * sin(a) + perp * (1.0 - cos(a))) * loop_radius * has_loop;
	return p;
}

void vertex() {
	float t = UV.x;                  // 0 = head, 1 = tail
	float side = UV.y * 2.0 - 1.0;   // -1 / 1 across the ribbon
	float seed = UV2.x;              // trail number

	vec2 dir = normalize(wind_direction + vec2(0.00001, 0.0));
	vec2 perp = vec2(-dir.y, dir.x);
	if (perp.y < 0.0) perp = -perp;  // curls and waves start upwards

	float spd = max(speed * (1.0 + speed_random * (hash(seed + 1.3) * 2.0 - 1.0)), 0.001);
	float trail_time = trail_length / spd;
	float active = travel_time + trail_time;
	float period = active + gap * (0.5 + hash(seed + 2.7));
	float clock = TIME + hash(seed) * period;
	float cycle = floor(clock / period);
	float age = clock - cycle * period;

	// New random start, wave and curl every time the trail comes back.
	float rs = seed * 17.17 + cycle * 3.731;
	vec3 start = (vec3(hash(rs + 0.1), hash(rs + 0.2), hash(rs + 0.3)) - 0.5) * area_size;
	float phase = hash(rs + 0.4) * 6.2831853;
	float wave_h = wave_height * (0.5 + hash(rs + 0.5));
	float has_loop = step(hash(rs + 0.6), loop_chance);
	float loop_start = hash(rs + 0.7) * max(travel_time - loop_duration, 0.0);
	float w = width * (1.0 + width_random * (hash(rs + 0.8) * 2.0 - 1.0));

	// Spread the ribbon over the part that is visible right now:
	// it grows out of the start point and shrinks into the end point.
	float s_head = clamp(age, 0.0, travel_time);
	float s_tail = clamp(age - trail_time, 0.0, travel_time);
	float s = mix(s_head, s_tail, t);

	vec2 p = path_at(s, spd, dir, perp, phase, wave_h, has_loop, loop_start);
	vec2 tangent = path_at(s + 0.01, spd, dir, perp, phase, wave_h, has_loop, loop_start)
			- path_at(s - 0.01, spd, dir, perp, phase, wave_h, has_loop, loop_start);
	tangent = length(tangent) > 0.00001 ? normalize(tangent) : dir;
	vec2 normal = vec2(-tangent.y, tangent.x);

	float taper = sin(3.14159265 * t);  // pointed at both ends
	p += normal * side * w * 0.5 * taper;

	VERTEX = start + vec3(p, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);

	float life = age / active;
	v_alpha = smoothstep(0.0, max(fade, 0.001), life) * (1.0 - smoothstep(1.0 - max(fade, 0.001), 1.0, life)) * step(age, active);
	v_side = side;
}

void fragment() {
	float edge = 1.0 - smoothstep(1.0 - max(edge_softness, 0.001), 1.0, abs(v_side));
	ALBEDO = color.rgb;
	ALPHA = color.a * v_alpha * edge;
}
