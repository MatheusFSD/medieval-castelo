class_name TexturaProc
extends RefCounted
## Texturas geradas por algoritmo, sem pintar nada à mão: alvenaria, silhar, rocha bruta, reboco,
## lajota e terra batida. Mesma matemática dos modelos (fBm, Voronoi, domain warping), agora em 2D.
##
## Todas saem LADRILHÁVEIS: o ruído vem de `Noise.get_seamless_image()` (nativo e rápido) e os
## padrões de tijolo são periódicos por construção. Como os materiais do jogo usam projeção
## triplanar no espaço do MUNDO, a mesma textura cobre paredes vizinhas sem emendas visíveis e
## sem precisar de UV nenhuma na malha.
##
## A sombra vem pintada na textura (junta escura, quina clara): num jogo low-poly sem normal map,
## é o que dá relevo. Sujeira, musgo, umidade e sangue ficam em TexturaSujeira.
##
## Ferramenta de criação: roda em tools/assar_texturas.gd e grava PNG. O jogo só carrega o arquivo.

const TAM := 256


## Uma camada de ruído ladrilhável como bytes (0..255), para amostrar no laço de pixels.
static func ruido(semente: int, frequencia: float, oitavas := 4, tam := TAM) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_PERLIN
	n.seed = semente
	n.frequency = frequencia
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = oitavas
	var img := n.get_seamless_image(tam, tam, false, false, 0.2, true)
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	return img.get_data()


static func em(d: PackedByteArray, x: int, y: int, tam := TAM) -> float:
	return float(d[(y % tam) * tam + (x % tam)]) / 255.0


## Hash determinístico de uma célula (tijolo, pedra): 0..1.
static func dado(a: int, b: int, c := 0) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	return float(absi(h) % 65536) / 65535.0


## Gera a imagem de uma textura. `p`:
##   tipo: "alvenaria" | "silhar" | "rocha" | "reboco" | "lajota" | "terra"
##   seed, tam, cor, cor_junta, fiadas, colunas, irregularidade (0..1), desgaste (0..1),
##   junta (espessura relativa), contraste
## Os acabamentos (musgo, umidade, fuligem, sangue) entram depois, por TexturaSujeira.
static func gerar(p: Dictionary) -> Image:
	var tam: int = p.get("tam", TAM)
	var s: int = p.get("seed", 1)
	var cor: Color = p.get("cor", Color(0.42, 0.40, 0.37))
	var cor_junta: Color = p.get("cor_junta", Color(0.17, 0.16, 0.15))
	var irr: float = p.get("irregularidade", 0.5)
	var des: float = p.get("desgaste", 0.4)
	var contraste: float = p.get("contraste", 0.45)
	# FIADAS SEMPRE PAR: as fiadas alternam meio tijolo de deslocamento (amarração), então com
	# número ímpar a primeira não casa com a última e a emenda aparece a cada ladrilho.
	var fiadas: int = p.get("fiadas", 8)
	fiadas += fiadas % 2
	var colunas: int = p.get("colunas", 4)
	var junta: float = p.get("junta", 0.055)
	var tipo: String = p.get("tipo", "alvenaria")

	var grao := ruido(s + 11, 0.17, 3, tam)        # grão FINO (onda de ~6 px): textura, não sombra
	var manchas := ruido(s + 29, 0.012, 3, tam)    # manchas largas de tom
	var warp_x := ruido(s + 53, 0.016, 2, tam)     # domain warping: quebra a régua do tijolo
	var warp_y := ruido(s + 71, 0.016, 2, tam)

	var img := Image.create_empty(tam, tam, false, Image.FORMAT_RGB8)
	for y in tam:
		for x in tam:
			var uu := float(x) / tam
			var vv := float(y) / tam
			# Domain warping: as fiadas deixam de ser perfeitamente retas (pedra cortada à mão)
			var w := irr * 0.04
			var ux := uu + (em(warp_x, x, y, tam) - 0.5) * w
			var vy := vv + (em(warp_y, x, y, tam) - 0.5) * w * 0.7
			var c := cor
			var sombra := 0.0
			match tipo:
				"rocha":
					var r := _rocha(ux, vy, s, p.get("pedras", 7), p.get("junta_pedra", 0.16))
					c = cor * lerpf(1.0, r.tom, contraste * 2.2)
					sombra = r.borda
				"lajota":
					var l := _rocha(ux, vy, s, p.get("pedras", 10), p.get("junta_pedra", 0.10))
					c = cor * lerpf(1.0, l.tom, contraste * 1.4)
					sombra = l.borda * 1.2
				"terra":
					# Grão fino e pouca mancha: o que se repete a cada ladrilho não pode ter desenho.
					c = cor * (0.80 + 0.40 * em(grao, x, y, tam)) * (0.94 + 0.12 * em(manchas, x, y, tam))
				"reboco":
					# Reboco com remendos caídos: onde a máscara cede, aparece a alvenaria por baixo
					var caiu := smoothstep(0.52 - des * 0.22, 0.62 - des * 0.22, em(manchas, x, y, tam))
					var t := _tijolo(ux, vy, s, fiadas, colunas, junta, irr)
					var sob: Color = p.get("cor_sob", Color(0.33, 0.25, 0.21)) * lerpf(1.0, t.tom, contraste)
					c = (cor * lerpf(1.0, em(grao, x, y, tam) + 0.5, contraste * 0.7)).lerp(sob, caiu)
					sombra = maxf(t.borda * caiu, caiu * 0.35)
				_:
					var tj := _tijolo(ux, vy, s, fiadas, colunas, junta, irr)
					c = cor * lerpf(1.0, tj.tom, contraste)
					sombra = tj.borda
					if tj.falta > 0.0:      # tijolo que caiu: um rebaixo, não um vazio
						c = c.lerp(cor_junta * 1.6, tj.falta * des * 0.75)
						sombra = maxf(sombra, tj.falta * des)
			# Junta e quinas: a sombra pintada é o que dá relevo sem normal map
			c = c.lerp(cor_junta, clampf(sombra, 0.0, 1.0))
			# Grão fino por cima de tudo
			c *= 0.90 + 0.20 * em(grao, x, y, tam)
			# Encardido de baixa frequência, bem de leve: forte demais vira mancha de sombra sobreposta
			c *= 0.96 + 0.08 * em(manchas, x, y, tam)
			img.set_pixel(x, y, c)
	return img


