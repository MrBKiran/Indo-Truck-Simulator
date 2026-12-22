shader_type spatial;
render_mode ambient_light_disabled;
// One road strip. UV.x runs from the right edge (0) to the left edge (1), UV.y along the road (1 = 9 m). Tarmac photo with
// polished wheel tracks, an oil line, patches and worn paint; its edge crumbles into the same soil the terrain uses.
#include "res://shaders/sun.gdshaderinc"
#include "res://shaders/ground.gdshaderinc"
uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_far : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float w_left = 7.75;
uniform float w_right = 6.0;
uniform float paved_left = 5.25;
uniform float paved_right = 5.25;
uniform bool junction = false;           // the surface of core/junctions.gd: see the vertex data described there
uniform int mark = 0;                    // 0 none, 1 three-lane carriageway, 2 two-way road, 3 edge lines only
uniform vec3 tarmac_tint = vec3(0.135, 0.131, 0.126);   // average colour, linear
uniform float asphalt_mean = 0.11;
varying vec3 wpos;
varying float sheen;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye_d = length(seen);
	// A junction lies on the strips of its roads, a few centimetres up. It is also drawn a little nearer to the eye (same
	// place on the screen), paint nearer still, so that no strip shines through where their triangles differ.
	float nearer = junction ? min(COLOR.r > 0.9 ? 0.45 : 0.3, eye_d * 0.04) : 0.0;
	POSITION = PROJECTION_MATRIX * vec4(seen * (1.0 - nearer / max(eye_d, 0.01)), 1.0);
}

float line(float x, float half_w, float aa) {
	return 1.0 - smoothstep(half_w - aa, half_w + aa, abs(x));
}

#ifdef ONE_PASS
// (the sums of light() below are written out at the end of fragment())
#endif

