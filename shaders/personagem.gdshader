shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Personagem RECOLORÍVEL (camponês da linhagem). A textura não tem cor nenhuma:
//
//   textura_detalhe  cinza, só luz e sombra: dobras, costuras, trama, traços do rosto, fios do cabelo.
//                    0.5 é neutro; abaixo escurece, acima clareia (a conta é cor * detalhe * 2).
//   textura_regioes  canal R = índice da região * 16. Diz a que parte do corpo cada pixel pertence.
//
// Cada região é pintada com uma cor uniforme, sorteada em scripts/aparencia.gd. Um herdeiro novo é só
// outro conjunto de cores: a mesma malha e as mesmas duas imagens servem a linhagem inteira.
//
// O mapa de regiões é importado SEM compressão e SEM mipmap, e lido com filtro "nearest": o índice
// precisa chegar exato. Uma média entre dois pixels vizinhos (calça 3, cinto 4) inventaria uma
// região que não existe.

// Detalhe sem suavização entre pixels (nearest): o rosto é pixel art e fica nítido de perto, como na
// referência. Com mipmap, para não "chiar" de longe.
uniform sampler2D textura_detalhe : hint_default_white, filter_nearest_mipmap, repeat_disable;
uniform sampler2D textura_regioes : hint_default_black, filter_nearest, repeat_disable;

// Índices (mesma ordem do gerador e de Aparencia.REGIOES)
// 0 pele | 1 cabelo (e sobrancelhas) | 2 camisa | 3 calça | 4 cinto | 5 sapato | 6 faixas | 7 metal
// 8 barba do maxilar | 9 queixo (cavanhaque) | 10 bigode. Sem barba = essas três na cor da pele.
uniform vec3 cor_pele : source_color = vec3(0.878, 0.675, 0.518);
uniform vec3 cor_cabelo : source_color = vec3(0.353, 0.227, 0.133);
uniform vec3 cor_camisa : source_color = vec3(0.847, 0.812, 0.722);
uniform vec3 cor_calca : source_color = vec3(0.353, 0.290, 0.227);
uniform vec3 cor_cinto : source_color = vec3(0.290, 0.188, 0.125);
uniform vec3 cor_sapato : source_color = vec3(0.231, 0.165, 0.114);
uniform vec3 cor_faixas : source_color = vec3(0.659, 0.604, 0.494);
uniform vec3 cor_metal : source_color = vec3(0.541, 0.541, 0.522);
uniform vec3 cor_barba : source_color = vec3(0.878, 0.675, 0.518);
uniform vec3 cor_queixo : source_color = vec3(0.353, 0.227, 0.133);
uniform vec3 cor_bigode : source_color = vec3(0.353, 0.227, 0.133);

// Corte de cabelo (scripts/cabelo.gd). O couro cabeludo é a região 1 do mapa menos as sobrancelhas:
// quanto dele aparece como cabelo no alto e dos lados (0 = pele lisa, meio = raspado, 1 = cheio).
uniform float couro_alto : hint_range(0.0, 1.0) = 1.0;
uniform float couro_lados : hint_range(0.0, 1.0) = 1.0;
const float DETALHE_PELE = 0.478;    // mediana do mapa de detalhe na pele: careca não tem fios
const float SOBRANCELHA_Y = 1.695;   // m, em repouso: abaixo disto e à frente de SOBRANCELHA_Z a
const float SOBRANCELHA_Z = 0.08;    // região 1 é sobrancelha, que nenhum corte raspa

// Decote. As faces desta malha são maiores que as do herói para o qual o mapa foi pintado e, junto do
// pescoço, passam por cima de pixels de pele que não são delas (mancha no ombro, borda serrilhada).
// Ali quem separa pele de camisa é a distância ao anel de vértices da base do pescoço, medida no
// corpo em repouso; a abertura em V da frente continua a do mapa.
uniform float decote : hint_range(-0.01, 0.06) = 0.012;   // m abaixo do anel onde a camisa começa
const float DECOTE_V = 0.036;        // m: meia largura da abertura em V
const float ALTO_DO_PEITO = 1.33;    // m: abaixo disto o mapa manda sozinho
const float OMBRO_X = 0.20;          // m: daí para fora é braço (no repouso em T, a mão está na mesma altura)
const float PANO_ESCURO = 0.46;      // os traços da pala antiga caem espalhados nesta malha: limita o escuro
const float DETALHE_PANO = 0.510;    // mediana do mapa de detalhe na camisa, junto do pescoço
// O anel é simétrico: basta a metade de x positivo, em (x, z), da frente para as costas.
const float ANEL_Y = 1.535;
const vec2 ANEL[10] = {
	vec2(0.0, 0.054), vec2(0.008, 0.055), vec2(0.034, 0.052), vec2(0.042, 0.025), vec2(0.050, 0.002),
	vec2(0.038, -0.031), vec2(0.038, -0.041), vec2(0.036, -0.045), vec2(0.031, -0.048), vec2(0.0, -0.059)
};

