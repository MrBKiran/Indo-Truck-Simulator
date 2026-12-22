shader_type spatial;
render_mode ambient_light_disabled;
// One flat colour (posts and sign backs) for the browser version; elsewhere core/road_mat.gd uses the engine's own material.
#include "res://shaders/sun.gdshaderinc"
uniform vec3 paint : source_color = vec3(0.8);

void fragment() {
	ALBEDO = paint;
	base_lit = lin(paint) * ambient(NORMAL, INV_VIEW_MATRIX);
#ifdef ONE_PASS
	vec3 lamp_l;
	vec3 lamp_c = beam((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, lamp_l);
	vec3 s = (VIEW_MATRIX * vec4(sun_to, 0.0)).xyz;
	lamp_l = (VIEW_MATRIX * vec4(lamp_l, 0.0)).xyz;
	ALBEDO = shown(soft(base_lit + lin(paint) * (max(dot(NORMAL, s), 0.0) * sun_rgb + max(dot(NORMAL, lamp_l), 0.0) * lamp_c)));
#endif
}