void fragment() {
	float lat = mix(-w_right, w_left, UV.x);           // metres left of the centre line
	float along = UV.y * 9.0;
	int lines = mark;
	float dash_ok = 1.0;
	float half_w = 0.5 * (paved_left + paved_right);
	if (junction) {
		half_w = UV2.x;
		lines = COLOR.b > 0.98 ? (half_w > 4.4 ? 1 : 2) : 0;
		lat = lines > 0 ? UV.x : wpos.x;
		along = lines > 0 ? UV.y : wpos.z;
		float metres = length(fwidth(wpos.xz)) + 0.001;
		dash_ok = step(abs(fwidth(along)), metres * 1.45) * step(abs(fwidth(lat)), metres * 1.45);       // no dash where one piece of carriageway ends and the next begins
	}
	float far = clamp(-VERTEX.z / 160.0, 0.0, 1.0);
	vec4 n1 = texture(noise_tex, wpos.xz * 0.037);                    // by place, not by strip, so strips and junctions match
	vec4 n2 = texture(noise_tex, wpos.zx * 0.27);
	// tarmac
	vec2 auv = wpos.xz * 0.29;
	vec2 turned = vec2(wpos.x * 0.80 + wpos.z * 0.60, wpos.z * 0.80 - wpos.x * 0.60);      // a second, turned copy hides the repeats
	float a = lin(mix(texture(asphalt_far, wpos.xz * 0.41), texture(asphalt_far, turned * 0.23), 0.5).rgb).r / 0.48;      // grain
	float big = lin(texture(asphalt_far, turned * 0.031).rgb).r / 0.48;                     // stains
	float crack = lin(texture(asphalt_tex, auv).rgb).g / asphalt_mean;
	float cracked = smoothstep(0.54, 0.70, texture(noise_tex, wpos.xz * 0.0091 + 0.37).b);
	vec3 tar = tarmac_tint * mix(0.80, 1.20, n1.r) * mix(1.0, a, 0.8) * mix(1.0, big, 0.35) * mix(1.0, min(crack, 1.4), cracked);
	float lane = lines == 1 ? 3.5 : 3.3;
	float inlane = lines == 1 ? fract(lat / lane + 0.5) - 0.5 : fract(lat / lane) - 0.5;   // -0.5..0.5 across one lane
	float used = junction ? 0.0 : COLOR.r;                           // the tracks fade out before a junction
	tar *= mix(0.92, 1.0, used);
	float track = used * exp(-pow((abs(inlane) - 0.26) / 0.085, 2.0));
	tar *= 1.0 - 0.17 * track * (0.6 + 0.8 * n1.b);
	tar *= 1.0 - 0.16 * used * exp(-pow(inlane / 0.07, 2.0)) * n1.g;
	float patch_id = fract(sin(floor(along / 23.0) * 91.7 + floor(lat / lane + 0.5) * 17.3) * 4375.5);
	float in_patch = step(0.86, patch_id) * step(3.0, mod(along, 23.0)) * step(mod(along, 23.0), 5.0 + 9.0 * fract(patch_id * 17.0));
	tar *= 1.0 - 0.2 * in_patch * used;
	// paint
	float aa = max(fwidth(lat), 0.012);
	float dash = step(mod(along, 9.0), 3.0) * dash_ok;
	float p = 0.0;
	if (lines == 1) {
		p = junction ? 0.0 : max(line(lat - (paved_left - 0.25), 0.09, aa), line(lat + (paved_right - 0.25), 0.09, aa));
		p = max(p, dash * max(line(lat - 1.75, 0.08, aa), line(lat + 1.75, 0.08, aa)));
	} else if (lines == 2) {
		p = junction ? 0.0 : max(line(lat - (paved_left - 0.25), 0.08, aa), line(lat + (paved_right - 0.25), 0.08, aa));
		p = max(p, dash * line(lat, 0.08, aa));
	} else if (lines == 3) {
		p = max(line(lat - (paved_left - 0.2), 0.08, aa), line(lat + (paved_right - 0.2), 0.08, aa));
	}
	float rim = COLOR.r * 6.0 - 2.0;                                  // junction only: metres past the paved edge, 4 on paint
	if (junction) {
		float joins = COLOR.g * 6.0 - 2.0;
		if (lines > 0) {                                              // short dashes across a side road's mouth
			float mouth = step(mod(along, 2.4), 1.2) * dash_ok;
			p = max(p, line(abs(lat) - (half_w - 0.25), 0.085, aa) * mouth * step(joins, -0.35));
		}
		if (rim > 3.5) {
			p = 1.0;
			rim = -1.0;
		}
	}
	p *= smoothstep(0.18, 0.5, n2.b * 0.55 + n1.a * 0.55 + a * 0.12) * 0.85;
	tar = mix(tar, vec3(0.56, 0.55, 0.50), p);
	// edge: crisp beside painted roads, crumbling on lanes without paint
	float ragged = (junction ? UV2.y > 0.5 : mark != 0) ? 0.16 : 0.75;
	float past = (junction ? rim : max(lat - paved_left, -lat - paved_right)) + ((n2.r - 0.5) * 0.9 + (n1.g - 0.5) * 0.7) * ragged;
	float dirt = smoothstep(-0.10, 0.14, past);
	float dusty = smoothstep(-1.6, 0.2, past) * 0.45 * n2.g;
	vec3 land = ground_color(wpos.xz, 1.0, far);
	vec3 col = mix(mix(tar, land, dusty), land * (1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.5, past))), dirt);
	float puddle = wet * smoothstep(0.60, 0.72, n1.g + 0.25 * track) * (1.0 - dirt);
	col *= mix(1.0, mix(0.55, 1.0, dirt), wet) * (1.0 - 0.4 * puddle);
	ALBEDO = shown(col);
	vec2 b = (texture(asphalt_n, auv).xy - 0.5) * 1.1 * (1.0 - far) * (1.0 - puddle);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(b.x, 0.0, -b.y, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.86 - 0.12 * track, 1.0, dirt), mix(0.32, 0.05, puddle) + 0.5 * dirt, wet);
	SPECULAR = mix(0.35, 0.5, wet) * (1.0 - dirt);
	sheen = SPECULAR * 0.08;
	float graze = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 5.0);
	base_lit = col * ambient(NORMAL, INV_VIEW_MATRIX) + mix(haze_rgb, amb_up, 0.4) * graze * SPECULAR * mix(0.25, 1.5, wet * (0.5 + 0.5 * puddle));
	EMISSION = shown(base_lit);
#ifdef ONE_PASS
	vec3 lamp_l;
	vec3 lamp_c = beam((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, lamp_l);
	vec3 s = (VIEW_MATRIX * vec4(sun_to, 0.0)).xyz;
	lamp_l = (VIEW_MATRIX * vec4(lamp_l, 0.0)).xyz;
	ALBEDO = shown(soft(base_lit + (col * max(dot(NORMAL, s), 0.0) + gloss(NORMAL, s, VIEW, ROUGHNESS, sheen)) * sun_rgb + (col * max(dot(NORMAL, lamp_l), 0.0) + gloss(NORMAL, lamp_l, VIEW, ROUGHNESS, sheen)) * lamp_c));
#endif
}

#ifndef ONE_PASS
void light() {
	vec3 lit = (ALBEDO * max(dot(NORMAL, LIGHT), 0.0) + gloss(NORMAL, LIGHT, VIEW, ROUGHNESS, sheen)) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += share(lit, LIGHT_IS_DIRECTIONAL);
}
#endif
