shader_type spatial;
render_mode ambient_light_disabled;
// The terrain. COLOR.r is how close the point is to a road (1 beside it), COLOR.g darkens steep cuts.
#include "res://shaders/sun.gdshaderinc"
#include "res://shaders/ground.gdshaderinc"
uniform sampler2D relief_tex : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

#ifdef ONE_PASS
// (the sums of light() below are written out at the end of fragment())
#endif

void fragment() {
	float far = clamp(-VERTEX.z / 160.0, 0.0, 1.0);
	vec3 col = ground_color(wpos.xz, COLOR.r, far) * COLOR.g;
	ALBEDO = shown(col);
	vec2 b = (texture(relief_tex, wpos.xz * 0.37).xy - 0.5) * 1.5 * (1.0 - far);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(b.x, 0.0, -b.y, 0.0)).xyz);
	ROUGHNESS = 1.0;
	base_lit = col * ambient(NORMAL, INV_VIEW_MATRIX);
	EMISSION = shown(base_lit);
#ifdef ONE_PASS
	vec3 lamp_l;
	vec3 lamp_c = beam((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, lamp_l);
	vec3 s = (VIEW_MATRIX * vec4(sun_to, 0.0)).xyz;
	lamp_l = (VIEW_MATRIX * vec4(lamp_l, 0.0)).xyz;
	ALBEDO = shown(soft(base_lit + col * (max(dot(NORMAL, s), 0.0) * sun_rgb + max(dot(NORMAL, lamp_l), 0.0) * lamp_c)));
#endif
}

#ifndef ONE_PASS
void light() {
	vec3 lit = ALBEDO * max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += share(lit, LIGHT_IS_DIRECTIONAL);
}
#endif
