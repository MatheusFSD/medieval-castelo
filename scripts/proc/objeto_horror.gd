class_name ObjetoHorror
extends RefCounted
## Clima Fear & Hunger, parte 1: forca (patíbulo com corda), gaiola de ferro suspensa num poste (gibbet) e
## estaca de empalamento (poste com argolas). Pelourinho e pira ficam em ObjetoSuplicio.


## Laço fechado de segmentos retos (argola/nó de forca): `n` hastes finas formando um círculo em plano `xf`.
static func argola(m: MalhaProc.Malha, centro: Vector3, R: float, r: float, n: int, basis: Basis, cor: Color) -> void:
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		FormaUtil.haste(m, centro + basis * (Vector3(cos(a0), sin(a0), 0) * R), centro + basis * (Vector3(cos(a1), sin(a1), 0) * R), r, r, 3, cor, cor, false)


## Forca: plataforma de tábuas sobre 4 pés (com alçapão aberto e escada), poste, braço com escora e a corda
## com o laço. largura = vão do braço, altura = altura total, profundidade = plataforma. Desgaste: tábuas faltando,
## braço quebrado, corda curta sem laço.
static func forca(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var d: float = q.profundidade
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var hp := 0.55
	var pw := w * 0.95
	var nb := 6
	var m: MalhaProc.Malha = P.madeira
	var falta_alcapao := rng.randi_range(2, 3)
	for k in nb:
		var z := -d * 0.5 + (float(k) + 0.5) * d / float(nb)
		if k == falta_alcapao or (de > 0.4 and rng.randf() < de * 0.25):
			continue
		FormaUtil.caixa(m, FormaUtil.xf(Vector3(rng.randf_range(-1.0, 1.0) * ir * 0.03, hp - 0.035, z), Vector3(0, rng.randf_range(-1.0, 1.0) * ir * 0.03, 0)),
			Vector3(pw, 0.07, d / float(nb) * 0.92), ObjetoCor.madeira(pal, rng, de), {"rng": rng, "jitter": 0.01})
	if rng.randf() < 0.7:                      # a tampa do alçapão pende de uma dobradiça, aberta
		var zt := -d * 0.5 + (float(falta_alcapao) + 0.5) * d / float(nb)
		FormaUtil.caixa(m, Transform3D(Basis(Vector3.BACK, 1.1), Vector3(-0.1, hp - 0.3, zt)), Vector3(0.75, 0.05, d / float(nb) * 0.9), ObjetoCor.madeira(pal, rng, de))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			FormaUtil.tabua(m, FormaUtil.xf(Vector3(float(sx) * (pw * 0.5 - 0.1), -0.05, float(sz) * (d * 0.5 - 0.1))), hp, 0.15, 0.15, ObjetoCor.madeira(pal, rng, de))
	for k in 3:                                # escada na frente
		FormaUtil.caixa(m, FormaUtil.xf(Vector3(-pw * 0.5 - 0.2 - float(k) * 0.28, (hp * float(3 - k)) / 3.0 * 0.5, d * 0.3)),
			Vector3(0.28, hp * float(3 - k) / 3.0, 0.5), ObjetoCor.madeira(pal, rng, de), {"rng": rng, "jitter": 0.02})
	var px := pw * 0.5 - 0.22
	var cp := ObjetoCor.madeira(pal, rng, de)
	var ya := h - 0.22
	var dois := rng.randf() < 0.4               # variante: dois postes ligados por uma travessa, duas cordas
	var xr := px - w * 0.5
	var xs := [xr]
	FormaUtil.tabua(m, Transform3D(Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.03), Vector3(px, hp - 0.06, 0)), h - hp + 0.06, 0.24, 0.24, cp)
	if dois:
		var px2 := -px
		FormaUtil.tabua(m, Transform3D(Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.03), Vector3(px2, hp - 0.06, 0)), h - hp + 0.06, 0.24, 0.24, cp)
		FormaUtil.viga(m, Vector3(px + 0.2, ya, 0), Vector3(px2 - 0.2, ya - 0.03 - ir * 0.05, 0), 0.16, 0.2, cp, {"quebra": 0.2 if de > 0.6 else 0.0, "rng": rng})
		xr = -px * 0.45
		xs = [xr, px * 0.45]
	else:
		var xa := px - (w * 0.85 if rng.randf() > de * 0.3 else w * 0.55)
		FormaUtil.viga(m, Vector3(px + 0.1, ya, 0), Vector3(xa, ya - 0.04 - ir * 0.05, 0), 0.16, 0.2, cp, {"quebra": 0.3 if xa > px - w * 0.7 else 0.0, "rng": rng})
		FormaUtil.viga(m, Vector3(px, ya - 0.85, 0), Vector3(px - 0.75, ya - 0.1, 0), 0.1, 0.12, cp)           # escora
	var yn := hp + 1.95 + rng.randf_range(-0.1, 0.1)
	var sway := rng.randf_range(-1.0, 1.0) * ir * 0.12
	var pal_c: Color = (pal.corda as Color) * 0.75
	for i in xs.size():
		var x: float = xs[i]
		var yi := yn + (0.0 if i == 0 else rng.randf_range(0.2, 0.7))      # a segunda corda pode estar cortada, mais curta
		FormaUtil.tubo(P.ferro, PackedVector3Array([Vector3(x, ya - 0.1, 0), Vector3(x + sway * 0.4, (ya + yi) * 0.5, 0), Vector3(x + sway, yi, 0)]),
			PackedFloat32Array([0.03, 0.025, 0.025]), 3, pal_c, pal_c * 0.9)
		if de < 0.75 and (i == 0 or rng.randf() < 0.5):          # nó e laço
			argola(P.ferro, Vector3(x + sway, yi - 0.13, 0), 0.12, 0.022, 6, Basis(Vector3.UP, rng.randf() * PI), pal_c)
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, hp * 0.5, 0), Vector3(pw, hp, d))}