## Uma fiada de tijolos/silhares. Devolve {tom, borda, falta}.
static func _tijolo(uu: float, vv: float, s: int, fiadas: int, colunas: int, junta: float, irr: float) -> Dictionary:
	# posmod: a fiada de cima do ladrilho é a MESMA da de baixo do ladrilho seguinte (o domain
	# warping empurra vv para fora de [0,1) nas bordas). Sem isto, a emenda vira uma linha.
	var alt := vv * fiadas
	var linha := posmod(floori(alt), fiadas)
	var desloc := 0.5 if linha % 2 == 1 else 0.0
	# Largura do tijolo varia por fiada: nem toda fiada tem o mesmo corte
	var n_col := maxi(2, colunas + int(round((dado(linha, 7, s) - 0.5) * 2.0 * irr * 2.0)))
	var ux := fposmod(uu + desloc / float(n_col), 1.0)
	var col := floori(ux * n_col)
	var fu := ux * n_col - col
	var fv := alt - floorf(alt)
	var ju := junta * float(n_col) / 4.0
	var jv := junta * float(fiadas) / 8.0
	# Distância à borda do tijolo (0 na junta, 1 no meio)
	var d := minf(minf(fu, 1.0 - fu) / maxf(ju, 0.001), minf(fv, 1.0 - fv) / maxf(jv, 0.001))
	var borda := 1.0 - smoothstep(0.0, 1.0, d)
	var tom := 0.60 + 0.80 * dado(linha, col, s)
	# Raro de propósito: a textura se repete a cada poucos metros, e um buraco preto frequente
	# desenha uma grade regular na parede inteira.
	var falta := 1.0 if dado(linha, col, s + 999) > 0.975 else 0.0
	return {"tom": tom, "borda": borda, "falta": falta}


## Células de Voronoi: pedra bruta, irregular, sem fiada nenhuma. Devolve {tom, borda}.
static func _rocha(uu: float, vv: float, s: int, pedras: int, junta := 0.16) -> Dictionary:
	var cx := floori(uu * pedras)
	var cy := floori(vv * pedras)
	var d1 := 9.0
	var d2 := 9.0
	var dono := 0
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var gx := cx + ox
			var gy := cy + oy
			# Ladrilhável: a semente da célula usa o índice dado a volta inteira
			var sx := (float(gx) + dado(posmod(gx, pedras), posmod(gy, pedras), s)) / pedras
			var sy := (float(gy) + dado(posmod(gx, pedras), posmod(gy, pedras), s + 5)) / pedras
			var d := Vector2(uu - sx, vv - sy).length()
			if d < d1:
				d2 = d1
				d1 = d
				dono = posmod(gx, pedras) * 31 + posmod(gy, pedras)
			elif d < d2:
				d2 = d
	var aresta := (d2 - d1) * pedras            # 0 na fronteira entre duas células
	# A junta é uma linha: escura por inteiro até `junta`*0,55 e só então sobe para a pedra. Com um
	# smoothstep a partir de zero, cada pedra ganhava um halo escuro largo que parecia sombra.
	return {"tom": 0.58 + 0.84 * dado(dono, 3, s),
		"borda": 1.0 - smoothstep(junta * 0.55, junta, aresta)}
