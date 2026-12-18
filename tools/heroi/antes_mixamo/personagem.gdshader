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

// Tinta extra multiplicada em tudo (efeitos: dano, sombra de cena, morte). Branco = sem efeito.
uniform vec3 tinta : source_color = vec3(1.0);

uniform float aspereza_tecido : hint_range(0.0, 1.0) = 0.95;
uniform float aspereza_couro : hint_range(0.0, 1.0) = 0.72;
uniform float aspereza_pele : hint_range(0.0, 1.0) = 0.68;
uniform float aspereza_cabelo : hint_range(0.0, 1.0) = 0.8;
uniform float aspereza_metal : hint_range(0.0, 1.0) = 0.45;

void fragment() {
	float detalhe = texture(textura_detalhe, UV).r;
	int regiao = int(texture(textura_regioes, UV).r * 255.0 / 16.0 + 0.5);

	vec3 cor = cor_camisa;
	float aspereza = aspereza_tecido;
	float metalico = 0.0;
	if (regiao == 0) { cor = cor_pele; aspereza = aspereza_pele; }
	else if (regiao == 1) { cor = cor_cabelo; aspereza = aspereza_cabelo; }
	else if (regiao == 3) { cor = cor_calca; }
	else if (regiao == 4) { cor = cor_cinto; aspereza = aspereza_couro; }
	else if (regiao == 5) { cor = cor_sapato; aspereza = aspereza_couro; }
	else if (regiao == 6) { cor = cor_faixas; }
	else if (regiao == 7) { cor = cor_metal; aspereza = aspereza_metal; metalico = 0.6; }
	else if (regiao == 8) { cor = cor_barba; aspereza = aspereza_cabelo; }
	else if (regiao == 9) { cor = cor_queixo; aspereza = aspereza_cabelo; }
	else if (regiao == 10) { cor = cor_bigode; aspereza = aspereza_cabelo; }

	ALBEDO = cor * tinta * detalhe * 2.0;
	ROUGHNESS = aspereza;
	METALLIC = metalico;
}
