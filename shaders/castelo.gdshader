shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Paredes e pisos do castelo, GERADOS EM COORDENADAS DO MUNDO.
//
// A IDEIA, que vale para tudo aqui: a fórmula sabe responder por um ponto qualquer do mundo
// sozinha, sem perguntar "em que ladrilho eu estou". Se ela sabe, não existe ladrilho — logo não
// existe emenda, não existe repetição e nenhuma peça fica cortada ao meio. O castelo inteiro vira
// uma alvenaria só, que corre de uma parede para a vizinha porque as duas leem a mesma função nas
// mesmas coordenadas.
//
// Foi o caminho a que se chegou depois de duas tentativas erradas com textura, e vale registrar:
//   - misturar duas texturas de pedra (mix) soma dois desenhos de junta diferentes; o contraste cai
//     e aparece uma mancha lavada por cima;
//   - escolher uma OU outra (passo duro) corta as pedras ao meio ao longo da fronteira.
//   Os dois são sintoma da mesma premissa errada: dois ladrilhamentos independentes de um padrão
//   estruturado nunca se conectam. Gerar no mundo elimina a premissa.
//
// MODOS
//   1 calçamento  Voronoi F2-F1 em metros          piso de laje
//   2 alvenaria   grade com amarração corrida      tijolo e silhar
//   3 rocha       Voronoi, pedra bruta sem fiada   masmorra, tortura, cripta
//   4 reboco      alvenaria sob massa caída        salão, enfermaria
//   5 terra        Perlin em oitavas, com derivada    vila, becos, horta, masmorra
//
// RELEVO: a normal é DERIVADA, não lida de um normal map. Os dois padrões são campos de distância
// até a junta, e distância se deriva em fórmula fechada:
//   Voronoi:   grad(d2 - d1) = s1/d1 - s2/d2         (o laço já tem s1, s2, d1, d2 na mão)
//   alvenaria: o campo é min de duas rampas lineares, então o gradiente aponta num eixo só
// Custa umas poucas contas e ZERO leitura de memória. Um normal map custaria outra imagem (3
// leituras, em triplanar) e traria de volta o problema da emenda.
//
// JANELA EM VOLTA DO JOGADOR: o que fica entre a câmera e Aldric, acima dos pés dele e dentro de um
// cilindro de `revelar_raio`, some em pontilhado (Bayer 4x4). É o que permite paredes inteiras.

uniform int modo = 0;
uniform sampler2D mascara : filter_linear_mipmap, repeat_enable;
// A colônia de musgo, vinda de reação-difusão. Não é ruído: ruído dá mancha, reação-difusão dá
// COLÔNIA — corpo cheio, borda recortada e vazio entre uma e outra, que é como musgo cresce.
uniform sampler2D colonia : filter_linear_mipmap, repeat_enable;
uniform float musgo_tam = 2.6;          // metros do ladrilho da colônia
uniform float rugosidade = 0.97;

uniform vec3 cor_pedra : source_color = vec3(0.40, 0.395, 0.38);
uniform vec3 cor_junta : source_color = vec3(0.14, 0.135, 0.13);
uniform vec3 cor_reboco : source_color = vec3(0.46, 0.44, 0.39);
// Preenchimento da seção, no topo da parede. Marcado no vértice com RGB preto pelo blockout.
uniform vec3 cor_corte : source_color = vec3(0.028, 0.027, 0.030);
// Para que cor a terra de fora se apaga na beirada (COLOR.b). Preto por padrão; o terreno passa a cor
// do fundo da tela, e aí a malha some em névoa em vez de acabar numa silhueta preta.
uniform vec3 cor_apaga : source_color = vec3(0.0);
uniform float variacao = 0.42;          // quanto o tom muda de uma peça para a vizinha

// Calçamento e rocha (Voronoi)
uniform float pedra_tam = 0.9;          // metros de cada pedra
uniform float junta_larg = 0.07;        // largura da junta, em fração da pedra

// Terra batida (Perlin)
uniform float terra_tam = 2.6;          // metros do maior monte de terra
uniform float terra_relevo = 0.10;      // altura entre a vala e a crista, em metros
uniform vec3 cor_lama : source_color = vec3(0.13, 0.10, 0.07);

