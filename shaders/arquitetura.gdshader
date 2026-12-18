// ARQUITETURA DO CASTELO — material PBR compartilhado por toda a pedra, madeira, ardósia e ferro.
//
// As texturas são ASSADAS (tools/arquitetura/texturas.py: albedo, normal OpenGL e ORM = oclusão,
// rugosidade, ALTURA), ladrilháveis, de 512 a 1024 px. O shader só AMOSTRA: nenhuma fórmula pesada
// roda por pixel. O que é caro (Voronoi, fBm, reação-difusão) foi calculado uma vez na geração.
//
// PROJEÇÃO TRIPLANAR NO MUNDO: a malha não precisa de UV, a pedra corre de um módulo para o vizinho
// sem emenda e a escala é a mesma em todo o castelo (`ladrilho` metros por repetição). As três
// normais se misturam pelo método "whiteout": a derivada do normal map soma na normal da geometria
// de cada eixo, então abóbada, telhado e coluna (que não são alinhados aos eixos) também ficam certos.
//
// ENVELHECIMENTO, na ordem em que acontece na pedra de verdade:
//   umidade   sobe do pé da parede (cor de vértice A = altura acima do chão) e se mete nas juntas
//             (canal ALTURA da textura: o que é baixo é junta)
//   escorrido faixas VERTICAIS de chuva (folha de clima, canal R), só em face vertical e ao ar livre
//   musgo     colônia de reação-difusão (clima B), só onde há umidade: pé de parede, juntas, topos
//             horizontais (merlão, cornija, parapeito) e chão perto da parede
//   fuligem   escurece de cima para baixo nas salas com fogo
//   sujeira   cantos (cor de vértice G) e reentrâncias (oclusão da textura e cor de vértice R)
//   desgaste  cor de vértice B: centro do degrau, topo de merlão — mais claro, liso e menos áspero
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_cor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_clima : hint_default_black, filter_linear_mipmap, repeat_enable;

uniform float ladrilho = 4.0;              // metros do mundo por repetição da textura
uniform vec3 tinta : source_color = vec3(1.0);
uniform float variacao_macro = 0.22;       // manchas largas que quebram a repetição (0 = nenhuma)
uniform float forca_normal = 1.0;
uniform float rugosidade = 1.0;            // multiplica o canal G do ORM
uniform float forca_umido = 0.4;
uniform float forca_escorrido = 0.4;
uniform float forca_musgo = 0.3;
uniform float forca_fuligem = 0.0;
uniform float forca_sujeira = 0.5;
uniform float forca_desgaste = 1.0;
uniform float ao_vertice = 1.0;            // quanto a cor de vértice R escurece
uniform float metalico = 0.0;
uniform bool ao_ar_livre = true;           // escorrido só onde chove
uniform vec3 cor_umido : source_color = vec3(0.13, 0.15, 0.15);
uniform vec3 cor_musgo : source_color = vec3(0.125, 0.150, 0.088);
uniform vec3 cor_fuligem : source_color = vec3(0.05, 0.045, 0.04);

varying vec3 pos_m;
varying vec3 nor_m;

