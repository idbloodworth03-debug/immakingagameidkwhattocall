shader_type canvas_item;
// Cartoon fire on plain quads (scripts/fx/flames.gd; numbers: data/feel.json
// "flames"). A flame is a heat value in every pixel: highest down its
// middle, falling away to its sides, eaten into by cloudy noise that
// scrolls up it (so it licks, flickers and throws off bits), then cut
// into flat bands of color with a dark rim, like the animals' own toy
// look. Three shapes, told apart by where their UVs are:
//   UV.x 0-1: a tongue of flame standing up (UV.y 0 its tip, 1 its foot)
//   UV.x 2-3: a jet (UV.x 2 where it leaves the mouth, 3 its far end; UV.y across it)
//   UV.x 4-5: a ball of fire (the middle of the quad its middle)
// Each quad's corners carry its own numbers in their color: red its own
// place in the noise (so no two flicker alike), green how hot it is (1 at
// full burn, 0 gone out: it cools from its edges in), blue which of its
// bands to draw (0 all of it; 0.25 from the outer band in, without the
// rim; 0.5 from the middle band in; 0.75 from the inner; 1 the core
// only), alpha its opacity. Flames that overlap are drawn once for each
// band, all of them whole and then all of them from each band in, so they
// melt into one fire: one rim round the lot, one hot middle inside.

uniform sampler2D noise : repeat_enable, filter_linear;
uniform float clock = 0.0;
uniform vec4 rim_color : source_color = vec4(0.55, 0.12, 0.05, 1.0);
uniform vec4 outer_color : source_color = vec4(1.0, 0.36, 0.1, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.6, 0.14, 1.0);
uniform vec4 inner_color : source_color = vec4(1.0, 0.84, 0.3, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.8, 1.0);
// Where each band starts, in heat (0 the flame's edge, 1 its hottest).
uniform float outer_at = 0.16;
uniform float mid_at = 0.36;
uniform float inner_at = 0.6;
uniform float core_at = 0.82;
uniform float rise = 1.1;     // how fast the noise climbs a tongue
uniform float sway = 0.75;    // how far a tongue's tip swings
uniform float lick = 1.0;     // how deep the noise eats into it
uniform float rush = 2.6;     // how fast the noise runs down a jet

varying vec4 own;

void vertex() {
	own = COLOR;
}

void fragment() {
	float place = own.r * 61.0;
	float heat;
	if (UV.x < 1.5) {
		// A tongue: across -1 to 1, up 0 to 1.
		vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
		// It bends as it climbs: an S that travels up it, wider toward the tip.
		float bend = texture(noise, vec2(place * 0.173, p.y * 0.42 - clock * rise * 0.45)).r - 0.5;
		float x = p.x - bend * sway * 2.0 * pow(p.y, 1.3);
		// A fat drop: round at the foot, its sides curving in to a point.
		float foot = clamp(p.y / 0.3, 0.0, 1.0);
		float wide = 0.9 * sqrt(foot * (2.0 - foot)) * pow(max(0.0, 1.0 - p.y), 1.25) + 0.0001;
		float off = abs(x) / wide;
		// Noise climbing it bites into its sides and splits its tip into licks.
		float eaten = texture(noise, vec2(x * 0.55 + place * 0.37, p.y * 0.62 - clock * rise)).g;
		heat = (1.0 - off * off) * (0.3 + 0.7 * (1.0 - p.y)) - eaten * lick * (0.04 + 0.9 * pow(p.y, 1.4));
	} else if (UV.x < 3.5) {
		// A jet: along 0 to 1, across -1 to 1. Thin at the mouth, opening out,
		// snaking a little, its far end torn ragged.
		vec2 p = vec2(UV.x - 2.0, UV.y * 2.0 - 1.0);
		float wide = mix(0.1, 0.92, pow(p.x, 0.8));
		float wave = (texture(noise, vec2(p.x * 0.4 - clock * rush * 0.45, place * 0.173)).r - 0.5) * 0.55 * p.x;
		float off = abs(p.y - wave) / wide;
		float eaten = texture(noise, vec2(p.x * 0.9 - clock * rush, p.y * 0.45 + place * 0.37)).g;
		heat = (1.0 - off * off) * mix(1.0, 0.72, p.x) - eaten * lick * (0.03 + 0.75 * p.x * p.x) - smoothstep(0.78, 1.0, p.x) * 0.6;
		heat = min(heat, p.x * 10.0);
	} else {
		// A ball: 0 at its middle, 1 at the quad's edge; it boils upward.
		vec2 p = (vec2(UV.x - 4.0, UV.y) * 2.0 - 1.0);
		float r = length(p);
		float eaten = texture(noise, p * 0.36 + vec2(place * 0.37, clock * rise * 0.7)).g;
		heat = (1.0 - r * r) * 1.1 - eaten * lick * (0.12 + 0.95 * r);
	}
	// Going out: it cools from its edges in and breaks up.
	heat -= (1.0 - own.g) * 0.8;
	float soft = max(fwidth(heat), 0.0001);
	vec4 color = rim_color;
	color = mix(color, outer_color, smoothstep(outer_at, outer_at + soft, heat));
	color = mix(color, mid_color, smoothstep(mid_at, mid_at + soft, heat));
	color = mix(color, inner_color, smoothstep(inner_at, inner_at + soft, heat));
	color = mix(color, core_color, smoothstep(core_at, core_at + soft, heat));
	float from = own.b < 0.125 ? 0.0 : (own.b < 0.375 ? outer_at : (own.b < 0.625 ? mid_at : (own.b < 0.875 ? inner_at : core_at)));
	COLOR = vec4(color.rgb, color.a * smoothstep(from, from + soft, heat) * own.a);
}
