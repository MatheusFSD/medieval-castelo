class_name ObjetoMadeira
extends RefCounted
## Cerca, barricada (cavalo de frisa) e paliçada. largura = comprimento do módulo (x), altura = altura das
## estacas, profundidade = espessura / abertura. Cada um devolve {"partes", "col"}.


## Cerca: estacas desiguais (largura de tábua, ponta afiada) + 2 travessas atrás. O módulo tem comprimento
## = largura e as estacas ficam nas posições (i+0.5)/n, então módulos lado a lado mantêm o passo.
## Desgaste: estacas partidas (topo lascado), caídas no chão, sumidas; travessa quebrada com a ponta no chão.
static func cerca(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var n := clampi(int(q.detalhes), 3, 16)
	var passo := w / float(n)
	var esp := 0.06 + float(q.profundidade) * 0.1
	for i in n:
		var x := -w * 0.5 + (float(i) + 0.5) * passo + rng.randf_range(-1.0, 1.0) * ir * passo * 0.12
		var hi := h * (1.0 - rng.randf() * ir * 0.35)
		var sw := passo * rng.randf_range(0.62, 0.78)
		var c := ObjetoCor.madeira(pal, rng, de)
		var r := rng.randf()
		if r < de * 0.16:                      # caída: deitada no chão, de largura para cima
			var ang := (1.0 if rng.randf() < 0.5 else -1.0) * (PI * 0.5 + rng.randf_range(-0.08, 0.08))
			FormaUtil.tabua(P.madeira, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, ang),
				Vector3(x, sw * 0.45, rng.randf_range(0.0, 0.3))), hi * 0.8, sw, esp, c, {"quebra": 0.25, "rng": rng})
		elif r < de * 0.3:                     # partida: toco com topo lascado
			FormaUtil.tabua(P.madeira, FormaUtil.xf(Vector3(x, 0, 0)), hi * rng.randf_range(0.25, 0.55), sw, esp, c, {"quebra": 0.4, "rng": rng})
		elif r < de * 0.36:
			continue
		else:
			var tilt := Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.08) * Basis(Vector3.RIGHT, rng.randf_range(-1.0, 1.0) * ir * 0.05)
			FormaUtil.tabua(P.madeira, Transform3D(tilt, Vector3(x, -0.02, 0)), hi, sw, esp, c,
				{"ponta": minf(0.15, hi * 0.2), "segs": 2, "empeno": rng.randf_range(-1.0, 1.0) * ir * 0.02})
	for k in 2:                                # travessas atrás das estacas
		var y := h * (0.3 if k == 0 else 0.72)
		var zr := -(esp * 0.5 + 0.03)
		var c := ObjetoCor.madeira(pal, rng, de)
		if k == 1 and rng.randf() < de * 0.7:  # quebrada: um pedaço fica no poste, o outro pende até o chão
			var xb := rng.randf_range(-0.2, 0.3) * w
			FormaUtil.viga(P.madeira, Vector3(-w * 0.5 - 0.02, y, zr), Vector3(xb, y - 0.05, zr), 0.05, 0.09, c, {"quebra": 0.3, "rng": rng})
			FormaUtil.viga(P.madeira, Vector3(w * 0.5 + 0.02, y, zr), Vector3(xb + 0.15, 0.07, zr - 0.04), 0.05, 0.09, c, {"quebra": 0.3, "rng": rng})
		else:
			FormaUtil.viga(P.madeira, Vector3(-w * 0.5 - 0.02, y, zr), Vector3(w * 0.5 + 0.02, y + rng.randf_range(-0.03, 0.03) * ir, zr),
				0.05, 0.09, c, {"segs": 3, "empeno": rng.randf_range(-1.0, 1.0) * ir * 0.03})
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, h * 0.45, 0), Vector3(w, h * 0.9, 0.2))}