// ÁGUA PARADA. Poça não é mancha: é o CONJUNTO DE NÍVEL do chão abaixo da linha d'água. A borda
// dela segue a curva de nível do relevo, e é essa relação que o olho aceita como água — nenhuma
// deformação de ruído a produz. O campo que decide onde a água junta é o próprio relevo do chão,
// nas suas oitavas largas: as finas ficam de fora para a poça não ferver de detalhe.
uniform float poca_forca = 0.0;         // 0 = chão seco
uniform float poca_nivel = -0.45;       // cota da linha d'água no campo de drenagem
uniform float poca_tam = 6.0;           // metros do caimento do chão de pedra
uniform float poca_fundo = 0.09;        // em quanto de cota a água já está funda
uniform vec3 cor_agua : source_color = vec3(0.052, 0.058, 0.050);
// O que a lâmina espelha. Não há sonda de reflexo aqui, e nem precisa: o que o olho reconhece
// como água é o CLARÃO FRIO de raspão, não o desenho refletido. Entra como emissão, porque
// reflexo de céu não depende da luz que existe no lugar — é justamente por isso que uma poça
// brilha no fundo de uma masmorra escura.
uniform vec3 cor_reflexo : source_color = vec3(0.26, 0.29, 0.34);
uniform float nata = 0.55;              // filme rodopiado na superfície da água parada
uniform float sedimento = 0.45;         // quanto a sujeira escorre morro abaixo

// Alvenaria (grade)
uniform float tij_larg = 0.62;          // metros
uniform float tij_alt = 0.28;           // metros
uniform float tij_junta = 0.035;        // metros
uniform float torto = 0.4;              // o quanto a fiada serpenteia (pedra cortada à mão)

// Relevo, comum aos dois
uniform float relevo = 0.04;            // ALTURA do abaulamento da peça, EM METROS (0 = chapado)
uniform float chanfro = 2.6;            // largura do bisel da borda, em múltiplos da junta
uniform float desnivel = 0.14;          // inclinação de cada peça mal assentada (tangente, direta)
uniform float cavidade = 0.16;          // sombra de contato dentro do rebaixo da junta
uniform float brilho_molhado = 0.0;     // reflexo de pedra úmida; 0 = pedra seca
uniform float falhas = 0.0;             // chance de peça caída / massa descascada

// COR DE VÉRTICE: é pacote de dados, não tinta (ver CasteloBlockout).
//   R  0 = topo cortado da parede;  1 = superfície normal
//   G  1 = chão aberto;  0 = chão rente à parede
//   A  altura acima do chão daquele ponto do mapa, dividida por ALTURA_REF
// Guardar a altura em metros deixa usá-la para três coisas: o pé úmido, a fuligem que sobe e o
// escorrido que desce.
const float ALTURA_REF = 9.0;
const float UMIDO_ALTURA = 2.2;

// Escorrido: a água que desce pela parede. Sem textura: faixa vertical estreita, cada coluna com
// a sua largura, a sua altura de nascente e o seu alcance, tudo sorteado do número da coluna.
uniform float forca_escorrido = 0.0;
uniform float escorr_larg = 0.80;       // de quantos em quantos metros pode nascer uma faixa
uniform float escorr_dens = 0.38;       // que fração das colunas tem escorrido
// Fuligem: o preto de fumaça que sobe. Lareira, tocha, forja.
uniform float forca_fuligem = 0.0;
// Sujeira de canto: o escuro onde parede e chão se encontram.
uniform float sujeira_canto = 0.42;

// Degradê do pé da parede
uniform vec3 cor_umido : source_color = vec3(0.13, 0.15, 0.15);
uniform vec3 cor_musgo : source_color = vec3(0.17, 0.23, 0.11);
uniform float forca_umido = 0.0;
uniform float forca_musgo = 0.0;

global uniform vec3 jogador_mundo;
global uniform float revelar_raio;

varying vec3 pos_mundo;
varying vec3 nor_mundo;

const float BAYER[16] = float[](0.0, 0.5, 0.125, 0.625, 0.75, 0.25, 0.875, 0.375,
	0.1875, 0.6875, 0.0625, 0.5625, 0.9375, 0.4375, 0.8125, 0.3125);


void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor_mundo = normalize(mat3(MODEL_MATRIX) * NORMAL);
}


vec3 triplanar(sampler2D t, vec3 p, vec3 peso) {
	return texture(t, p.zy).rgb * peso.x + texture(t, p.xz).rgb * peso.y + texture(t, p.xy).rgb * peso.z;
}


