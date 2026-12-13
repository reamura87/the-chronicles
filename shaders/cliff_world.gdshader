shader_type canvas_item;
// Dipasang pada 1 Sprite2D per chunk (menutupi area chunk 256x256 px).
// Menggambar: tebing tinggi (muka batu + strata + lumut), bibir tebing,
// bayangan kaki tebing, mottling tanah, dan bayangan awan yang bergerak.

uniform sampler2D elev_tex : filter_linear, repeat_disable;  // elevasi, 18x22 texel
uniform sampler2D mask_tex : filter_nearest, repeat_disable; // kode medan, 18x18 texel
uniform vec2 chunk_origin = vec2(0.0);
uniform float cliff_height = 48.0;       // tinggi muka tebing (px)
uniform float plateau_threshold = 0.44;
uniform vec3 rock_light = vec3(0.66, 0.48, 0.30);   // warna batuan tebing (diatur per bioma)
uniform vec3 rock_dark = vec3(0.34, 0.22, 0.14);
uniform float moss_amount = 0.85;                   // lumut di bibir tebing (0 = gurun/gunung)
uniform float snow_amount = 0.0;                    // salju di bibir tebing (taiga/tundra/kutub)
uniform float strata_amount = 0.28;                 // kontras lapisan batu (badlands tinggi)
// Heaped earth (terrain edit "gundukan"): 1 per tile on the elev grid; its bank is a low
// slope of soil instead of a rock cliff.
uniform sampler2D mound_tex : filter_nearest, repeat_disable;
uniform float mound_height = 14.0;                  // height of a heap's earth bank (px)
uniform vec3 soil_light = vec3(0.62, 0.45, 0.28);   // sunlit top of the bank
uniform vec3 soil_dark = vec3(0.30, 0.20, 0.13);    // shaded foot of the bank

const float TEX_W = 18.0;
const float ELEV_H = 22.0;
const float ELEV_TOP = 5.0;              // jumlah baris margin di atas chunk
const float SHADOW_LEN = 10.0;

float hash(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.0;
		a *= 0.5;
	}
	return v;
}

float elev(vec2 lp) {
	vec2 t = lp / 16.0;
	return texture(elev_tex, vec2((t.x + 1.5) / TEX_W, (t.y + ELEV_TOP + 0.5) / ELEV_H)).r;
}

// 1.0 jika titik berada di atas dataran tinggi. Kontur dari interpolasi bilinear
// elevasi => sudut otomatis membulat, plus sedikit goyangan agar tepi tidak lurus.
float plateau(vec2 lp) {
	float wob = (vnoise((lp + chunk_origin) * 0.22) - 0.5) * 0.014;
	return step(plateau_threshold, elev(lp) + wob);
}

// 1.0 where the tile holding lp is heaped earth.
float mound_at(vec2 lp) {
	vec2 t = floor(lp / 16.0 + 0.5);
	return texture(mound_tex, vec2((t.x + 1.5) / TEX_W, (t.y + ELEV_TOP + 0.5) / ELEV_H)).r;
}

int code_at(vec2 lp) {
	vec2 t = floor(lp / 16.0 + 0.5);
	return int(texture(mask_tex, vec2((t.x + 1.5) / TEX_W, (t.y + 1.5) / TEX_W)).r * 255.0 + 0.5);
}