## Cavalo de frisa: uma viga horizontal atravessada por X de estacas pontiagudas nas duas pontas (bipirâmides),
## com tábuas pregadas de um X ao outro. A inclinação das estacas vem de altura x profundidade.
static func barricada(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var theta := clampf(atan(float(q.profundidade) / h), 0.35, 0.85)
	var largo := h / cos(theta)
	var yc := h * 0.5
	var nx := clampi(int(q.detalhes) / 3 + rng.randi_range(-1, 1), 2, 5)
	var ths := []                              # cada X tem a sua abertura e a sua guinada
	var sk := []
	for i in nx:
		ths.append(clampf(theta * rng.randf_range(0.8, 1.25), 0.3, 0.95))
		sk.append(rng.randf_range(-1.0, 1.0) * (0.1 + ir * 0.5))
	var xs := []
	for i in nx:
		xs.append(lerpf(-w * 0.5 * 0.8, w * 0.5 * 0.8, float(i) / float(nx - 1)) + rng.randf_range(-1.0, 1.0) * ir * 0.05)
	var cv := ObjetoCor.madeira(pal, rng, de)
	FormaUtil.haste(P.madeira, Vector3(-w * 0.5, yc, 0), Vector3(w * 0.5, yc + rng.randf_range(-1.0, 1.0) * ir * 0.04, 0), 0.085, 0.075, 6, cv, cv)
	var partida := rng.randi_range(0, nx * 2 - 1) if de > 0.5 else -1
	for i in nx:
		for s in 2:
			var sg := 1.0 if s == 0 else -1.0
			var th: float = ths[i]
			var dir := Vector3(0, cos(th), sg * sin(th)).rotated(Vector3.UP, float(sk[i]))
			var cen := Vector3(xs[i], yc, 0)
			var L := h / cos(th)                      # a ponta de baixo toca o chão; a de cima varia
			var a := cen - dir * (L * 0.5)
			var b := cen + dir * (L * 0.5 * rng.randf_range(0.72, 1.05))
			if i * 2 + s == partida:           # estaca partida: perde a ponta de cima
				b = cen + dir * (L * 0.28)
			var c := ObjetoCor.madeira(pal, rng, de)
			var r := rng.randf_range(0.05, 0.065)
			var xf := FormaUtil.xf_entre(a, b)
			var ll := a.distance_to(b)
			var topo_l := PackedVector3Array([Vector3(0, ll, 0)]) if i * 2 + s != partida else FormaUtil.anel_poly(ll, 5, r * 0.8, r * 0.8)
			FormaUtil.solido(P.madeira, [PackedVector3Array([Vector3.ZERO]), FormaUtil.anel_poly(ll * 0.14, 5, r, r),
				FormaUtil.anel_poly(ll * 0.86, 5, r, r), topo_l], [c * 0.8, c, c, c * 0.8], false, i * 2 + s == partida, xf)
	for i in nx - 1:                           # tábuas pregadas de um X ao outro
		for k in 2:
			if rng.randf() < de * 0.3:
				continue
			var y := h * (0.78 if k == 0 else 0.42)
			var z := (y - yc) * tan(float(ths[i])) + 0.085
			var solta := rng.randf() < de * 0.5   # uma ponta solta pende
			FormaUtil.viga(P.madeira, Vector3(xs[i], y, z), Vector3(xs[i + 1], y - (0.35 if solta else rng.randf_range(0.0, 0.05)), z + (0.05 if solta else 0.0)),
				0.03, 0.15, ObjetoCor.madeira(pal, rng, de), {"quebra": 0.15 if solta else 0.0, "rng": rng})
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, h * 0.45, 0), Vector3(w, h * 0.9, float(q.profundidade)))}


