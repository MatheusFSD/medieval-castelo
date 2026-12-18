// JANELAS: o pano de luz que as molduras emolduram (a parede do blockout é maciça: não há furo).
//   modo 0  VIDRO visto de fora: escuro, com reflexo fraco do céu
//   modo 1  LUZ de dia vista de dentro: claridade fria, mais forte no alto
//   modo 2  VITRAL: vidro colorido em chumbo. As peças são células de uma grade torta (hash por
//           célula, sem textura nenhuma), e o chumbo é a distância até a borda da célula.
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int modo = 1;
uniform float intensidade = 1.6;
uniform vec3 cor_luz : source_color = vec3(0.70, 0.76, 0.82);
uniform float peca = 0.22;   // metros de cada pedaço de vidro

varying vec3 pos_m;
varying vec3 nor_m;

void vertex() {
	pos_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor_m = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 acaso2(vec2 c) {
	return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5453);
}

void fragment() {
	vec2 hor = normalize(vec2(-nor_m.z, nor_m.x) + vec2(1e-4));
	vec2 q = vec2(dot(pos_m.xz, hor), pos_m.y);
	if (modo == 0) {
		ALBEDO = vec3(0.02, 0.025, 0.03);
		ROUGHNESS = 0.25;
		SPECULAR = 0.6;
	} else if (modo == 1) {
		// caixilho: barras escuras a cada 0,3 m
		vec2 g = abs(fract(q / 0.3) - 0.5);
		float barra = step(0.44, max(g.x, g.y));
		ALBEDO = vec3(0.0);
		EMISSION = cor_luz * intensidade * (0.75 + 0.25 * smoothstep(0.0, 4.0, fract(q.y / 8.0) * 8.0)) * (1.0 - barra * 0.9);
	} else {
		vec2 c = q / peca;
		c.x += 0.5 * step(1.0, mod(floor(c.y), 2.0));
		vec2 i = floor(c);
		vec2 f = fract(c);
		vec2 r = acaso2(i);
		float chumbo = 1.0 - smoothstep(0.035, 0.085, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
		vec3 paleta[5] = vec3[](vec3(0.55, 0.08, 0.06), vec3(0.08, 0.16, 0.48), vec3(0.62, 0.48, 0.10),
			vec3(0.10, 0.34, 0.14), vec3(0.45, 0.40, 0.32));
		vec3 vidro = paleta[int(r.x * 4.99)] * (0.7 + 0.5 * r.y);
		ALBEDO = vec3(0.0);
		EMISSION = vidro * intensidade * (1.0 - chumbo);
	}
}