vec2 sorteio2(vec2 c) {
	vec2 p = vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}


float sorteio1(vec2 c) {
	return fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
}


// Quanta água escorrida há neste ponto da parede. `u` é a posição horizontal ao longo da parede,
// em metros, e `acima` a altura acima do chão. A faixa nasce numa altura sorteada, corre para
// baixo e vai sumindo — e é só isso: escorrido é forte embaixo da fonte e fraco longe dela.
float escorrido(float u, float acima) {
	float cel = floor(u / escorr_larg);
	float dentro = fract(u / escorr_larg) - 0.5;
	vec2 h = sorteio2(vec2(cel, 31.0));
	if (h.x > escorr_dens) {
		return 0.0;
	}
	float larg = mix(0.16, 0.46, h.y);
	float faixa = 1.0 - smoothstep(larg * 0.55, larg, abs(dentro));
	float nasce = mix(1.6, 6.8, sorteio1(vec2(cel, 57.0)));
	float alcance = mix(1.2, 4.5, sorteio1(vec2(cel, 83.0)));
	float t = (nasce - acima) / alcance;            // 0 na nascente, 1 na ponta seca
	// smoothstep nos dois lados: some antes da nascente e desbota até a ponta
	return faixa * smoothstep(-0.12, 0.06, t) * (1.0 - smoothstep(0.0, 1.0, t));
}


// Ruído suave 1D. Serve para entortar a régua da alvenaria: a fiada deixa de ser perfeitamente
// reta, que é o que separa parede de pedra cortada à mão de papel de parede.
float onda(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(sorteio1(vec2(i, 0.0)), sorteio1(vec2(i + 1.0, 0.0)), f);
}


// ---------------------------------------------------------------------------------------------
// TERRA BATIDA. Mesma ideia das outras: função do ponto do mundo, sem ladrilho. Aqui o padrão não
// tem peças, é um RELEVO contínuo — então o que gera tudo é ruído de Perlin somado em oitavas.
//
// A Perlin é derivável em fórmula fechada, igual ao Voronoi e à grade de tijolo. Então o monte, a
// vala e o sulco de carroça saem com a normal certa de graça, sem normal map e sem textura.

// Hash sem trigonometria: sin() em coordenada de mundo grande perde precisão e, em quatro
// oitavas, custa caro. Este é aritmética pura.
vec2 embaralha(vec2 p) {
	vec3 t = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	t += dot(t, t.yzx + 33.33);
	return fract((t.xx + t.yz) * t.zy) * 2.0 - 1.0;
}


// Perlin 2D COM derivada: x = valor (-1..1), yz = gradiente.
vec3 perlin_d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);          // suavização de Perlin
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);              // e a derivada dela
	vec2 ga = normalize(embaralha(i));
	vec2 gb = normalize(embaralha(i + vec2(1.0, 0.0)));
	vec2 gc = normalize(embaralha(i + vec2(0.0, 1.0)));
	vec2 gd = normalize(embaralha(i + vec2(1.0, 1.0)));
	float va = dot(ga, f);
	float vb = dot(gb, f - vec2(1.0, 0.0));
	float vc = dot(gc, f - vec2(0.0, 1.0));
	float vd = dot(gd, f - vec2(1.0, 1.0));
	float k = va - vb - vc + vd;
	float v = va + u.x * (vb - va) + u.y * (vc - va) + u.x * u.y * k;
	vec2 d = ga + u.x * (gb - ga) + u.y * (gc - ga) + u.x * u.y * (ga - gb - gc + gd)
		+ du * (vec2(u.y, u.x) * k + vec2(vb, vc) - va);
	return vec3(v, d);
}


// Soma de oitavas, carregando a derivada junto. Cada oitava gira o plano um pouco: sem isso as
// cristas se alinham nos eixos e o chão fica quadriculado.
// `baixo` sai com a soma só das duas primeiras oitavas: é a FORMA larga do terreno, sem os
// detalhes. É ela que decide onde a água junta — de graça, porque já foi calculada no caminho.
vec3 fbm_d(vec2 p, int oitavas, out vec3 baixo) {
	baixo = vec3(0.0);
	mat2 giro = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	mat2 acum = mat2(vec2(1.0, 0.0), vec2(0.0, 1.0));
	float amp = 0.5;
	float v = 0.0;
	vec2 d = vec2(0.0);
	for (int i = 0; i < 5; i++) {
		if (i >= oitavas) { break; }
		vec3 n = perlin_d(p);
		v += amp * n.x;
		d += amp * (n.yz * acum);      // regra da cadeia: vec2 * mat2 é a transposta vezes o vetor
		amp *= 0.5;
		p = giro * p * 2.0;
		acum = giro * acum * 2.0;
		if (i <= 1) {
			baixo = vec3(v, d);
		}
	}
	return vec3(v, d);
}


