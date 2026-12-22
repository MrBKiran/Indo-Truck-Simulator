shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// The inside of the cab. It rides on the camera, so the sun cannot be shadowed by the scene: instead each point asks
// whether the line towards the sun passes through the windscreen or the driver's window (all in camera space, metres).
#include "res://shaders/sun.gdshaderinc"
global uniform vec3 sun_to;                // towards the sun, world space
global uniform vec3 sun_rgb;               // its light, linear
uniform sampler2D leather : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;
varying vec3 p;
varying vec3 cn;
varying vec3 paint;
varying float kind_f;

void vertex() {
	p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cn = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	paint = lin(COLOR.rgb);
	kind_f = COLOR.a * 15.0;
}

float gate(float a, float lo, float hi) {
	return smoothstep(lo - 0.02, lo + 0.02, a) * (1.0 - smoothstep(hi - 0.02, hi + 0.02, a));
}

void fragment() {
	int kind = int(kind_f + 0.5);
	vec3 n = normalize(cn);
	vec3 c = paint;
	float shine = 0.05;
	if (kind == 6) {                               // leather
		c *= 0.55 + 0.45 * clamp(lin(texture(leather, UV * 3.0).rgb).g / 0.10, 0.0, 2.0);
		shine = 0.10;
	} else if (kind == 2) {                        // cloth
		c *= 0.80 + 0.4 * texture(noise_tex, UV * 7.0).g;
		shine = 0.0;
	} else if (kind == 15) {                       // moulded plastic, finely grained
		c *= 0.86 + 0.28 * texture(noise_tex, UV * 9.0).r;
	}
	vec3 s = (VIEW_MATRIX * vec4(sun_to, 0.0)).xyz;
	float open = 0.0;
	if (s.z < -0.02) {
		vec3 h = p + s * ((-1.16 - p.z) / s.z);
		open = gate(h.x, -1.75, 0.60) * gate(h.y, -0.40, 0.46);
	}
	if (s.x > 0.02) {
		vec3 h = p + s * ((0.70 - p.x) / s.x);
		open = max(open, gate(h.z, -1.02, 0.20) * gate(h.y, -0.33, 0.46));
	}
	// Daylight comes in through the glass in front and at the side; what faces the driver only gets what bounces about.
	float front = clamp(dot(n, vec3(0.10, 0.52, -0.85)) * 0.5 + 0.5, 0.0, 1.0);
	float side = max(n.x * -0.35, 0.0) * smoothstep(-1.6, 0.6, p.x);
	float deep = smoothstep(-0.95, -0.30, p.y);
	vec3 amb = amb_up * (0.42 + 1.05 * front * front + side) * mix(0.35, 1.0, deep) + amb_down * (0.35 + 1.1 * max(-n.y, 0.0));
	vec3 sunlit = sun_rgb * open;
	vec3 lit = c * (amb + sunlit * max(dot(n, s), 0.0));
	vec3 v = normalize(-p);
	vec3 r = reflect(-v, n);
	vec3 seen = mix(amb_down * 0.35, haze_rgb * 0.9, smoothstep(-0.1, 0.35, r.y)) * smoothstep(0.35, -0.65, r.z);
	float fres = pow(1.0 - max(dot(n, v), 0.0), 4.0);
	if (kind == 11) {
		lit = c * (seen + amb * 0.4) + gloss(n, s, v, 0.25, 0.4) * sunlit;
	} else if (kind == 9) {
		lit = c * (0.35 + 0.5 * night);
	} else {
		lit += seen * (shine + fres * shine * 4.0) + gloss(n, s, v, 0.45, shine) * sunlit;
	}
	lit += c * vec3(1.0, 0.62, 0.34) * night * 0.05 * smoothstep(0.75, 0.15, distance(p, vec3(0.0, -0.32, -0.72)));   // glow of the dials
	ALBEDO = shown(soft(lit));
}
