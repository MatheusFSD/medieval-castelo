shader_type spatial;
// Chão da praça: pedra, manchas de grama e poças de lama, decididas por duas máscaras de
// Perlin noise (as mesmas que scripts/terreno.gd usa para espalhar as folhas de grama).
// A lama é escura, úmida e brilhante (rugosidade baixa); em volta dela a pedra fica molhada.

uniform sampler2D pedra : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mapa_grama : filter_linear, repeat_disable;
uniform sampler2D mapa_lama : filter_linear, repeat_disable;
uniform sampler2D mapa_plano : filter_linear, repeat_disable;   // 1 = relevo cheio, 0 = aplainado (perto de construções)
uniform vec2 origem = vec2(-45.0, -45.0);   // canto do mundo coberto pelas máscaras
uniform float lado = 90.0;                   // lado (m) coberto pelas máscaras
uniform vec2 origem_plano = vec2(-50.0, -50.0);  // canto e lado da malha do chão (mapa_plano)
uniform float lado_plano = 100.0;
uniform float escala_pedra = 0.14;
uniform vec3 cor_pedra : source_color = vec3(0.5, 0.47, 0.43);
uniform vec3 cor_relva_escura : source_color = vec3(0.14, 0.2, 0.07);
uniform vec3 cor_relva_clara : source_color = vec3(0.25, 0.33, 0.1);
uniform vec3 cor_lama : source_color = vec3(0.14, 0.09, 0.055);
uniform float corte_grama = 0.55;
uniform float corte_lama = 0.65;
uniform float suavidade = 0.05;
uniform float faixa_parede = 0.10;           // a parede do buraco: igual à do relevo em scripts/terreno.gd

varying vec2 xz;

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (xz - origem) / lado;
	// Rugosidade fina (da própria textura de pedra) deixa as bordas orgânicas, não só suaves
	float rug = texture(pedra, xz * 0.35).g - 0.5;
	float g = texture(mapa_grama, uv).r + rug * 0.10;
	float l = texture(mapa_lama, uv).r + rug * 0.12;

	float m_lama = smoothstep(corte_lama - suavidade, corte_lama + suavidade, l);
	float m_grama = smoothstep(corte_grama - suavidade, corte_grama + suavidade, g) * (1.0 - m_lama);
	float umido = smoothstep(corte_lama - faixa_parede, corte_lama, l) * (1.0 - m_lama);
	// Onde o terreno foi aplainado (perto de construções) não há buraco, então não há poça
	float plano = texture(mapa_plano, (xz - origem_plano) / lado_plano).r;
	float perm = smoothstep(0.6, 0.9, plano);
	m_lama *= perm;
	umido *= perm;

	vec3 pedra_cor = texture(pedra, xz * escala_pedra).rgb * cor_pedra;
	pedra_cor *= 1.0 - 0.38 * umido;                       // pedra molhada em volta das poças

	float v = texture(pedra, xz * 0.9).r;
	vec3 relva = mix(cor_relva_escura, cor_relva_clara, v);
	vec3 cor = mix(pedra_cor, relva, m_grama);

	vec3 lama = cor_lama * (0.75 + 0.5 * v);
	cor = mix(cor, lama, m_lama);

	ALBEDO = cor;
	ROUGHNESS = mix(0.92, 0.12, m_lama);
	SPECULAR = mix(0.4, 0.95, m_lama);
}