void fragment() {
	vec2 lp = floor(-8.0 + UV * 256.0) + 0.5;   // snap ke piksel dunia (gaya pixel art)
	vec2 wp = lp + chunk_origin;
	int code = code_at(lp);
	bool water = (code == 4 || code == 5 || code == 6 || code == 13);
	bool special = (code == 10 || code == 11 || code == 12); // tangga / air terjun: jangan ditimpa

	vec4 col = vec4(0.0);
	float p0 = plateau(lp);

	// ---------- MUKA TEBING ----------
	float depth = 0.0;
	if (p0 < 0.5) {
		for (int i = 1; i <= 29; i++) {
			float d = float(i) * 2.0;
			if (plateau(lp - vec2(0.0, d)) > 0.5) {
				depth = d;
				if (plateau(lp - vec2(0.0, d - 1.0)) > 0.5) {
					depth = d - 1.0;
				}
				break;
			}
		}
	}

	// a heap's bank: short and earthen (one sample, after the search)
	bool heap = depth > 0.0 && mound_at(lp - vec2(0.0, depth)) > 0.5;
	if (heap && !special) {
		if (depth <= mound_height) {
			float t = depth / mound_height;
			vec3 base = mix(soil_light, soil_dark, smoothstep(0.0, 1.0, t));
			// clods and roots: soft noise, darker streaks running down the slope
			base *= 0.86 + 0.28 * vnoise(wp * 0.45);
			base *= 1.0 - 0.15 * step(0.78, vnoise(vec2(wp.x * 0.7, depth * 0.15)));
			// grass overhanging the lip
			float tuft = step(0.45, vnoise(vec2(wp.x * 0.3, 3.0))) * (1.0 - smoothstep(1.0, 4.0, depth));
			base = mix(base, vec3(0.30, 0.50, 0.19), tuft);
			col = vec4(base, 1.0);
		} else if (depth <= mound_height + SHADOW_LEN * 0.6 && !water) {
			float a = 0.3 * (1.0 - (depth - mound_height) / (SHADOW_LEN * 0.6));
			col = vec4(0.03, 0.05, 0.02, a);
		}
	} else if (depth > 0.0 && !special) {
		if (depth <= cliff_height) {
			float t = depth / cliff_height;
			vec3 base = mix(rock_light, rock_dark, smoothstep(0.0, 1.0, t));

			// strata batuan (lapisan horizontal tak beraturan)
			float strata = vnoise(vec2(wp.x * 0.09, floor(depth / 4.0) * 3.7));
			base *= (1.0 - strata_amount * 0.5) + strata * strata_amount;
			// garis tonjolan tiap ~9 px, offset acak per kolom
			float band = mod(depth + hash(vec2(floor(wp.x / 24.0), 0.0)) * 6.0, 9.0);
			if (band < 1.0) base *= 0.78;
			// retakan vertikal
			float crack = step(0.82, vnoise(vec2(floor(wp.x / 3.0) * 1.3, floor(depth / 9.0) * 5.1)));
			base *= 1.0 - crack * 0.18;
			// lumut menggantung dari bibir tebing
			float moss = step(0.55, vnoise(vec2(wp.x * 0.15, 7.0))) * (1.0 - smoothstep(2.0, 10.0, depth));
			base = mix(base, vec3(0.28, 0.46, 0.17), moss * moss_amount);
			base = mix(base, vec3(0.93, 0.96, 1.0), snow_amount * (1.0 - smoothstep(0.0, 12.0, depth)));
			// highlight bibir & gelap di dasar
			if (depth < 2.0) base += 0.08;
			if (t > 0.9) base *= 0.72;
			col = vec4(base, 1.0);
		} else if (depth <= cliff_height + SHADOW_LEN && !water) {
			float a = 0.34 * (1.0 - (depth - cliff_height) / SHADOW_LEN);
			col = vec4(0.03, 0.05, 0.02, a);   // bayangan di kaki tebing
		}
	}

	// ---------- BIBIR TEBING (di dalam dataran tinggi) ----------
	if (p0 > 0.5 && !special) {
		bool edge_s = plateau(lp + vec2(0.0, 4.0)) < 0.5;
		bool edge_n = plateau(lp - vec2(0.0, 3.0)) < 0.5;
		bool edge_w = plateau(lp - vec2(4.0, 0.0)) < 0.5;
		bool edge_e = plateau(lp + vec2(4.0, 0.0)) < 0.5;
		bool outline = plateau(lp + vec2(0.0, 1.0)) < 0.5 || plateau(lp - vec2(0.0, 1.0)) < 0.5
				|| plateau(lp - vec2(1.0, 0.0)) < 0.5 || plateau(lp + vec2(1.0, 0.0)) < 0.5;
		bool on_heap = mound_at(lp) > 0.5;
		if (on_heap) {
			// the top of a heap is grass; only its rim darkens a little
			col = outline ? vec4(soil_dark * 0.9, 0.55) : (edge_s ? vec4(1.0, 0.95, 0.7, 0.12) : vec4(1.0, 1.0, 0.85, 0.05));
		} else if (outline) {
			col = vec4(rock_dark * 0.72, 1.0);
		} else if (edge_s) {
			col = vec4(mix(mix(rock_light * 1.12, vec3(0.95, 0.97, 1.0), snow_amount * 0.7), rock_light * 0.92, hash(floor(wp / 2.0))), 1.0);
		} else if (edge_n || edge_w || edge_e) {
			col = vec4(mix(mix(rock_light * 0.78, vec3(0.85, 0.9, 0.96), snow_amount * 0.6), rock_dark * 1.2, hash(floor(wp / 2.0))), 1.0);
		} else {
			col = vec4(1.0, 1.0, 0.85, 0.05);   // permukaan atas sedikit lebih terang
		}
	}

	// ---------- MOTTLING TANAH (bercak terang/gelap halus) ----------
	if (col.a < 0.06 && !water && !special) {
		float n = fbm(wp * 0.03) + p0 * 0.07;
		if (n > 0.58) col = vec4(1.0, 0.97, 0.65, (n - 0.58) * 0.45);
		else if (n < 0.40) col = vec4(0.0, 0.06, 0.0, (0.40 - n) * 0.55);
	}

	// ---------- BAYANGAN AWAN BERGERAK ----------
	float cl = fbm(wp * 0.0035 + vec2(TIME * 0.012, TIME * 0.004));
	float cs = smoothstep(0.52, 0.66, cl) * 0.16;
	vec4 sh = vec4(0.02, 0.04, 0.12, cs);
	float out_a = col.a + sh.a * (1.0 - col.a);
	vec3 out_rgb = (col.rgb * col.a + sh.rgb * sh.a * (1.0 - col.a)) / max(out_a, 0.001);
	COLOR = vec4(out_rgb, out_a);
}