shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Armadura RECOLORÍVEL, no mesmo esquema do camponês (shaders/personagem.gdshader):
//
//   textura_detalhe  cinza, só luz e sombra: martelado, rolo das bordas, rebites, riscos, costuras.
//                    0.5 é neutro (a conta é cor * detalhe * 2).
//   textura_regioes  canal R = índice da região * 16:
//                    0 placa | 1 rebite e fivela | 2 couro (correias) | 3 forro (acolchoado da borda)
//
// Um conjunto achado mais adiante (ferro velho, aço polido, bronze, enferrujado) é só outro jogo de
// cores: scripts/armadura.gd, ESTILOS.
//
// cull_disabled: as placas são cascas abertas (tubos, arcos). Olhando pela boca de uma greva ou
// por baixo de uma ombreira, aparece o lado de dentro, mais escuro, em vez de um buraco.

uniform sampler2D textura_detalhe : hint_default_white, filter_nearest_mipmap, repeat_disable;
uniform sampler2D textura_regioes : hint_default_black, filter_nearest, repeat_disable;

uniform vec3 cor_placa : source_color = vec3(0.54, 0.56, 0.58);
uniform vec3 cor_rebite : source_color = vec3(0.70, 0.55, 0.30);
uniform vec3 cor_couro : source_color = vec3(0.36, 0.22, 0.12);
uniform vec3 cor_forro : source_color = vec3(0.46, 0.13, 0.10);

uniform float metalico_placa : hint_range(0.0, 1.0) = 0.35;
uniform float aspereza_placa : hint_range(0.0, 1.0) = 0.42;
uniform float metalico_rebite : hint_range(0.0, 1.0) = 0.5;
uniform float aspereza_couro : hint_range(0.0, 1.0) = 0.75;
uniform float aspereza_forro : hint_range(0.0, 1.0) = 0.95;

// Lado de dentro da casca (face de trás): quanto da cor sobra.
uniform float sombra_dentro : hint_range(0.0, 1.0) = 0.4;
// Tinta multiplicada em tudo (dano, sombra de cena) e brilho próprio (peça caída no chão, pulsando).
uniform vec3 tinta : source_color = vec3(1.0);
uniform float brilho : hint_range(0.0, 2.0) = 0.0;

void fragment() {
	float detalhe = texture(textura_detalhe, UV).r;
	int regiao = int(texture(textura_regioes, UV).r * 255.0 / 16.0 + 0.5);

	vec3 cor = cor_placa;
	float aspereza = aspereza_placa;
	float metalico = metalico_placa;
	if (regiao == 1) { cor = cor_rebite; aspereza = 0.4; metalico = metalico_rebite; }
	else if (regiao == 2) { cor = cor_couro; aspereza = aspereza_couro; metalico = 0.0; }
	else if (regiao == 3) { cor = cor_forro; aspereza = aspereza_forro; metalico = 0.0; }

	vec3 albedo = cor * tinta * detalhe * 2.0;
	if (!FRONT_FACING) {
		albedo *= sombra_dentro;
		metalico = 0.0;
	}
	ALBEDO = albedo;
	ROUGHNESS = aspereza;
	METALLIC = metalico;
	EMISSION = albedo * brilho;
}
