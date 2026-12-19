shader_type spatial;
// A MONTANHA da cidadela (TerrenoCidadela). Procedural, sem textura: rocha onde a encosta é
// íngreme (com estratos na horizontal, como xisto), terra e capim ralo onde é plana, e o fundo do
// desfiladeiro úmido e escuro. A cor do vértice, quando vem do Blender, traz R = oclusão.
render_mode cull_disabled;

uniform vec3 rocha : source_color = vec3(0.36, 0.35, 0.34);
uniform vec3 rocha_escura : source_color = vec3(0.22, 0.22, 0.23);
uniform vec3 terra : source_color = vec3(0.33, 0.29, 0.23);
uniform vec3 capim : source_color = vec3(0.30, 0.31, 0.22);
uniform vec3 umido : source_color = vec3(0.16, 0.17, 0.16);
uniform float y_umido = -20.0;
uniform bool tem_cor = false;
// dentro da muralha (máscara do recinto) a face íngreme é degrau de socalco: cantaria, não barranco
uniform sampler2D recinto : filter_linear, repeat_disable;
uniform vec4 recinto_ret = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool tem_recinto = false;
uniform vec3 cantaria : source_color = vec3(0.47, 0.45, 0.42);

varying vec3 mundo;
varying vec3 normal_mundo;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		s += a * ruido(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_mundo = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(normal_mundo);
	if (n.y < 0.0) {
		n = -n;
	}
	float inclinacao = 1.0 - n.y;
	float d = length(mundo - CAMERA_POSITION_WORLD);
	// escala do detalhe cai com a distância (sem serrilhado no longe)
	float k = clamp(d / 300.0, 0.0, 1.0);
	float n1 = fbm(mundo.xz * mix(0.18, 0.02, k));
	float n2 = fbm(mundo.xz * 0.011 + 3.1);
	// estratos: faixas horizontais tortas
	// camadas grossas (≈14 m) e uma fina (≈4 m) que some com a distância: de longe não vira listra
	float grossa = sin(mundo.y * 0.45 + n2 * 7.0) * 0.5 + 0.5;
	float fina = sin(mundo.y * 1.6 + n1 * 6.0 + n2 * 9.0) * 0.5 + 0.5;
	float estrato = mix(grossa, mix(grossa, fina, 0.35), 1.0 - k);
	vec3 pedra = mix(rocha_escura, rocha, mix(0.5, estrato, mix(0.6, 0.25, k)) * 0.8 + n1 * 0.2);
	vec3 chao = mix(terra, capim, smoothstep(0.35, 0.7, n2 + n1 * 0.3));
	float r = smoothstep(0.28, 0.48, inclinacao + (n1 - 0.5) * 0.25);
	vec3 c = mix(chao, pedra, r);
	// socalco: dentro do recinto, a terra íngreme vira muro de arrimo de silhares (fiadas de 0,6 m)
	if (tem_recinto) {
		vec2 uvr = (mundo.xz - recinto_ret.xy) / recinto_ret.zw;
		float dentro = (uvr.x > 0.0 && uvr.x < 1.0 && uvr.y > 0.0 && uvr.y < 1.0) ? texture(recinto, uvr).r : 0.0;
		float muro = dentro * smoothstep(0.42, 0.6, inclinacao);
		if (muro > 0.0) {
			float u = abs(n.x) > abs(n.z) ? mundo.z : mundo.x;
			float fiada = floor(mundo.y / 0.62);
			float uu = u / 1.3 + fiada * 0.5;
			vec2 bloco = vec2(floor(uu), fiada);
			float junta = max(1.0 - smoothstep(0.0, 0.05, min(fract(uu), 1.0 - fract(uu))),
							  1.0 - smoothstep(0.0, 0.08, min(fract(mundo.y / 0.62), 1.0 - fract(mundo.y / 0.62))));
			vec3 sil = cantaria * mix(0.8, 1.12, hash(bloco)) * mix(0.9, 1.05, n1);
			sil = mix(sil, cantaria * 0.45, junta * (1.0 - k));
			c = mix(c, sil, muro);
		}
	}
	// o fundo do desfiladeiro: úmido, escuro
	c = mix(c, umido, smoothstep(y_umido + 10.0, y_umido - 20.0, mundo.y) * 0.8);
	if (tem_cor) {
		c *= mix(0.55, 1.0, COLOR.r);
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.95, 0.82, r);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
