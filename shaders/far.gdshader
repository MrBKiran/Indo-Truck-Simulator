shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
// Distant trees: one upright picture each (textures/far_trees.png, sixteen species) that turns to the camera. Closer than
// near_r the picture collapses, because plant.gdshader draws the real tree there. INSTANCE_CUSTOM.x picks the species.
#include "res://shaders/sun.gdshaderinc"
uniform sampler2D pictures : source_color, filter_linear_mipmap, repeat_disable;
uniform float near_r = 90.0;
uniform float leaf_gain = 1.7;           // as in plant.gdshader
uniform vec2 eye = vec2(0.0);              // the main camera's x, z, as in plant.gdshader
varying vec3 tone;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec2 to_cam = CAMERA_POSITION_WORLD.xz - foot.xz;
	float d = length(to_cam);
	vec3 f = vec3(to_cam.x, 0.0, to_cam.y) / max(d, 0.01);
	vec3 r = vec3(f.z, 0.0, -f.x);
	float s = length(MODEL_MATRIX[1].xyz);
	vec3 w = foot + r * VERTEX.x * s + vec3(0.0, VERTEX.y * s, 0.0);
	if (distance(foot.xz, eye) <= near_r) {
		w = foot;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	vec3 n = normalize(r * (UV.x - 0.5) * 1.3 + vec3(0.0, 0.75 - 0.5 * UV.y, 0.0) + f * 0.55);
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(n, 0.0)).xyz);
	float id = INSTANCE_CUSTOM.x;
	UV = (UV * 0.98 + 0.01 + vec2(mod(id, 4.0), floor(id / 4.0 + 0.01))) * 0.25;
	tone = COLOR.rgb;
	eye_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

#ifdef ONE_PASS
vec3 one(vec3 n, vec3 l, vec3 v, float leaf) {       // light() below, for the sun or the headlights
	float through = leaf * 0.45 * max(dot(-v, l) * 0.5 + 0.5, 0.0);
	return max((dot(n, l) + 0.3) / 1.3, 0.0) + through * vec3(1.05, 1.0, 0.55);
}
#endif

void fragment() {
	vec4 t = texture(pictures, UV);
	if (t.a < 0.35) {
		discard;
	}
	ALBEDO = t.rgb * tone * leaf_gain;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 1.0;
	base_lit = lin(ALBEDO) * ambient(NORMAL, INV_VIEW_MATRIX);
	EMISSION = shown(base_lit);
#ifdef ONE_PASS
	vec3 lamp_l;
	vec3 lamp_c = beam((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, lamp_l);
	vec3 s = (VIEW_MATRIX * vec4(sun_to, 0.0)).xyz;
	lamp_l = (VIEW_MATRIX * vec4(lamp_l, 0.0)).xyz;
	ALBEDO = shown(soft(base_lit + lin(ALBEDO) * (one(NORMAL, s, VIEW, 1.0) * sun_rgb + one(NORMAL, lamp_l, VIEW, 1.0) * lamp_c)));
#endif
}

#ifndef ONE_PASS
void light() {
	// leaves pass some light through, so a crown against the sun glows a little instead of going black
	float d = dot(NORMAL, LIGHT);
	float through = 1.0 * 0.45 * max(dot(-VIEW, LIGHT) * 0.5 + 0.5, 0.0);
	vec3 lit = ALBEDO * (max((d + 0.3) / 1.3, 0.0) + through * vec3(1.05, 1.0, 0.55)) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += share(lit, LIGHT_IS_DIRECTIONAL);
}
#endif