## Paliçada curta: toras redondas encostadas, topo afiado, amarradas por 2 travessas. Desgaste: toras partidas
## (topo lascado, mais baixas), caídas ou sumidas.
static func palicada(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var n := clampi(int(q.detalhes), 4, 18)
	var passo := w / float(n)
	var rb := passo * 0.5 * rng.randf_range(0.9, 1.0)
	for i in n:
		var x := -w * 0.5 + (float(i) + 0.5) * passo
		var hi := h * rng.randf_range(0.8, 1.0) * (1.0 - ir * 0.15)
		var c := ObjetoCor.madeira(pal, rng, de)
		var r := rng.randf()
		var tilt := Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * (0.03 + ir * 0.1)) * Basis(Vector3.RIGHT, rng.randf_range(-1.0, 1.0) * (0.03 + ir * 0.08))
		if r < de * 0.1:                       # caída: deitada à frente
			var giro := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)) * Basis(Vector3.RIGHT, PI * 0.5)
			FormaUtil.cilindro(P.madeira, Transform3D(giro, Vector3(x, rb * 0.9, rb + 0.1)), 5, rb, rb, hi * 0.8, c, c, false, true)
		elif r < de * 0.3:                     # partida
			var hq := hi * rng.randf_range(0.3, 0.6)
			var topo := FormaUtil.anel_poly(hq, 5, rb * 0.9, rb * 0.9)
			for k in topo.size():
				topo[k] = topo[k] + Vector3(0, rng.randf_range(-0.1, 0.12) * hq, 0)
			FormaUtil.solido(P.madeira, [FormaUtil.anel_poly(0.0, 5, rb, rb), topo], [c * 0.8, c], false, true, Transform3D(tilt, Vector3(x, -0.03, 0)))
		elif r < de * 0.36:
			continue
		else:
			FormaUtil.solido(P.madeira, [FormaUtil.anel_poly(0.0, 5, rb, rb), FormaUtil.anel_poly(hi * 0.8, 5, rb * 0.94, rb * 0.94),
				PackedVector3Array([Vector3(0, hi, 0)])], [c * 0.8, c, c * 1.1], false, false, Transform3D(tilt, Vector3(x, -0.03, 0)))
	for k in 2:
		var y := h * (0.28 if k == 0 else 0.62)
		FormaUtil.viga(P.madeira, Vector3(-w * 0.5, y, -rb - 0.035), Vector3(w * 0.5, y + rng.randf_range(-0.03, 0.03) * ir, -rb - 0.035),
			0.06, 0.08, ObjetoCor.madeira(pal, rng, de))
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, h * 0.45, 0), Vector3(w, h * 0.9, rb * 2.0 + 0.1))}