vec3 fbm_d(vec2 p, int oitavas) {
	vec3 lixo;
	return fbm_d(p, oitavas, lixo);
}


// Derivada de smoothstep(0, bisel, aresta), já convertida em inclinação de superfície: é o que
// transforma "distância até a junta" em "quanto a pedra sobe aqui".
float perfil(float aresta, float bisel) {
	float t = clamp(aresta / bisel, 0.0, 1.0);
	return relevo * 6.0 * t * (1.0 - t) / bisel;
}


// Pedra solta de Voronoi no ponto `p`, em UNIDADES DE PEDRA. `px` é o tamanho de um pixel da tela
// nessas unidades: alarga a junta quando a pedra fica menor que o pixel. Sem isso o desenho treme
// e vira granulado ao longe — padrão gerado no shader não tem mipmap.
// Devolve: x = tom, y = junta, zw = inclinação do relevo.
vec4 calcada(vec2 p, float px) {
	vec2 celula = floor(p);
	vec2 dentro = p - celula;
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 s1 = vec2(1.0, 0.0);   // vetor do ponto até a semente mais perto
	vec2 s2 = vec2(1.0, 0.0);   // idem para a segunda mais perto
	vec2 dono = celula;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			// 0.15..0.85 mantém as pedras parecidas de tamanho; 0..1 faria lascas e pedregulhos
			vec2 semente = g + mix(vec2(0.15), vec2(0.85), sorteio2(celula + g)) - dentro;
			float d = length(semente);
			if (d < d1) {
				d2 = d1; s2 = s1;
				d1 = d; s1 = semente;
				dono = celula + g;
			} else if (d < d2) {
				d2 = d; s2 = semente;
			}
		}
	}
	float aresta = d2 - d1;                       // 0 em cima da junta entre duas pedras
	float junta = 1.0 - smoothstep(junta_larg * 0.55 - px, junta_larg + px, aresta);
	// grad(d2 - d1) = s1/d1 - s2/d2. Tudo já está na mão; não custa amostra nenhuma.
	// Dividir por `pedra_tam` leva a inclinação de unidades de pedra para metros.
	vec2 subida = (perfil(aresta, max(junta_larg * chanfro, 1e-4)) / pedra_tam)
		* (s1 / max(d1, 1e-4) - s2 / max(d2, 1e-4));
	// Pedra mal assentada: cada uma pende para um lado seu, e a quebra na junta é justamente o que
	// faz o calçamento parecer montado peça por peça em vez de estampado.
	float t = clamp(aresta / max(junta_larg * chanfro, 1e-4), 0.0, 1.0);
	subida += (sorteio2(dono + 7.3) - 0.5) * (2.0 * desnivel) * t;
	return vec4(sorteio1(dono), junta, subida.x, subida.y);
}


