shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// A picture drawn by the game itself (gauges, GPS, mirror) shown on something inside the cab.
#include "res://shaders/sun.gdshaderinc"
uniform sampler2D picture : filter_linear, repeat_disable;
uniform vec4 part = vec4(0.0, 0.0, 1.0, 1.0);      // x, y, width, height of the piece to show
uniform float self_lit = 0.5;                      // how much it glows by itself
uniform bool mirror = false;
uniform float live = 1.0;                          // 0: no picture yet, a mirror shows sky over ground

void fragment() {
	vec2 uv = mirror ? vec2(1.0 - UV.x, UV.y) : UV;
	vec3 c = lin(texture(picture, part.xy + uv * part.zw).rgb);
	if (mirror) {
		vec3 plain = mix(haze_rgb, amb_down * 0.5, smoothstep(0.42, 0.52, UV.y));
		vec2 e = min(UV, 1.0 - UV);
		c = mix(plain, c, live) * (0.55 + 0.37 * smoothstep(0.0, 0.05, min(e.x, e.y)));
	} else {
		c *= self_lit + dot(amb_up, vec3(0.33)) * 1.3;
	}
	ALBEDO = shown(c);
}