## GUARDA-CORPO: o parapeito de MADEIRA de uma ponte ou de um passadiço. Não é cerca nem paliçada —
## aquelas cercam e defendem, e por isso têm a estaca em pé e a ponta afiada. Esta serve para não
## cair, e o que conta nela é o CORRIMÃO: uma linha horizontal contínua, que é o que desenha a beira
## da ponte contra o vazio. Se a linha some, a ponte volta a parecer um chão qualquer.
##
## Módulo de comprimento `largura`, com os prumos em (i+0,5)/n — dois módulos lado a lado mantêm o
## passo, e a emenda dos corrimões cai no meio de um vão, onde não se repara.
##
## Desgaste: prumo partido, prumo sumido e, de vez em quando, um ROMBO — um prumo arrancado com as
## duas pernas de corrimão ao lado dele penduradas no vazio. O rombo é o que conta a história: é por
## ali que alguém foi. A colisão ignora o rombo de propósito (ver `col` no fim).
static func guarda_corpo(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var n := clampi(int(q.detalhes), 2, 12)
	var passo := w / float(n)
	var esp: float = 0.08 + float(q.profundidade) * 0.3   # espessura do prumo (z local)
	var zr := -(esp * 0.5 + 0.045)                        # os corrimões correm atrás dos prumos
	var y_alto := h - 0.07
	var y_meio := h * 0.44
	# O rombo cai num prumo do MEIO: arrancado na ponta, o módulo deixa de emendar com o vizinho.
	var rombo := -1
	if n >= 4 and rng.randf() < de * 0.8:
		rombo = rng.randi_range(1, n - 2)

	var xs := PackedFloat32Array([-w * 0.5])              # pontas dos vãos de corrimão
	var de_pe := []                                       # os prumos que sobraram de pé
	for i in n:
		var x := -w * 0.5 + (float(i) + 0.5) * passo + rng.randf_range(-1.0, 1.0) * ir * passo * 0.07
		xs.append(x)
		var c := ObjetoCor.madeira(pal, rng, de)
		var tombo := Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.09)
		if i == rombo:
			continue                                      # arrancado: nem toco sobrou
		var r := rng.randf()
		if r < de * 0.18:                                 # partido: toco com o topo lascado
			FormaUtil.tabua(P.madeira, Transform3D(tombo, Vector3(x, -0.02, 0)),
				h * rng.randf_range(0.3, 0.6), 0.14, esp, c, {"quebra": 0.45, "rng": rng})
			continue
		FormaUtil.tabua(P.madeira, Transform3D(tombo, Vector3(x, -0.03, 0)), h, 0.14, esp, c,
			{"segs": 2, "empeno": rng.randf_range(-1.0, 1.0) * ir * 0.015})
		de_pe.append(x)
	xs.append(w * 0.5)

	# Corrimão e travessa, vão a vão entre prumos: assim o rombo abre um buraco de verdade.
	for k in xs.size() - 1:
		var caiu: bool = rombo >= 0 and (k == rombo or k == rombo + 1)
		for y: float in [y_alto, y_meio]:
			var c := ObjetoCor.madeira(pal, rng, de)
			var grosso: bool = is_equal_approx(y, y_alto)
			var la: float = 0.10 if grosso else 0.07
			var ea: float = 0.12 if grosso else 0.08
			var a := Vector3(xs[k], y, zr)
			var b := Vector3(xs[k + 1], y + rng.randf_range(-0.02, 0.02) * ir, zr)
			if caiu:
				if not grosso:
					continue                              # a travessa de baixo some junto
				# A perna que sobrou fica presa no prumo e pende para o vazio
				var preso: bool = k == rombo
				var fixo: Vector3 = a if preso else b
				var solto: Vector3 = b if preso else a
				FormaUtil.viga(P.madeira, fixo, fixo.lerp(solto, 0.55) + Vector3(0, -h * 0.5, zr * 0.6),
					la, ea, c, {"quebra": 0.4, "rng": rng})
				continue
			FormaUtil.viga(P.madeira, a, b, la, ea, c,
				{"segs": 3, "empeno": rng.randf_range(-1.0, 1.0) * ir * 0.025})

	# Mão-francesa: escora diagonal num prumo ou outro. É o que diz que isto foi construído e não
	# empilhado — e é a única diagonal da peça, então a silhueta ganha com ela.
	if int(q.complexidade) >= 2:
		for x: float in de_pe:
			if rng.randf() > 0.34:
				continue
			var lado := 1.0 if rng.randf() < 0.5 else -1.0
			FormaUtil.viga(P.madeira, Vector3(x + lado * passo * 0.5, 0.02, zr),
				Vector3(x, y_alto - 0.12, zr), 0.06, 0.08, ObjetoCor.madeira(pal, rng, de))

	# A COLISÃO ATRAVESSA O ROMBO. O buraco é para se ver, não para se cair: quem anda na ponte é
	# contido pelo módulo inteiro, porque do outro lado não há chão nenhum e uma queda pelo vão
	# seria um fim de jogo sem aviso. Ver é a história; cair seria uma armadilha.
	return {"partes": P, "enterro": 0.02,
		"col": ObjetoConjunto.pontos_caixa(Vector3(0, h * 0.5, zr * 0.5), Vector3(w, h, esp + 0.22))}
