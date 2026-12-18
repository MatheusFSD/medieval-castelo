shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Corte de cabelo em 3D (scripts/cabelo.gd). Usa os mesmos fios do mapa de detalhe do corpo, para os
// pixels do cabelo terem o tamanho dos do resto. Cor do vértice: r = claro/escuro / 2 (0,5 = neutro),
// g = 1 na tira que prende o coque.

uniform sampler2D textura_detalhe : hint_default_white, filter_nearest_mipmap, repeat_disable;
uniform vec3 cor_cabelo : source_color = vec3(0.353, 0.227, 0.133);
uniform vec3 cor_tira : source_color = vec3(0.290, 0.188, 0.125);
// Mesma tinta extra do corpo (personagem.gdshader). Branco = sem efeito.
uniform vec3 tinta : source_color = vec3(1.0);
uniform float aspereza_cabelo : hint_range(0.0, 1.0) = 0.8;

void fragment() {
	vec3 cor = mix(cor_cabelo, cor_tira, step(0.5, COLOR.g)) * COLOR.r * 2.0;
	ALBEDO = cor * tinta * texture(textura_detalhe, UV).r * 2.0;
	ROUGHNESS = aspereza_cabelo;
}
