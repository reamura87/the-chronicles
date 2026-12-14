shader_type canvas_item;
// Grass, flowers, ferns (and optionally tree crowns) sway in the wind.
// The base stays put, the tip moves (UV.y = 0 at the top of the sprite).

uniform float wind_strength = 3.0;
uniform float wind_speed = 1.7;
uniform vec2 player_pos = vec2(1.0e9);   // filled in by EnvironmentFX.update_wind()
uniform float push_radius = 20.0;
uniform float push_strength = 6.0;
uniform float shade_variation = 0.18;

varying float v_rand;

float h21(vec2 p) {
	return fract(sin(dot(mod(p, 289.0), vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vec2 wp = MODEL_MATRIX[3].xy;                 // the node's world position
	v_rand = h21(floor(wp));

	float bend = 1.0 - UV.y;
	bend *= bend;                                 // the tip moves much more

	float t = TIME * wind_speed;
	float wave = sin(t + wp.x * 0.012 + wp.y * 0.006);                    // wind wave
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + wp.x * 0.003 - wp.y * 0.002); // strong-weak gusts
	float flutter = sin(t * 2.7 + wp.x * 0.19 + wp.y * 0.13 + v_rand * 6.28) * 0.22;
	float sway = (wave * gust + flutter + 0.30) * wind_strength;          // +0.30 = prevailing wind direction

	// parted when the player/an animal walks through
	vec2 d = wp - player_pos;
	float push = smoothstep(push_radius, 0.0, length(d));
	sway += (d.x >= 0.0 ? 1.0 : -1.0) * push * push_strength;

	VERTEX.x += sway * bend;
	VERTEX.y += abs(sway) * bend * 0.12;          // the tip droops a little as it bends
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb *= 1.0 + (v_rand - 0.5) * shade_variation * 2.0;               // light/dark variation
	c.rgb = mix(c.rgb, c.rgb * vec3(1.06, 1.0, 0.80), v_rand * 0.5);     // slightly yellowish
	COLOR = c;
}