// Alvenaria de amarração corrida no ponto `q`, EM METROS. Mesma lógica do Voronoi, campo mais
// simples: cada fiada tem a sua largura de tijolo e o seu começo, sorteados pelo número da fiada.
// Como o número da fiada vem da altura no MUNDO, a parede anda metros sem repetir e a fiada
// atravessa de uma parede para a vizinha no mesmo nível.
// Devolve: x = tom, y = junta, zw = inclinação, w livre.
vec4 alvenaria(vec2 qq, float px, out float caida) {
	// Domain warping, igual ao que a textura assada fazia: empurra o ponto antes de cair na grade.
	// A amplitude é pequena, então a inclinação calculada depois continua valendo.
	vec2 q = qq + vec2(
		(onda(qq.y * 1.7 + 4.0) - 0.5) * tij_larg * 0.30 * torto,
		(onda(qq.x * 0.9) - 0.5) * tij_alt * 0.45 * torto);
	float fiada = floor(q.y / tij_alt);
	// Largura e deslocamento por fiada: a amarração nunca cai no mesmo lugar duas vezes
	float larg = tij_larg * (0.70 + 0.6 * sorteio1(vec2(fiada, 17.0)));
	float fase = larg * (sorteio1(vec2(fiada, 41.0)) + 0.5 * mod(fiada, 2.0));
	float ux = (q.x + fase) / larg;
	float col = floor(ux);
	vec2 dentro = vec2(ux - col, q.y / tij_alt - fiada);
	// Distância até a junta, em metros: min de duas rampas lineares
	float du = min(dentro.x, 1.0 - dentro.x) * larg;
	float dv = min(dentro.y, 1.0 - dentro.y) * tij_alt;
	float aresta = min(du, dv);
	float junta = 1.0 - smoothstep(tij_junta * 0.55 - px, tij_junta + px, aresta);
	// O gradiente de um `min` de rampas aponta num eixo só: sai de graça, sem nem raiz quadrada
	vec2 dir = (du < dv) ? vec2(dentro.x < 0.5 ? 1.0 : -1.0, 0.0)
		: vec2(0.0, dentro.y < 0.5 ? 1.0 : -1.0);
	float bisel = max(tij_junta * chanfro, 1e-4);
	vec2 subida = perfil(aresta, bisel) * dir;
	vec2 ident = vec2(col, fiada);
	float t = clamp(aresta / bisel, 0.0, 1.0);
	subida += (sorteio2(ident + 3.1) - 0.5) * (2.0 * desnivel) * t;
	// Tijolo que caiu: um rebaixo escuro, não um vazio
	caida = step(1.0 - falhas * 0.06, sorteio1(ident + vec2(0.0, 99.0)));
	return vec4(sorteio1(ident), junta, subida.x, subida.y);
}