// Tinta extra multiplicada em tudo (efeitos: dano, sombra de cena, morte). Branco = sem efeito.
uniform vec3 tinta : source_color = vec3(1.0);

// FAMINTO: 0 = gente viva. Acima disso entram sujeira, olhos fundos e sangue seco na boca, no peito e
// nas mãos, tudo por fórmula sobre a posição de repouso: nenhuma imagem a mais.
uniform float podre : hint_range(0.0, 1.0) = 0.0;
uniform float semente = 0.0;          // muda o desenho das manchas de um para outro
uniform vec3 cor_sangue : source_color = vec3(0.17, 0.02, 0.02);
const vec3 BOCA = vec3(0.0, 1.600, 0.105);
// Clarão branco do golpe (scripts/enemy.gd).
uniform float brilho : hint_range(0.0, 1.0) = 0.0;
const float BRILHO_ENERGIA = 4.0;

uniform float aspereza_tecido : hint_range(0.0, 1.0) = 0.95;
uniform float aspereza_couro : hint_range(0.0, 1.0) = 0.72;
uniform float aspereza_pele : hint_range(0.0, 1.0) = 0.68;
uniform float aspereza_cabelo : hint_range(0.0, 1.0) = 0.8;
uniform float aspereza_metal : hint_range(0.0, 1.0) = 0.45;

// Posição de cada ponto no corpo em repouso. O GLB a traz em UV2 (x, y) e no terceiro UV (z), por
// isso hero.glb é importado com force_disable_compression.
varying vec3 repouso;

void vertex() {
	repouso = vec3(UV2, CUSTOM0.x);
}

// Distância (m) até o anel do pescoço: negativa no pescoço (acima dele), positiva no tronco.
float ao_anel_do_pescoco(vec3 p) {
	vec2 q = vec2(abs(p.x), p.z);
	float menor = 1.0;
	for (int i = 0; i < 9; i++) {
		vec2 lado = ANEL[i + 1] - ANEL[i];
		vec2 ate = q - ANEL[i] - lado * clamp(dot(q - ANEL[i], lado) / dot(lado, lado), 0.0, 1.0);
		menor = min(menor, dot(ate, ate));
	}
	float d = sqrt(menor + (p.y - ANEL_Y) * (p.y - ANEL_Y));
	return p.y > ANEL_Y + 0.0007 ? -d : d;
}

float sorteio3(vec3 c) {
	return fract(sin(dot(c, vec3(127.1, 311.7, 74.7)) + semente) * 43758.5453);
}

// Ruído de valor, uma oitava: basta para a borda da mancha não ser um círculo.
float ruido(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 e = vec2(0.0, 1.0);
	return mix(
		mix(mix(sorteio3(i), sorteio3(i + e.yxx), f.x), mix(sorteio3(i + e.xyx), sorteio3(i + e.yyx), f.x), f.y),
		mix(mix(sorteio3(i + e.xxy), sorteio3(i + e.yxy), f.x), mix(sorteio3(i + e.xyy), sorteio3(i + e.yyy), f.x), f.y), f.z);
}

