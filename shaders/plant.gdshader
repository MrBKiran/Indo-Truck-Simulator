shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
// Nearby trees, bushes and grass: leaf cards cut out of textures/foliage.png and a bark-textured trunk in one mesh.
// COLOR.rgb is baked shade, COLOR.a is 0 on bark and 1 on leaves. UV2.x is how much the vertex sways.
// A plant whose foot is further than near_r from the camera collapses to nothing: far.gdshader draws it from there on.
#include "res://shaders/sun.gdshaderinc"
uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform float near_r = 90.0;
uniform float leaf_gain = 1.7;
uniform float bark_gain = 0.42;
uniform float wind = 0.06;
uniform vec2 eye = vec2(0.0);              // the main camera's x, z; in the shadow pass the built-in camera is the sun's
varying float is_leaf;
varying vec3 tone;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float d = distance(foot.xz, eye);
	is_leaf = COLOR.a;
	tone = COLOR.rgb;
	float s = sin(TIME * 1.7 + foot.x * 0.6 + VERTEX.y * 0.8) + 0.5 * sin(TIME * 3.9 + foot.z + VERTEX.x);
	VERTEX.xz += vec2(s, s * 0.6) * UV2.x * wind;
	if (d > near_r) {
		VERTEX = vec3(0.0);
	}
	eye_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

#ifdef ONE_PASS
vec3 one(vec3 n, vec3 l, vec3 v, float leaf) {       // light() below, for the sun or the headlights
	float through = leaf * 0.45 * max(dot(-v, l) * 0.5 + 0.5, 0.0);
	return max((dot(n, l) + 0.3) / 1.3, 0.0) + through * vec3(1.05, 1.0, 0.55);
}
#endif

void fragment() {
	if (is_leaf < 0.5) {
		ALBEDO = texture(bark, UV).rgb * tone * bark_gain;
	} else {
		vec4 t = texture(leaves, UV);
		// smaller mip levels lose coverage, so the cut-off drops with distance
		float cut = mix(0.5, 0.22, clamp(-VERTEX.z / 70.0, 0.0, 1.0));
		if (t.a < cut) {
			discard;
		}
		ALBEDO = t.rgb * tone * leaf_gain;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                 // the stored normals point out of the crown on both sides of a card
	}
	ROUGHNESS = 1.0;
	base_lit = lin(ALBEDO) * ambient(NORMAL, INV_VIEW_MATRIX);
	EMISSION = shown(base_lit);
#ifdef ONE_PASS
	vec3 lamp_l;
	vec3 lamp_c = beam((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, lamp_l);
	vec3 s = (VIEW_MATRIX * vec4(sun_to, 0.0)).xyz;
	lamp_l = (VIEW_MATRIX * vec4(lamp_l, 0.0)).xyz;
	ALBEDO = shown(soft(base_lit + lin(ALBEDO) * (one(NORMAL, s, VIEW, is_leaf) * sun_rgb + one(NORMAL, lamp_l, VIEW, is_leaf) * lamp_c)));
#endif
}

#ifndef ONE_PASS
void light() {
	// leaves pass some light through, so a crown against the sun glows a little instead of going black
	float d = dot(NORMAL, LIGHT);
	float through = is_leaf * 0.45 * max(dot(-VIEW, LIGHT) * 0.5 + 0.5, 0.0);
	vec3 lit = ALBEDO * (max((d + 0.3) / 1.3, 0.0) + through * vec3(1.05, 1.0, 0.55)) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += share(lit, LIGHT_IS_DIRECTIONAL);
}
#endif
