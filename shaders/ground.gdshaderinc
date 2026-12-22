// The land beside the road: one soil photo and one ground-cover photo, mixed by slow noise, with farm plots further out.
// Shared by the terrain (ground.gdshader) and the dirt edge of the road (road.gdshader), so the two meet without a seam.
// Everything is placed by world position in metres. core/look.gd sets the uniforms from data/regions.json.

uniform sampler2D soil_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cover_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 soil_tint = vec3(0.3);       // the average colour wanted, linear
uniform vec3 cover_tint = vec3(0.3);
uniform vec3 soil_mean = vec3(0.3);       // the photo's own average
uniform vec3 cover_mean = vec3(0.3);
uniform float cover_amount = 0.5;
uniform float field_amount = 0.7;
uniform float wet = 0.0;
uniform vec3 crop_a = vec3(0.4);
uniform vec3 crop_b = vec3(0.4);
uniform vec3 crop_c = vec3(0.4);
uniform vec3 crop_d = vec3(0.4);

// The photo gives the light and dark (and a little of its own hue), the region gives the colour.
vec3 painted(vec3 photo, vec3 mean_c, vec3 want) {
	const vec3 w = vec3(0.30, 0.55, 0.15);
	float l = dot(photo, w) / dot(mean_c, w);
	return want * mix(vec3(l), min(photo / max(mean_c, vec3(0.03)), vec3(2.5)), 0.22);
}

// p: world x, z. verge: 1 beside the road (bare trodden soil), 0 in open land. far: 0 near the camera, 1 far away.
vec3 ground_color(vec2 p, float verge, float far) {
	vec4 broad = texture(noise_tex, p * 0.0043);
	vec4 mid = texture(noise_tex, p * 0.031);
	vec3 fine = lin(texture(soil_tex, p * 0.37).rgb);
	vec3 big = lin(texture(soil_tex, p.yx * 0.043).rgb);       // the same photo much larger hides the repeats
	float grain = clamp((fine.g + 0.02) / (big.g + 0.02), 0.6, 1.5);
	vec3 soil = painted(mix(fine, big, 0.35 + 0.35 * far), soil_mean, soil_tint);
	vec3 cover = painted(lin(texture(cover_tex, p * 0.31).rgb), cover_mean, cover_tint);
	cover *= 0.72 + 0.56 * mid.g;
	float lum = dot(cover, vec3(0.35, 0.5, 0.15));
	float want = cover_amount + (broad.r - 0.5) * 1.1 + (mid.r - 0.5) * 0.9 + (lum - 0.25) * 0.5 - verge * 0.42;
	vec3 col = mix(soil, cover, smoothstep(0.38, 0.62, want));
	// Farm plots: a turned grid; every plot has its own crop, ploughing lines and a grassy bund round it.
	float f = field_amount * smoothstep(0.45, 0.0, verge);
	if (f > 0.05) {
		vec2 q = vec2(p.x * 0.94 + p.y * 0.342, p.y * 0.94 - p.x * 0.342);
		q += (broad.gb - 0.5) * 26.0;
		vec2 size = vec2(58.0, 34.0);
		vec2 id = floor(q / size);
		vec2 in_plot = abs(fract(q / size) - 0.5) * size;
		float h = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
		vec3 crop = h < 0.3 ? crop_a : (h < 0.55 ? crop_b : (h < 0.8 ? crop_c : crop_d));
		float rows = 0.5 + 0.5 * sin((h < 0.5 ? q.y : q.x) * 6.283 / 0.9);
		crop *= mix(0.78 + 0.34 * rows, 0.95, smoothstep(0.15, 0.5, far));
		crop *= (0.62 + 0.76 * mix(mid.b, broad.g, 0.4)) * mix(1.0, grain, 0.5);
		float bund = smoothstep(0.7, 1.9, min(size.x * 0.5 - in_plot.x, size.y * 0.5 - in_plot.y));
		float used = step(1.0 - f, fract(h * 7.31) + 0.02);
		col = mix(col, mix(cover * 0.8, crop, bund), used * smoothstep(0.4, 0.9, f * 1.6));
	}
	col = mix(vec3(dot(col, vec3(0.30, 0.55, 0.15))), col, 0.84);     // dust in the air and on the ground greys real colours
	return col * 0.86 * mix(1.0, 0.62, wet);
}
