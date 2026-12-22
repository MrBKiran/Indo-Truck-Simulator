shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// The hills on the horizon (core/horizon.gd). They stand nearer than they pretend to be, so distance fog cannot tell how far
// they are: "veil" says how much of them mist or rain hides, 1 = all.
global uniform vec3 haze_rgb;
uniform vec3 tint = vec3(1.0);
uniform float veil : hint_range(0.0, 1.0) = 0.0;

vec3 lin(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

void fragment() {
	vec3 c = mix(lin(COLOR.rgb) * tint, haze_rgb, veil);
	ALBEDO = max(1.055 * pow(clamp(c, 0.0, 1.0), vec3(0.4166667)) - 0.055, 0.0);
}
