shader_type canvas_item;
// Rumput, bunga, pakis (dan opsional tajuk pohon) bergoyang tertiup angin.
// Pangkal tetap, ujung bergerak (UV.y = 0 di atas sprite).

uniform float wind_strength = 3.0;
uniform float wind_speed = 1.7;
uniform vec2 player_pos = vec2(1.0e9);   // diisi dari EnvironmentFX.update_wind()
uniform float push_radius = 20.0;
uniform float push_strength = 6.0;
uniform float shade_variation = 0.18;

varying float v_rand;

float h21(vec2 p) {
	return fract(sin(dot(mod(p, 289.0), vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vec2 wp = MODEL_MATRIX[3].xy;                 // posisi dunia node
	v_rand = h21(floor(wp));

	float bend = 1.0 - UV.y;
	bend *= bend;                                 // ujung bergerak jauh lebih banyak

	float t = TIME * wind_speed;
	float wave = sin(t + wp.x * 0.012 + wp.y * 0.006);                    // gelombang angin
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + wp.x * 0.003 - wp.y * 0.002); // hembusan kuat-lemah
	float flutter = sin(t * 2.7 + wp.x * 0.19 + wp.y * 0.13 + v_rand * 6.28) * 0.22;
	float sway = (wave * gust + flutter + 0.30) * wind_strength;          // +0.30 = arah angin dominan

	// tersibak saat pemain/hewan lewat
	vec2 d = wp - player_pos;
	float push = smoothstep(push_radius, 0.0, length(d));
	sway += (d.x >= 0.0 ? 1.0 : -1.0) * push * push_strength;

	VERTEX.x += sway * bend;
	VERTEX.y += abs(sway) * bend * 0.12;          // ujung sedikit merunduk saat melengkung
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb *= 1.0 + (v_rand - 0.5) * shade_variation * 2.0;               // variasi terang/gelap
	c.rgb = mix(c.rgb, c.rgb * vec3(1.06, 1.0, 0.80), v_rand * 0.5);     // sedikit kekuningan
	COLOR = c;
}
