// Light for all the game's own surfaces: ambient from the sky above and the soil below, and the sun.
// Why it is done here: with shadows on, the Compatibility renderer draws the sun in a second pass and adds the result to the
// screen AFTER both were converted for display. Adding converted colours is wrong (greys come out a third too bright and
// strong colours turn neon). share() works out what the second pass must hand over so that the sum on screen is right, and
// rolls bright colours off softly on the way. core/sky_rig.gd sets the global values.
global uniform vec3 amb_up;
global uniform vec3 amb_down;
global uniform vec3 haze_rgb;
global uniform vec4 haze_d;               // begin, end, curve, 1 when the sun is drawn in its own pass
varying float eye_d;                      // distance to the camera: set it in vertex()
varying vec3 base_lit;                    // everything but the lights: set it in fragment(), then EMISSION = shown(base_lit),
                                          // because this renderer decodes EMISSION as a display colour

// This renderer hands textures and vertex colours over as display values and decodes ALBEDO and EMISSION itself. The game's
// shaders do their sums in linear light: lin() on the way in, shown() on the way out.
vec3 lin(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec3 ambient(vec3 n, mat4 inv_view) {
	return mix(amb_down, amb_up, (inv_view * vec4(n, 0.0)).y * 0.5 + 0.5);
}

vec3 soft(vec3 c) {
	return mix(c, 0.62 + 0.38 * (1.0 - exp(-(c - 0.62) / 0.38)), step(0.62, c));
}

vec3 shown(vec3 c) {
	return max(1.055 * pow(clamp(c, 0.0, 1.0), vec3(0.4166667)) - 0.055, 0.0);
}

vec3 share(vec3 lit, bool sun) {
	if (!sun || haze_d.w < 0.5) {
		return lit;
	}
	float f = min(pow(smoothstep(haze_d.x, haze_d.y, eye_d), haze_d.z), 0.985);
	vec3 total = shown(mix(soft(base_lit + lit), haze_rgb, f)) - shown(mix(base_lit, haze_rgb, f));
	return pow((max(total, 0.0) + 0.055) / 1.055, vec3(2.4)) / (1.0 - f);
}

vec3 gloss(vec3 n, vec3 l, vec3 v, float rough, float strength) {
	vec3 h = normalize(l + v);
	float p = 2.0 / max(rough * rough * rough * rough, 0.0004);
	return vec3(strength * (p + 2.0) * 0.125 * pow(max(dot(n, h), 0.0), p) * max(dot(n, l), 0.0));
}

#ifdef ONE_PASS
// The browser version. Chrome on Windows needs 7 to 16 seconds to translate each surface that uses the engine's own lights
// (measured on an Intel HD 520) and crashed on the way, but under a second for an unlit one. So there the surfaces are unlit
// and add up the sun and the headlights themselves, without shadows. core/look.gd switches this on.
global uniform vec3 sun_to;                // towards the sun, world space
global uniform vec3 sun_rgb;               // its light, linear
global uniform vec4 lamp_at;               // where the truck's headlights are; w is 1 while they are lit
global uniform vec3 lamp_to;               // the way they point

// The light of the headlights at a point, and the direction it comes from. The same fall-off as the engine's spot light.
vec3 beam(vec3 at, out vec3 l) {
	vec3 d = lamp_at.xyz - at;
	float r = max(length(d), 0.01);
	l = d / r;
	float cone = clamp(1.0 - (1.0 - dot(-l, lamp_to)) / 0.134, 0.0, 1.0);
	float end = r / 80.0;
	end = max(1.0 - end * end * end * end, 0.0);
	return vec3(1.0, 0.871, 0.624) * 52.0 * cone * end * end / r * lamp_at.w;
}
#endif