void vertex() {
	pos_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor_m = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(nor_m);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = pos_m / ladrilho;
	vec2 uvx = vec2(p.z, -p.y);
	vec2 uvy = vec2(p.x, p.z);
	vec2 uvz = vec2(p.x, -p.y);

	vec3 cor = vec3(0.0);
	vec3 orm = vec3(0.0);
	vec3 nw = vec3(0.0);
	// Cada projeção só é amostrada se pesar alguma coisa: numa parede reta, uma amostra em vez de três.
	if (w.x > 0.01) {
		cor += texture(tex_cor, uvx).rgb * w.x;
		orm += texture(tex_orm, uvx).rgb * w.x;
		vec3 t = texture(tex_nor, uvx).xyz * 2.0 - 1.0;
		t.xy *= forca_normal;
		vec3 tn = vec3(t.xy + n.zy, abs(t.z) * n.x);
		nw += tn.zyx * w.x;
	}
	if (w.y > 0.01) {
		cor += texture(tex_cor, uvy).rgb * w.y;
		orm += texture(tex_orm, uvy).rgb * w.y;
		vec3 t = texture(tex_nor, uvy).xyz * 2.0 - 1.0;
		t.xy *= forca_normal;
		vec3 tn = vec3(t.x + n.x, -t.y + n.z, abs(t.z) * n.y);
		nw += vec3(tn.x, tn.z, tn.y) * w.y;
	}
	if (w.z > 0.01) {
		cor += texture(tex_cor, uvz).rgb * w.z;
		orm += texture(tex_orm, uvz).rgb * w.z;
		vec3 t = texture(tex_nor, uvz).xyz * 2.0 - 1.0;
		t.xy *= forca_normal;
		vec3 tn = vec3(t.xy + n.xy, abs(t.z) * n.z);
		nw += tn * w.z;
	}
	nw = normalize(nw);

	float altura_txt = orm.b;                    // 0 = fundo da junta, 1 = face da pedra
	float alt = COLOR.a * 9.0;                  // metros acima do chão
	float limpo = COLOR.g;
	float desg = COLOR.b * forca_desgaste;
	float vertical = 1.0 - smoothstep(0.35, 0.75, abs(n.y));
	float topo = smoothstep(0.55, 0.92, n.y);

	// Mancha larga (17 m) e mancha média (5 m) da folha de clima: o que tira a cara de ladrilho
	float macro = texture(tex_clima, pos_m.xz / 17.0 + vec2(pos_m.y / 23.0, 0.0)).g;
	float medio = texture(tex_clima, (pos_m.xz + pos_m.yy * 0.7) / 5.3).g;
	cor *= tinta * mix(1.0 - variacao_macro, 1.0 + variacao_macro, macro) * mix(0.92, 1.08, medio);

	float rug = orm.g * rugosidade;
	float ao = orm.r * mix(1.0, COLOR.r, ao_vertice);

	// --- umidade: pé da parede e juntas --------------------------------------------------------
	float pe = 1.0 - smoothstep(0.0, 1.4 + 1.6 * macro, alt);
	float umido = forca_umido * clamp(pe * (0.6 + 0.6 * medio) + (1.0 - altura_txt) * 0.35 * medio, 0.0, 1.0);
	// --- escorrido de chuva: a coordenada horizontal ao longo da face e a altura do mundo --------
	float escorr = 0.0;
	if (ao_ar_livre && vertical > 0.01) {
		vec2 hor = normalize(vec2(-n.z, n.x) + vec2(1e-4));
		float s = dot(pos_m.xz, hor);
		escorr = texture(tex_clima, vec2(s / 4.0, -pos_m.y / 9.0)).r * vertical * forca_escorrido;
		escorr *= smoothstep(0.2, 1.5, alt);          // não confunde com o pé úmido
	}
	// --- musgo: onde a água para --------------------------------------------------------------
	vec2 uv_m = mix(mix(pos_m.zy, pos_m.xy, step(w.x, w.z)), pos_m.xz, step(0.5, w.y)) / 2.6;
	float colonia = texture(tex_clima, uv_m).b;
	float onde = pe * 1.1 + topo * (0.55 + 0.5 * macro) + (1.0 - altura_txt) * 0.5 + (1.0 - limpo) * 0.4;
	onde *= mix(0.6, 1.3, macro);
	// Sob teto não chove: dentro de sala o musgo só pega no pé da parede, e em face virada para
	// baixo (abóbada, intradorso de arco) não pega nunca — água não para em teto.
	if (!ao_ar_livre) {
		onde = pe * 1.1 + (1.0 - limpo) * 0.25;
	}
	onde *= smoothstep(-0.55, -0.2, n.y);
	float musgo = forca_musgo * smoothstep(0.5, 0.85, colonia * onde + colonia * 0.15);
	// --- fuligem: de cima para baixo -----------------------------------------------------------
	float fuligem = forca_fuligem * smoothstep(1.5, 6.5, alt) * (0.5 + 0.6 * macro);
	// --- sujeira: canto do chão e reentrância -------------------------------------------------
	float sujeira = forca_sujeira * clamp((1.0 - limpo) * (0.5 + 0.5 * medio) + (1.0 - ao) * 0.6, 0.0, 1.0);
	// --- rachadura (clima A), só na parede -----------------------------------------------------
	float racha = texture(tex_clima, uv_m * 0.6).a * vertical * 0.5;

	vec3 c = cor;
	c *= 1.0 + 0.14 * desg;                                     // pedra polida pelo uso
	c = mix(c, c * cor_umido * 3.2, clamp(umido, 0.0, 0.85));
	c *= 1.0 - 0.45 * escorr;
	c *= 1.0 - 0.55 * sujeira;
	c *= 1.0 - 0.6 * racha;
	c = mix(c, cor_fuligem, clamp(fuligem, 0.0, 0.85));
	c = mix(c, cor_musgo * (0.75 + 0.5 * colonia), clamp(musgo, 0.0, 1.0));

	rug = mix(rug, rug * 0.55, clamp(umido + escorr * 0.6, 0.0, 1.0));
	rug = mix(rug, rug * 0.7, desg);
	rug = mix(rug, 0.97, musgo);

	// o musgo e o desgaste alisam o relevo
	vec3 nf = normalize(mix(nw, n, clamp(musgo * 0.7 + desg * 0.5, 0.0, 1.0)));
	ALBEDO = c;
	ROUGHNESS = clamp(rug, 0.05, 1.0);
	METALLIC = metalico * (1.0 - smoothstep(0.6, 0.9, rug));
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(nf, 0.0)).xyz);
}