void fragment() {
	// Topo de parede: seção cortada, como numa planta de arquiteto. Preenchida, não desenhada.
	bool corte = COLOR.r < 0.5;
	vec3 n = abs(normalize(nor_mundo));
	bool parede = n.y < 0.5;
	vec3 peso = pow(n, vec3(4.0));
	peso /= (peso.x + peso.y + peso.z);

	// O plano em que o padrão é desenhado, escolhido pelo eixo dominante da face. Em parede a
	// vertical é o Y do MUNDO, então a fiada de tijolo fica no nível em todas as paredes da sala.
	vec2 q;
	vec3 tu;
	vec3 tv;
	if (n.y >= max(n.x, n.z)) {
		q = pos_mundo.xz; tu = vec3(1.0, 0.0, 0.0); tv = vec3(0.0, 0.0, 1.0);
	} else if (n.x >= n.z) {
		q = vec2(pos_mundo.z, pos_mundo.y); tu = vec3(0.0, 0.0, 1.0); tv = vec3(0.0, 1.0, 0.0);
	} else {
		q = vec2(pos_mundo.x, pos_mundo.y); tu = vec3(1.0, 0.0, 0.0); tv = vec3(0.0, 1.0, 0.0);
	}

	vec3 cor;
	float lustro = 0.0;
	float fresta = 0.0;             // junta entre as peças: é por ali que o musgo entra
	vec3 dreno = vec3(1e9);         // x = cota do chão, yz = para onde a água corre
	float dreno_tam = poca_tam;
	float grao = triplanar(mascara, pos_mundo * 1.7, peso).r;
	if (corte) {
		cor = cor_corte * (0.75 + 0.5 * grao);
	} else if (modo == 5) {
		// Terra batida: o chão É o relevo. A cor vem da altura — crista seca e clara, vala funda
		// escura e encharcada —, que é como lama pisada se lê de cima.
		vec2 pp = q / terra_tam;
		float px = max(fwidth(pp.x), fwidth(pp.y));
		float longe = smoothstep(0.08, 0.35, px);
		// Menos oitavas ao longe: a oitava fina já não cabe num pixel e só produz chiado.
		int oit = px > 0.16 ? 2 : (px > 0.05 ? 3 : 4);
		vec3 largo;
		vec3 h = fbm_d(pp, oit, largo);
		dreno = largo;
		dreno_tam = terra_tam;
		float alt = h.x;                              // -1 na vala funda, +1 na crista
		// Terra batida é PARELHA de cor: quem desenha o chão é o relevo, não a mancha. Pintar a
		// altura com contraste alto faz o chão virar camuflagem — já foi tentado e ficou péssimo.
		// A FREQUÊNCIA da variação de cor é o que decide se o chão vira terra pisada ou camuflagem.
		// Na frequência baixa (o monte inteiro) viram manchas de vaca; na média (uns 70 cm) vira
		// textura de barro. Então o monte quase não pinta: quem pinta é a camada curta.
		// SEDIMENTO: em vez de deformar o domínio por outro ruído, deformo pelo GRADIENTE do
		// próprio terreno — que já está calculado, então não custa nada. Isso é advecção morro
		// abaixo: a sujeira sai da crista e estria a encosta na direção em que a água desceria.
		// Não é "ruído bonito", é erosão, e é o que faz o chão combinar com a poça: as duas
		// coisas saem do mesmo campo.
		float fino = fbm_d(pp * 3.6 - h.yz * sedimento, px > 0.05 ? 1 : 2).x;
		cor = cor_pedra * (1.0 + 0.09 * alt + 0.26 * fino);
		// Só o fundo mesmo encharca: é a poça da vila, não um padrão espalhado pelo chão todo.
		float poca = 1.0 - smoothstep(-0.52, -0.14, alt);
		fresta = poca;                  // na terra, a vala funda faz as vezes de fresta
		cor = mix(cor, cor_lama, poca * 0.85);
		// O grão também é Perlin, NÃO a máscara assada: num chão liso, sem padrão por cima para
		// disfarçar, a grade do ladrilho da máscara aparece a olho nu.
		cor *= 0.86 + 0.28 * (perlin_d(pp * 11.0).x * 0.5 + 0.5) * (1.0 - longe);
		// Sombra de contato no fundo da vala: dá profundidade mesmo sob luz chapada
		cor *= 1.0 - cavidade * poca;
		vec3 nn = normalize(nor_mundo
			- (h.y * tu + h.z * tv) * (terra_relevo / terra_tam) * (1.0 - longe));
		NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
		// Poça: o que brilha é o fundo da vala, não a crista seca
		lustro = brilho_molhado * poca * (1.0 - longe);
	} else {
		vec4 r;
		float px;
		float caida = 0.0;
		if (modo == 1 || modo == 3) {
			vec2 pp = q / pedra_tam;
			px = max(fwidth(pp.x), fwidth(pp.y));
			r = calcada(pp, px);
			px *= pedra_tam;                      // de volta a metros, para a medida de distância
		} else {
			px = max(fwidth(q.x), fwidth(q.y));
			r = alvenaria(q, px, caida);
		}
		// Ao longe, onde cada peça já não cabe num pixel, derrete tudo na cor média: é o que o
		// mipmap faria numa textura, e evita o chiado de pontos claros e escuros.
		float longe = smoothstep(0.10 * max(pedra_tam, tij_alt), 0.40 * max(pedra_tam, tij_alt), px);
		cor = cor_pedra * (1.0 - variacao * 0.5 + variacao * r.x);
		cor = mix(cor, cor_junta, r.y);
		cor = mix(cor, cor_junta * 1.5, caida * 0.75);
		fresta = max(r.y, caida);
		cor = mix(cor, mix(cor_pedra, cor_junta, 0.22), longe);
		vec2 subida = vec2(r.z, r.w);
		if (modo == 4) {
			// Massa por cima da alvenaria: lisa onde aguentou, tijolo à mostra onde caiu.
			// A massa INTEIRA é o normal; o que cai são remendos. `falhas` abre mais remendos.
			float caiu = smoothstep(0.70 - falhas * 0.16, 0.80 - falhas * 0.16,
				triplanar(mascara, pos_mundo * 0.075, peso).r);
			cor = mix(cor_reboco * (0.86 + 0.28 * grao), cor, caiu);
			subida *= caiu;                       // reboco inteiro não tem junta para pegar luz
		}
		cor *= 0.92 + 0.16 * grao;
		// Sombra de contato no rebaixo: é o que dá volume mesmo onde a luz é fraca e difusa, como
		// na masmorra. Sem ela o relevo só aparece onde o sol bate de raspão.
		cor *= 1.0 - cavidade * max(r.y, caida);
		// A normal entra em espaço de vista; o relevo some junto com o desenho, ao longe.
		vec3 nn = normalize(nor_mundo - (subida.x * tu + subida.y * tv) * (1.0 - longe));
		NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
		// Pedra molhada brilha mais no topo da peça que dentro da junta encharcada de limo
		lustro = brilho_molhado * (1.0 - r.y) * (1.0 - longe);
	}

	if (!corte) {
	float acima = COLOR.a * ALTURA_REF;             // metros acima do chão daquele ponto
	float pe = 1.0 - smoothstep(0.0, UMIDO_ALTURA, acima);   // 1 rente ao chão, 0 no alto
	cor = mix(cor, cor * cor_umido * 3.2, clamp(pe * forca_umido, 0.0, 0.8));

	// SUJEIRA DE CANTO. No chão vem da malha (COLOR.g marca a faixa rente à parede); na parede
	// vem da própria altura. É oclusão falsa, e é o que faz o cômodo parecer cômodo: sem ela
	// parede e chão se encontram numa linha limpa que nenhum lugar velho tem.
	float canto = 1.0 - COLOR.g;
	if (parede) {
		canto = 1.0 - smoothstep(0.0, 1.10, acima);
	}
	cor *= 1.0 - sujeira_canto * canto;

	float escorre = 0.0;
	if (parede && forca_escorrido > 0.0) {
		// ESCORRIDO. Escurece e molha a pedra, e mais adiante também puxa o musgo: água descendo
		// é por onde o musgo desce junto. Encadear os dois é o que evita três efeitos soltos.
		escorre = escorrido(q.x, acima) * forca_escorrido;
		cor = mix(cor, cor * cor_umido * 2.1, clamp(escorre * 1.45, 0.0, 0.85));
		lustro = max(lustro, escorre * 0.45);
	}

	// FULIGEM. Fumaça não desce: ela sobe e encosta no alto da parede, mais forte quanto mais
	// perto do teto que não existe. A mancha é irregular, senão vira degradê de aerógrafo.
	if (parede && forca_fuligem > 0.0) {
		float fumaca = smoothstep(1.0, 4.2, acima) * forca_fuligem
			* (0.45 + 0.75 * triplanar(mascara, pos_mundo * 0.075, peso).r);
		cor *= 1.0 - 0.72 * clamp(fumaca, 0.0, 1.0);
	}
	// MUSGO em duas camadas, e a separação é o que faz a coisa funcionar:
	//   ONDE  — mancha larguíssima de ruído (36 m) diz em que parte do castelo o ar é pesado;
	//   QUÊ   — a colônia de reação-difusão diz o desenho da mancha de musgo.
	// Só o primeiro daria borrão de aerógrafo; só o segundo cobriria o castelo inteiro por igual.
	// O que o "onde" faz é baixar o corte da colônia: quanto mais úmido o canto, mais da colônia
	// vinga. Na borda da região úmida sobram só os núcleos, que é como musgo rareia de verdade.
	if (forca_musgo > 0.0) {
		float onde = triplanar(mascara, pos_mundo * 0.028, peso).r;
		float col = triplanar(colonia, pos_mundo / musgo_tam, peso).r;
		float cobertura = clamp(smoothstep(0.34, 0.80, onde)
			* (0.04 + 1.70 * pe + 0.50 * fresta + 1.20 * escorre) * forca_musgo, 0.0, 1.0);
		float m = smoothstep(0.76 - 0.66 * cobertura, 0.92 - 0.66 * cobertura, col);
		// O musgo não APAGA a pedra: ele fica por cima dela e herda a luz e a sombra de onde está.
		// Trocando a cor inteira, a parede vira chapa verde e perde o relevo todo.
		cor = mix(cor, cor * 0.52 + cor_musgo * (0.55 + 0.60 * col), m * 0.82);
	}
	}
	// ÁGUA PARADA, por último: ela cobre a pedra, o limo e a sujeira, como água cobre mesmo.
	float agua = 0.0;
	float espelho = 0.0;
	if (!corte && !parede && poca_forca > 0.0) {
		if (dreno.x > 1e8) {
			// Chão de pedra não tem relevo largo próprio: ganha um caimento só para a drenagem.
			dreno = fbm_d(q / poca_tam, 2);
		}
		float fundura = poca_nivel - dreno.x;
		// Crosta na beirada: o anel pálido que fica quando a água baixa e o sal seca
		float beira = 1.0 - smoothstep(0.0, 0.045, abs(fundura));
		cor = mix(cor, cor * 1.3 + vec3(0.022), beira * 0.30 * poca_forca);
		if (fundura > 0.0) {
			// A LÂMINA e a FUNDURA são coisas diferentes, e confundi-las deixava a poça rasa
			// invisível: o quanto a água escurece depende de quão funda ela é, mas o quanto ela
			// espelha não — um dedo d'água reflete igual a um palmo.
			float prof = clamp(fundura / poca_fundo, 0.0, 1.0);
			// A linha d.água é um CORTE, não um degradê. A largura dela sai de fwidth: assim ela
			// tem sempre a mesma nitidez, seja o fundo raso ou íngreme, e não vira neblina.
			float fio = fwidth(fundura);
			float lamina = smoothstep(-fio, fio, fundura) * poca_forca;
			// NATA: aqui, e só aqui, o warping iterado se paga. Dois passes de deformação dão o
			// rodopio de filme que água parada cria — e como só roda dentro da poça, o custo
			// fica numa fração da tela em vez de no chão inteiro.
			vec2 w = vec2(perlin_d(q * 0.55).x, perlin_d(q * 0.55 + vec2(5.2, 1.3)).x);
			float filme = perlin_d(q * 0.95 + w * nata * 2.4).x * 0.5 + 0.5;
			cor = mix(cor, cor_agua * (0.70 + 0.60 * filme),
				clamp(lamina * (0.45 + 0.50 * prof), 0.0, 0.94));
			// A lâmina é PLANA. É o contraste entre ela e o chão acidentado em volta que lê como
			// água; se a poça acompanhasse o relevo do fundo, não passaria de uma mancha escura.
			NORMAL = normalize((VIEW_MATRIX * vec4(nor_mundo, 0.0)).xyz);
			agua = lamina;
			// Fresnel: de frente a água é escura e se vê o fundo, de raspão vira espelho. Nesta
			// câmera, sempre de raspão, é esse clarão que diz "isto é líquido".
			float enc = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
			espelho = clamp(0.10 + 1.25 * pow(1.0 - enc, 2.5), 0.0, 0.60) * lamina
				* (0.75 + 0.5 * filme);
		}
	}
	// DEGRADÊ DA BEIRADA (COLOR.b). O terreno de fora precisa ACABAR em algum lugar, e malha que
	// acaba numa linha é a pior maneira: vira corte de bolo. A malha traz aqui, vértice a vértice,
	// o quanto ela já está apagada, e a terra vai ao preto do fundo antes de a geometria sumir.
	// Nada mais usa este canal (o blockout manda 1,0 em tudo), e o degradê não custa um triângulo.
	float aceso = COLOR.b;
	ALBEDO = cor * aceso;
	ROUGHNESS = corte ? 1.0 : mix(mix(rugosidade, 0.34, lustro), 0.12, agua);
	SPECULAR = corte ? 0.0 : max(0.5 * lustro, 0.55 * agua) * aceso;
	EMISSION = cor_reflexo * espelho * aceso + cor_apaga * (1.0 - aceso);
	// No fim do degradê a malha se desfaz no mesmo pontilhado da janela: a cor da névoa chega perto do
	// fundo da tela, mas nunca é idêntica, e bastam 2% de diferença para a silhueta do polígono ler.
	if (aceso < 0.5) {
		int nx = int(mod(FRAGCOORD.x, 4.0)) + 4 * int(mod(FRAGCOORD.y, 4.0));
		if (smoothstep(0.02, 0.5, aceso) <= BAYER[nx]) {
			discard;
		}
	}

	// A janela: o que está na frente do jogador (em relação à câmera) E acima dos pés dele
	vec3 jog = (VIEW_MATRIX * vec4(jogador_mundo + vec3(0.0, 1.0, 0.0), 1.0)).xyz;
	if (VERTEX.z > jog.z + 0.4 && pos_mundo.y > jogador_mundo.y + 0.3) {
		float d = length(VERTEX.xy - jog.xy);
		float visivel = smoothstep(revelar_raio * 0.5, revelar_raio, d);
		int ix = int(mod(FRAGCOORD.x, 4.0)) + 4 * int(mod(FRAGCOORD.y, 4.0));
		if (visivel < BAYER[ix]) {
			discard;
		}
	}
}