## Gaiola de ferro (gibbet) pendurada por corrente num braço no alto de um poste: barras chatas em 4 níveis com
## perfil de corpo (cabeça, ombros, quadril, pés), aros, tampa em cone, e um corpo embrulhado lá dentro.
## Desgaste: barras faltando (abertura), poste inclinado.
static func gaiola(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var n := clampi(int(q.detalhes), 6, 12)
	var cf := ObjetoCor.ferro(pal, rng)
	var cw := ObjetoCor.madeira(pal, rng, de)
	var inc := rng.randf_range(-1.0, 1.0) * (ir * 0.05 + de * 0.04)
	FormaUtil.tabua(P.madeira, FormaUtil.xf(Vector3(0, -0.1, 0)), h + 0.1, 0.22, 0.22, cw, {"quebra": 0.1, "rng": rng})
	var arm := w * 0.55
	var ya := h - 0.18
	FormaUtil.viga(P.madeira, Vector3(0, ya, 0), Vector3(arm, ya - 0.03, 0), 0.14, 0.16, cw)
	FormaUtil.viga(P.madeira, Vector3(0, ya - 0.8, 0), Vector3(arm * 0.5, ya - 0.05, 0), 0.09, 0.11, cw)
	for k in 3:                                # pedras calçando o pé do poste
		var a := TAU * (float(k) + rng.randf_range(0.0, 0.5)) / 3.0
		FormaUtil.caixa(P.pedra, FormaUtil.xf(Vector3(cos(a) * 0.3, 0.13, sin(a) * 0.3), Vector3(0, rng.randf() * TAU, 0)), Vector3(0.35, 0.28, 0.3) * rng.randf_range(0.8, 1.1),
			ObjetoCor.pedra(pal, rng), {"rng": rng, "jitter": 0.12})
	var topo := ya - 0.62
	var hc := minf(1.85, topo - 0.9)
	var fx := [1.0, 0.86, 0.6, 0.3, 0.0]
	var rs := [0.1, 0.24, 0.29, 0.22, 0.1]
	var cx := arm
	var C := ObjetoCor.partes()                # a gaiola balança na corrente: gira em torno do ponto de prendimento
	FormaUtil.tubo(C.ferro, PackedVector3Array([Vector3(cx, ya - 0.08, 0), Vector3(cx, ya - 0.36, 0), Vector3(cx, topo + 0.1, 0)]),
		PackedFloat32Array([0.018, 0.018, 0.018]), 3, cf, cf)
	var ang0 := rng.randf() * TAU
	var aberta := rng.randi_range(0, n - 1)
	var larg := TAU / float(n) * 0.5
	for k in n:                                # barras chatas (fita de dupla face) subindo pelos 4 níveis
		if de > 0.35 and ((k - aberta + n) % n) < int(de * 3.5):
			continue
		var a := ang0 + TAU * float(k) / float(n)
		var aneis := []
		for j in 5:
			var y := topo - hc * (1.0 - float(fx[j]))
			var r: float = rs[j] * (1.0 + (0.1 if k % 2 == 0 else 0.0) * ir)
			var c := Vector3(cx + sin(a) * r, y, cos(a) * r)
			var t := Vector3(cos(a), 0, -sin(a)) * 0.012
			aneis.append(PackedVector3Array([c - t, c + t]))
		FormaUtil.solido(C.ferro, aneis, cf, false, false)
	for j in 4:                                # aros
		var y := topo - hc * (1.0 - float(fx[j + 1]))
		var r: float = float(rs[j + 1]) + 0.01
		FormaUtil.solido(C.ferro, [FormaUtil.anel_poly(y - 0.02, n, r, r, ang0), FormaUtil.anel_poly(y + 0.02, n, r, r, ang0)], cf * 0.9, false, false, FormaUtil.xf(Vector3(cx, 0, 0)))
	FormaUtil.solido(C.ferro, [FormaUtil.anel_poly(topo, n, rs[0], rs[0], ang0), PackedVector3Array([Vector3(0, topo + 0.12, 0)])], cf, false, false, FormaUtil.xf(Vector3(cx, 0, 0)))
	FormaUtil.solido(C.ferro, [FormaUtil.anel_poly(topo - hc, n, rs[4], rs[4], ang0)], cf, true, false, FormaUtil.xf(Vector3(cx, 0, 0)))
	var corpo: Color = Color(0.24, 0.22, 0.19) * rng.randf_range(0.85, 1.15)     # o corpo embrulhado em trapos
	var op := {"rng": rng, "ruido": null, "amp": 0.25, "achatar": 0.8, "sub": 0}
	FormaUtil.blob(C.ferro, Vector3(cx, topo - 0.2, 0), Vector3(0.12, 0.13, 0.12), corpo * 0.7, corpo, op)
	FormaUtil.blob(C.ferro, Vector3(cx, topo - 0.62, 0), Vector3(0.21, 0.36, 0.15), corpo * 0.7, corpo, op)
	FormaUtil.blob(C.ferro, Vector3(cx, topo - 1.35, 0), Vector3(0.14, 0.38, 0.12), corpo * 0.7, corpo, op)
	var swing := Transform3D(Basis.IDENTITY, Vector3(cx, ya - 0.08, 0)) * Transform3D(Basis(Vector3.RIGHT, rng.randf_range(-1.0, 1.0) * (0.05 + ir * 0.18)) * Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * (0.05 + ir * 0.18)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -Vector3(cx, ya - 0.08, 0))
	ObjetoConjunto.transformar_partes(C, swing)
	for k in C:
		FormaUtil.anexar(P[k], C[k])
	var giro := Transform3D(Basis(Vector3.BACK, inc), Vector3.ZERO)
	ObjetoConjunto.transformar_partes(P, giro)
	return {"partes": P, "col": ObjetoConjunto.pontos_cilindro(Vector3.ZERO, giro * Vector3(0, h, 0), 0.14, 8)}


## Estaca de empalamento: 1-3 postes de ponta afiada (tortos, alturas diferentes), abraçadeiras de ferro, argolas
## penduradas, pedras calçando o pé; às vezes uma travessa com correntes e uma caveira na ponta. Desgaste: mais
## tortos, argola caída no chão, topo lascado.
static func estaca(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var h: float = q.altura
	var n := 1 + int(rng.randf() < 0.5) + int(rng.randf() < 0.25)
	var r := float(q.largura) * 0.2 + 0.05
	var cf := ObjetoCor.ferro(pal, rng)
	for s in n:
		var off := Vector3.ZERO if n == 1 else Vector3((float(s) - float(n - 1) * 0.5) * 0.85 + rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.25, 0.25))
		_poste(P, pal, rng, off, h * (1.0 if s == 0 else rng.randf_range(0.65, 0.95)), r * rng.randf_range(0.85, 1.05), q, s == 0 and rng.randf() < 0.55)
	if n == 1 and rng.randf() < 0.5:           # travessa lashed com correntes pendendo
		var cw := ObjetoCor.madeira(pal, rng, float(q.desgaste))
		var yb := h * 0.78
		FormaUtil.viga(P.madeira, Vector3(-0.55, yb, 0), Vector3(0.55, yb + rng.randf_range(-0.06, 0.06), 0), 0.07, 0.09, cw)
		for sx in [-1.0, 1.0]:
			var x: float = float(sx) * 0.42
			FormaUtil.tubo(P.ferro, PackedVector3Array([Vector3(x, yb - 0.04, 0), Vector3(x + 0.02, yb - 0.3, 0.02), Vector3(x, yb - 0.55, 0)]),
				PackedFloat32Array([0.014, 0.014, 0.014]), 3, cf, cf)
			argola(P.ferro, Vector3(x, yb - 0.62, 0), 0.07, 0.014, 6, Basis(Vector3.UP, rng.randf() * PI), cf * 1.1)
	return {"partes": P, "col": ObjetoConjunto.pontos_cilindro(Vector3.ZERO, Vector3(0, h, 0), r * 1.1, 6)}


static func _poste(P: Dictionary, pal: Dictionary, rng: RandomNumberGenerator, off: Vector3, h: float, r: float, q: Dictionary, caveira: bool) -> void:
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var cw := ObjetoCor.madeira(pal, rng, de)
	var cf := ObjetoCor.ferro(pal, rng)
	var inc := Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * (0.04 + ir * 0.12 + de * 0.08)) * Basis(Vector3.RIGHT, rng.randf_range(-1.0, 1.0) * (0.03 + ir * 0.1))
	var xf := Transform3D(inc, off + Vector3(0, -0.1, 0))
	var punta := PackedVector3Array([Vector3(0, h, 0)])
	if de > 0.5 and rng.randf() < de * 0.6:
		punta = FormaUtil.anel_poly(h - 0.15, 6, r * 0.55, r * 0.55)
	FormaUtil.solido(P.madeira, [FormaUtil.anel_poly(0.0, 6, r * 1.15, r * 1.15), FormaUtil.anel_poly(h * 0.5, 6, r, r),
		FormaUtil.anel_poly(h - 0.4, 6, r * 0.8, r * 0.8), punta], [cw * 0.7, cw, cw * 1.05, cw * 1.1], false, punta.size() > 1, xf)
	var nb := rng.randi_range(1, 3)
	for k in nb:
		var y := h * (0.2 + 0.28 * float(k)) + rng.randf_range(-0.05, 0.05)
		var rr := lerpf(r * 1.1, r * 0.82, y / h) + 0.012
		FormaUtil.solido(P.ferro, [FormaUtil.anel_poly(y - 0.035, 6, rr, rr), FormaUtil.anel_poly(y + 0.035, 6, rr, rr)], cf, false, false, xf)
		if rng.randf() < 0.6:
			var pos := xf * Vector3(rr + 0.07, y - 0.02, 0)
			var ang := Basis(Vector3.UP, rng.randf() * 0.5)
			if k == 0 and de > 0.4 and rng.randf() < de:     # argola caída no chão
				pos = off + Vector3(r + 0.25, 0.03, rng.randf_range(-0.2, 0.2))
				ang = Basis(Vector3.RIGHT, PI * 0.5)
			argola(P.ferro, pos, 0.075, 0.016, 6, ang, cf * 1.1)
	for k in 3:                                # pedras calçando
		var a := TAU * (float(k) + rng.randf_range(0.0, 0.6)) / 3.0
		FormaUtil.caixa(P.pedra, FormaUtil.xf(off + Vector3(cos(a) * (r + 0.12), 0.1, sin(a) * (r + 0.12)), Vector3(0, rng.randf() * TAU, 0)),
			Vector3(0.28, 0.22, 0.26) * rng.randf_range(0.8, 1.15), ObjetoCor.pedra(pal, rng), {"rng": rng, "jitter": 0.12})
	if caveira:                                # cabeça espetada na ponta
		var osso := Color(0.5, 0.47, 0.4) * rng.randf_range(0.85, 1.1)
		FormaUtil.blob(P.ferro, xf * Vector3(0, h - 0.04, 0), Vector3(0.1, 0.12, 0.11), osso * 0.7, osso,
			{"rng": rng, "ruido": null, "amp": 0.2, "achatar": 0.7, "sub": 0})
