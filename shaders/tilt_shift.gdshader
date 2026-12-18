shader_type canvas_item;
// Tilt-shift em tela cheia: desfoque que cresce longe da faixa de foco,
// saturação de "miniatura", tonalidade dividida (sombra fria / luz quente),
// grão de filme e vinheta leve e fixa.

uniform sampler2D tela : hint_screen_texture, filter_linear_mipmap;

uniform float foco_y : hint_range(0.0, 1.0) = 0.5;
uniform float faixa_foco : hint_range(0.0, 0.5) = 0.1;
uniform float transicao : hint_range(0.05, 0.8) = 0.32;
uniform float raio_desfoque : hint_range(0.0, 10.0) = 2.0;
uniform float saturacao : hint_range(0.0, 2.5) = 1.3;
uniform float contraste : hint_range(0.5, 1.8) = 1.12;
uniform vec3 tom_sombra = vec3(0.10, 0.12, 0.16);
uniform vec3 tom_luz = vec3(1.0, 0.92, 0.8);
uniform float tonalidade : hint_range(0.0, 0.5) = 0.1;
uniform float granulado : hint_range(0.0, 0.2) = 0.045;

float ruido(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float distancia = abs(uv.y - foco_y);
	float k = smoothstep(faixa_foco, faixa_foco + transicao, distancia);
	vec2 passo = SCREEN_PIXEL_SIZE * raio_desfoque * k;

	vec3 cor;
	if (k < 0.01) {
		// Faixa de foco (~24 % da tela): o desfoque é de ~0,1 px, invisível. Uma leitura em vez de 18.
		cor = texture(tela, uv).rgb;
	} else {
		vec3 acumulado = vec3(0.0);
		float peso_total = 0.0;
		// Gaussiana vertical (13 pontos) + horizontal leve (5 pontos)
		for (int i = -6; i <= 6; i++) {
			float fi = float(i);
			float peso = exp(-fi * fi / 18.0);
			acumulado += texture(tela, uv + vec2(0.0, fi) * passo).rgb * peso;
			peso_total += peso;
		}
		cor = acumulado / peso_total;
		vec3 horizontal = vec3(0.0);
		for (int j = -2; j <= 2; j++) {
			horizontal += texture(tela, uv + vec2(float(j) * passo.x * 1.4, 0.0)).rgb;
		}
		cor = mix(cor, horizontal / 5.0, 0.25 * k);
	}

	// Saturação e contraste de miniatura
	float lum = dot(cor, vec3(0.299, 0.587, 0.114));
	cor = mix(vec3(lum), cor, saturacao);
	cor = (cor - 0.5) * contraste + 0.5;

	// Tonalidade dividida
	float sombra = 1.0 - smoothstep(0.0, 0.6, lum);
	float luz = smoothstep(0.4, 1.0, lum);
	cor = mix(cor, cor * tom_sombra * 3.0, sombra * tonalidade);
	cor = mix(cor, cor * tom_luz, luz * tonalidade);

	vec2 v = (uv - 0.5) * vec2(1.0, 1.25);
	float vinheta = smoothstep(0.32, 0.9, length(v));
	cor *= 1.0 - vinheta * 0.35;

	// Grão de filme
	cor += (ruido(uv * vec2(1280.0, 720.0) + fract(TIME) * 37.0) - 0.5) * granulado;

	COLOR = vec4(clamp(cor, 0.0, 1.0), 1.0);
}
