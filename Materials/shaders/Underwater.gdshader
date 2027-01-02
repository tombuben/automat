shader_type spatial;
render_mode unshaded;
// Underwater view with light shafts and bubbles, for a flat plane (QuadMesh) behind a room.
// 3D version of a canvas_item shader: it uses the plane's UV instead of the screen position.

uniform float time_speed : hint_range(0.0, 3.0) = 1.0;
uniform bool flip_y = false; // Turns the picture upside down
// Width / height of the plane. Keep it the same as the mesh size so the picture isn't stretched.
uniform float aspect_ratio : hint_range(0.1, 10.0) = 1.0;

uniform vec4 sea_color_dark : source_color = vec4(0.04, 0.32, 0.55, 1.0);
uniform vec4 sea_color_light : source_color = vec4(0.06, 0.47, 0.60, 1.0);
uniform vec4 refraction_color : source_color = vec4(0.96, 0.98, 0.86, 1.0);
uniform vec4 light_shaft_color : source_color = vec4(0.88, 0.90, 0.78, 1.0);

// The 2D version used the size of one screen pixel here
const float EPS = 1.0 / 1920.0;

struct RaymarchResult {
	vec3 hit_pos;
	float hit_t;
	float dist;
};

// 3D shaders work in linear colours, 2D ones in sRGB. The maths below was made for sRGB,
// so the colours are converted there and back to keep the original look.
vec3 to_srgb(vec3 c) {
	return mix(1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float hash(vec2 p) {
	return 0.5 * (sin(dot(p, vec2(271.319, 413.975)) + 1217.13 * p.x * p.y)) + 0.5;
}

float noise(vec2 p) {
	vec2 w = fract(p);
	w = w * w * (3.0 - 2.0 * w);
	p = floor(p);
	return mix(mix(hash(p + vec2(0.0, 0.0)), hash(p + vec2(1.0, 0.0)), w.x),
	           mix(hash(p + vec2(0.0, 1.0)), hash(p + vec2(1.0, 1.0)), w.x), w.y);
}

float map_octave(vec2 uv) {
	uv = (uv + noise(uv)) / 2.5;
	uv = vec2(uv.x * 0.6 - uv.y * 0.8, uv.x * 0.8 + uv.y * 0.6);
	vec2 uvsin = 1.0 - abs(sin(uv));
	vec2 uvcos = abs(cos(uv));
	uv = mix(uvsin, uvcos, uvsin);
	return 1.0 - pow(max(uv.x * uv.y, 0.0), 0.65);
}

float map(vec3 p, float time) {
	vec2 uv = p.xz + time / 2.0;
	float amp = 0.6;
	float freq = 2.0;
	float val = 0.0;
	for (int i = 0; i < 3; ++i) {
		val += map_octave(uv) * amp;
		amp *= 0.3;
		uv *= freq;
	}
	uv = p.xz - 1000.0 - time / 2.0;
	amp = 0.6;
	for (int i = 0; i < 3; ++i) {
		val += map_octave(uv) * amp;
		amp *= 0.3;
		uv *= freq;
	}
	return val + 3.0 - p.y;
}

vec3 get_wave_normal(vec3 p, float time) {
	vec3 px = p + vec3(EPS, 0.0, 0.0);
	vec3 pz = p + vec3(0.0, 0.0, EPS);
	return normalize(vec3(map(px, time), EPS, map(pz, time)));
}

RaymarchResult raymarch(vec3 ro, vec3 rd, float time) {
	RaymarchResult result;
	float l = 0.0;
	float r = 26.0;
	float dist = 1000000.0;
	for (int i = 0; i < 16; ++i) {
		float mid = (r + l) / 2.0;
		float mapmid = map(ro + rd * mid, time);
		dist = min(dist, abs(mapmid));
		if (mapmid > 0.0) {
			l = mid;
		} else {
			r = mid;
		}
		if (r - l < EPS) {
			break;
		}
	}
	result.hit_pos = ro + rd * l;
	result.hit_t = l;
	result.dist = dist;
	return result;
}

float fbm(vec2 n) {
	float total = 0.0;
	float amplitude = 1.0;
	for (int i = 0; i < 5; i++) {
		total += noise(n) * amplitude;
		n += n;
		amplitude *= 0.4;
	}
	return total;
}

float light_shafts(vec2 st, float time) {
	float angle = -0.2;
	vec2 _st = st;
	float t = time / 16.0;
	st = vec2(st.x * cos(angle) - st.y * sin(angle),
	          st.x * sin(angle) + st.y * cos(angle));
	float val = fbm(vec2(st.x * 2.0 + 200.0 + t, st.y / 4.0));
	val += fbm(vec2(st.x * 2.0 + 200.0 - t, st.y / 4.0));
	val = val / 3.0;
	float mask = pow(clamp(1.0 - abs(_st.y - 0.15), 0.0, 1.0) * 0.49 + 0.5, 2.0);
	mask *= clamp(1.0 - abs(_st.x + 0.2), 0.0, 1.0) * 0.49 + 0.5;
	return pow(val * mask, 2.0);
}

vec2 bubble(vec2 uv, float scale, float time) {
	if (uv.y > 0.2) {
		return vec2(0.0);
	}
	float t = time / 4.0;
	vec2 st = uv * scale;
	vec2 _st = floor(st);
	vec2 bias = vec2(0.0, 4.0 * sin(_st.x * 128.0 + t));
	float mask = smoothstep(0.1, 0.2, -cos(_st.x * 128.0 + t));
	st += bias;
	vec2 _st_ = floor(st);
	st = fract(st);
	float size = noise(_st_) * 0.07 + 0.01;
	vec2 pos = vec2(noise(vec2(t, _st_.y * 64.1)) * 0.8 + 0.1, 0.5);
	if (length(st - pos) < size) {
		return (st + pos) * vec2(0.1, 0.2) * mask;
	}
	return vec2(0.0);
}

void fragment() {
	float time = TIME * time_speed;
	vec3 dark = to_srgb(sea_color_dark.rgb);
	vec3 light = to_srgb(sea_color_light.rgb);

	vec3 ro = vec3(0.0, 0.0, 2.0);
	vec3 light_pos = vec3(8.0, 3.0, -3.0);

	// -1 to 1 across the plane, up is positive (UV.y goes down)
	vec2 uv = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	uv.x *= aspect_ratio;
	if (flip_y) {
		uv.y *= -1.0;
	}
	uv *= vec2(0.45, 0.5);
	uv += bubble(uv, 12.0, time) + bubble(uv, 24.0, time);

	vec3 rd = normalize(vec3(uv, -1.0));
	RaymarchResult result = raymarch(ro, rd, time);
	vec3 wave_normal = get_wave_normal(result.hit_pos, time);

	float diffuse = dot(wave_normal, rd) * 0.5 + 0.5;
	vec3 color = mix(dark, light, diffuse);
	color += pow(diffuse, 12.0);

	vec3 ref = normalize(refract(result.hit_pos - light_pos, wave_normal, 0.05));
	float refraction = clamp(dot(ref, rd), 0.0, 1.0);
	color += to_srgb(refraction_color.rgb) * 0.6 * pow(refraction, 1.5);

	vec3 col = mix(color, dark, pow(min(result.dist, 1.0), 0.2));
	col += to_srgb(light_shaft_color.rgb) * light_shafts(uv, time);
	col = (col * col + sin(col)) / vec3(1.8, 1.8, 1.9);

	// Darker towards the edges of the plane
	vec2 q = clamp(UV, 0.0, 1.0);
	col *= 0.7 + 0.3 * pow(16.0 * q.x * q.y * (1.0 - q.x) * (1.0 - q.y), 0.2);

	ALBEDO = to_linear(clamp(col, 0.0, 1.0));
}