void fragment() {
	float detalhe = texture(textura_detalhe, UV).r;
	int regiao = int(texture(textura_regioes, UV).r * 255.0 / 16.0 + 0.5);

	// Um pixel da tela em metros sobre o corpo (a derivada fica fora dos "if").
	float pixel_no_corpo = max(length(fwidth(repouso)) * 0.5, 0.0002);

	vec3 cor = cor_camisa;
	float aspereza = aspereza_tecido;
	float metalico = 0.0;
	if (regiao == 0) { cor = cor_pele; aspereza = aspereza_pele; }
	else if (regiao == 1) {
		cor = cor_cabelo;
		aspereza = aspereza_cabelo;
		if (repouso.y > SOBRANCELHA_Y || repouso.z < SOBRANCELHA_Z) {
			float coberto = mix(couro_lados, couro_alto, smoothstep(1.690, 1.712, repouso.y));
			cor = mix(cor_pele, cor_cabelo, coberto);
			aspereza = mix(aspereza_pele, aspereza_cabelo, coberto);
			detalhe = mix(DETALHE_PELE, detalhe, 0.25 + 0.75 * coberto);
		}
	}
	else if (regiao == 3) { cor = cor_calca; }
	else if (regiao == 4) { cor = cor_cinto; aspereza = aspereza_couro; }
	else if (regiao == 5) { cor = cor_sapato; aspereza = aspereza_couro; }
	else if (regiao == 6) { cor = cor_faixas; }
	else if (regiao == 7) { cor = cor_metal; aspereza = aspereza_metal; metalico = 0.6; }
	else if (regiao == 8) { cor = cor_barba; aspereza = aspereza_cabelo; }
	else if (regiao == 9) { cor = cor_queixo; aspereza = aspereza_cabelo; }
	else if (regiao == 10) { cor = cor_bigode; aspereza = aspereza_cabelo; }

	bool na_abertura = repouso.z > 0.0 && abs(repouso.x) < DECOTE_V;
	if (repouso.y > ALTO_DO_PEITO && abs(repouso.x) < OMBRO_X && (regiao == 0 || regiao == 2) && !na_abertura) {
		float ao_anel = ao_anel_do_pescoco(repouso);
		if (ao_anel > -0.06) {
			float no_pano = smoothstep(decote - pixel_no_corpo, decote + pixel_no_corpo, ao_anel);
			// Pixel do mapa que está do lado errado da borda traz o detalhe do outro material: usa o liso.
			float d_pele = regiao == 0 ? detalhe : DETALHE_PELE;
			float d_pano = regiao == 2 ? max(detalhe, PANO_ESCURO) : DETALHE_PANO;
			// Perto da borda o detalhe é liso, e uma sombra fina na pele dá espessura ao tecido.
			d_pele = mix(d_pele, DETALHE_PELE, 1.0 - smoothstep(0.004, 0.012, decote - ao_anel));
			d_pano = mix(d_pano, DETALHE_PANO, 1.0 - smoothstep(0.010, 0.030, ao_anel - decote));
			d_pele *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.006, decote - ao_anel));
			d_pano *= 1.0 - 0.18 * (1.0 - smoothstep(0.004, 0.008, ao_anel - decote));
			cor = mix(cor_pele * d_pele, cor_camisa * d_pano, no_pano) * 2.0;
			detalhe = 0.5;   // já entrou em cada material
			aspereza = mix(aspereza_pele, aspereza_tecido, no_pano);
		}
	}

	if (podre > 0.0) {
		float grosso = ruido(repouso * 9.0);
		float fino = ruido(repouso * 34.0);
		// Sujeira: sobe dos pés e aparece em manchas pelo corpo todo.
		float sujo = smoothstep(0.38, 0.80, grosso + 0.45 * (1.0 - smoothstep(0.1, 0.8, repouso.y)));
		cor = mix(cor, cor * vec3(0.42, 0.38, 0.30), sujo * 0.9 * podre);
		// Olhos fundos.
		vec2 olho = vec2(abs(repouso.x) - 0.033, (repouso.y - 1.668) * 1.25);
		if (repouso.z > 0.06) {
			cor *= 1.0 - 0.62 * podre * (1.0 - smoothstep(0.010, 0.034, length(olho)));
		}
		// Sangue: em volta da boca, escorrendo para o peito, e nas mãos (no repouso em T, as pontas de x).
		float queixo = length((repouso - BOCA) * vec3(1.0, 1.15, 1.0));
		float peito = length((repouso - vec3(0.0, 1.40, 0.12)) * vec3(1.5, 0.85, 1.0));
		float molhado = max(1.0 - smoothstep(0.02, 0.075, queixo), 0.95 * (1.0 - smoothstep(0.05, 0.24, peito)));
		molhado = max(molhado, smoothstep(0.52, 0.74, abs(repouso.x)));
		float sangue = smoothstep(0.50, 0.62, molhado * (0.55 + 0.75 * mix(grosso, fino, 0.55))) * podre;
		cor = mix(cor, cor_sangue, sangue * 0.9);
		detalhe = mix(detalhe, 0.5, sangue * 0.5);
		aspereza = mix(aspereza, 0.45, sangue);
	}

	EMISSION = vec3(brilho * BRILHO_ENERGIA);
	ALBEDO = cor * tinta * detalhe * 2.0;
	ROUGHNESS = aspereza;
	METALLIC = metalico;
}
