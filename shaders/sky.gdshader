shader_type sky;
// A photographed sky, or a blend of two (clear, overcast, dusk, night), turned so that the photo's sun stands where the game's
// sun is. The strip at the horizon melts into the haze colour, so the land and the sky meet softly.
uniform sampler2D photo_a : source_color, filter_linear, repeat_enable;
uniform sampler2D photo_b : source_color, filter_linear, repeat_enable;
uniform float blend = 0.0;
uniform float turn_a = 0.0;               // 0..1 of a full circle
uniform float turn_b = 0.0;
uniform vec3 gain_a = vec3(1.0);
uniform vec3 gain_b = vec3(1.0);
uniform vec3 haze = vec3(0.8);
uniform float haze_top = 0.16;

vec3 lin(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 photo(sampler2D t, vec3 d, float turn, vec3 gain) {
	float el = asin(clamp(d.y, -1.0, 1.0)) * 57.29578;
	vec2 uv = vec2(fract(atan(d.x, -d.z) / 6.2831853 + 0.5 + turn), clamp((90.0 - el) / 98.0, 0.002, 0.998));
	return lin(textureLod(t, uv, 0.0).rgb) * gain;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 c = photo(photo_a, d, turn_a, gain_a);
	if (blend > 0.004) {
		c = mix(c, photo(photo_b, d, turn_b, gain_b), blend);
	}
	c = mix(haze, c, smoothstep(0.0, haze_top, d.y));
	COLOR = max(1.055 * pow(clamp(c, 0.0, 1.0), vec3(0.4166667)) - 0.055, 0.0);   // this renderer decodes sky colours as display colours
}
