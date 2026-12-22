shader_type spatial;
render_mode ambient_light_disabled;
// Buildings, barriers, gantries, vehicles and other built things in one draw call: COLOR.rgb is the paint, COLOR.a picks the
// surface (see the M_* numbers in core/mesh_kit.gd), and UV is in metres. Rain-streak dirt breaks up large flat walls.
#include "res://shaders/sun.gdshaderinc"
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shutter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D planks : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D sky_photo : source_color, filter_linear_mipmap, repeat_enable;     // what shiny things mirror
uniform float sky_turn = 0.0;
uniform float sky_gain = 1.0;
uniform float wet = 0.0;
uniform float night = 0.0;
varying float kind_f;
varying vec3 paint;

void vertex() {
	kind_f = COLOR.a * 15.0;
	paint = lin(COLOR.rgb);
	eye_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

vec3 mirrored(vec3 d, float rough) {
	float el = asin(clamp(d.y, -1.0, 1.0)) * 57.29578;
	vec2 uv = vec2(fract(atan(d.x, -d.z) / 6.2831853 + 0.5 + sky_turn), clamp((90.0 - el) / 98.0, 0.002, 0.998));
	vec3 up = mix(haze_rgb, lin(textureLod(sky_photo, uv, 2.0 + rough * 6.0).rgb) * sky_gain, smoothstep(0.0, 0.16, d.y));
	return mix(amb_down, up, smoothstep(-0.10 - rough * 0.3, 0.05 + rough * 0.3, d.y));
}

#ifdef ONE_PASS
vec3 one(vec3 n, vec3 l, vec3 v, vec3 c, float rough, float metal) {       // light() below, for the sun or the headlights
	return c * (1.0 - metal) * max(dot(n, l), 0.0) + gloss(n, l, v, max(rough, 0.12), 0.05) * mix(vec3(1.0), c * 14.0, metal);
}
#endif

void fragment() {
	int kind = int(kind_f + 0.5);
	vec3 c = paint;
	float rough = 0.85;
	float metal = 0.0;
	float dirt = 1.0;
	if (kind == 1) {
		c *= lin(texture(concrete, UV * 0.37).rgb) * 1.5;
	} else if (kind == 2) {
		c *= mix(vec3(0.5), lin(texture(plaster, UV * 0.28).rgb), 0.18) * 2.0;
		dirt *= 0.7;
	} else if (kind == 3) {
		c *= lin(texture(sheet, UV * 0.5).rgb) * 1.6;
		rough = 0.45;
		metal = 0.2;
	} else if (kind == 4) {
		c *= lin(texture(tiles, UV * 0.4).rgb) * 1.5;
	} else if (kind == 5) {
		c *= lin(texture(shutter, UV * 0.5).rgb) * 1.6;
		rough = 0.5;
	} else if (kind == 6) {
		c *= lin(texture(planks, UV).rgb) * 1.6;
	} else if (kind == 7) {                       // glass
		rough = 0.05;
		metal = 0.4;
		dirt = 0.0;
		EMISSION = vec3(1.0, 0.70, 0.36) * 0.35 * night * step(0.55, fract(floor(UV.x * 0.7) * 0.37 + floor(UV.y * 0.6) * 0.61));
	} else if (kind == 8) {                       // car and truck paint
		rough = 0.22;
		metal = 0.12;
		dirt = 0.45;
	} else if (kind == 9) {                       // a lit lamp
		EMISSION = paint * (0.3 + 2.0 * night);
		dirt = 0.0;
	} else if (kind == 10) {                      // retro-reflecting road sign
		rough = 0.5;
		dirt = 0.35;
		EMISSION = paint * (0.04 + 0.22 * night);
	} else if (kind == 11) {                      // chrome
		rough = 0.12;
		metal = 0.95;
		dirt = 0.3;
	} else if (kind == 12) {                      // rubber
		rough = 0.8;
		dirt = 0.6;
	} else if (kind == 13) {                      // vehicle glass: dark, never lit from inside
		rough = 0.04;
		metal = 0.3;
		dirt = 0.12;
	} else if (kind == 14) {                      // galvanised or painted steel
		rough = 0.42;
		metal = 0.45;
	}
	vec4 n = texture(noise_tex, UV * vec2(0.13, 0.06));
	c *= mix(1.0, 0.72 + 0.56 * mix(n.a, n.g, 0.5), dirt);
	c *= mix(1.0, 0.78, wet);
	ALBEDO = shown(c);
	rough = mix(rough, rough * 0.6, wet);
	ROUGHNESS = rough;
	METALLIC = metal;
	vec3 lamp = EMISSION;
	base_lit = c * (1.0 - metal) * ambient(NORMAL, INV_VIEW_MATRIX) + lamp;
	if (rough < 0.6) {
		vec3 n = normalize(NORMAL);
		vec3 f0 = mix(vec3(0.045), c, metal);
		vec3 f = f0 + (1.0 - f0) * pow(1.0 - max(dot(n, VIEW), 0.0), 5.0) * (1.0 - rough);
		base_lit += f * mirrored((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz, rough);
	}
	EMISSION = shown(base_lit);
#ifdef ONE_PASS
	vec3 lamp_l;
	vec3 lamp_c = beam((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, lamp_l);
	vec3 s = (VIEW_MATRIX * vec4(sun_to, 0.0)).xyz;
	lamp_l = (VIEW_MATRIX * vec4(lamp_l, 0.0)).xyz;
	ALBEDO = shown(soft(base_lit + one(NORMAL, s, VIEW, c, rough, metal) * sun_rgb + one(NORMAL, lamp_l, VIEW, c, rough, metal) * lamp_c));
#endif
}

#ifndef ONE_PASS
void light() {
	vec3 shine = gloss(NORMAL, LIGHT, VIEW, max(ROUGHNESS, 0.12), 0.05) * mix(vec3(1.0), ALBEDO * 14.0, METALLIC);
	vec3 lit = (ALBEDO * (1.0 - METALLIC) * max(dot(NORMAL, LIGHT), 0.0) + shine) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += share(lit, LIGHT_IS_DIRECTIONAL);
}
#endif
