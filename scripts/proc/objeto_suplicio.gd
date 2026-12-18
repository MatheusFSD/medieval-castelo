class_name ObjetoSuplicio
extends RefCounted
## Clima Fear & Hunger, parte 2: pelourinho (tronco de suplício: duas tábuas furadas entre 2 postes, a de cima
## aberta na dobradiça) e pira (fogueira apagada de troncos carbonizados em círculo de pedras).


## Pelourinho, por seed: (a) tronco de suplício: 2 postes, tábua de baixo e de cima com 2-4 furos (a de cima gira
## numa dobradiça e fica aberta), trinco de ferro, às vezes laje de pedra no pé; (b) picota: pilar grosso sobre base
## redonda de pedra, abraçadeira com argola e corrente que cai até um grilhão no chão.
static func pelourinho(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var d: float = q.profundidade
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var cw := ObjetoCor.madeira(pal, rng, de)
	var cf := ObjetoCor.ferro(pal, rng)
	var m: MalhaProc.Malha = P.madeira
	if rng.randf() < 0.3:                      # picota
		var hp := h * 1.3
		FormaUtil.cilindro(P.pedra, FormaUtil.xf(Vector3(0, -0.02, 0)), 8, 0.62, 0.5, 0.2, ObjetoCor.pedra(pal, rng) * 0.7, ObjetoCor.pedra(pal, rng))
		FormaUtil.tabua(m, Transform3D(Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.06), Vector3(0, 0.12, 0)), hp, 0.28, 0.28, cw,
			{"quebra": 0.1 if de > 0.5 else 0.0, "rng": rng})
		var yr := hp * 0.62
		FormaUtil.solido(P.ferro, [FormaUtil.anel_poly(yr - 0.04, 4, 0.2, 0.2, PI * 0.25), FormaUtil.anel_poly(yr + 0.04, 4, 0.2, 0.2, PI * 0.25)], cf, false, false)
		ObjetoHorror.argola(P.ferro, Vector3(0.26, yr, 0), 0.08, 0.018, 6, Basis(Vector3.UP, 0.0), cf * 1.1)
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		FormaUtil.tubo(P.ferro, PackedVector3Array([Vector3(0.34, yr, 0), dir * 0.65 + Vector3(0, 0.45, 0), dir * 1.0 + Vector3(0, 0.12, 0), dir * 1.3 + Vector3(0, 0.03, 0.1)]),
			PackedFloat32Array([0.014, 0.014, 0.014, 0.014]), 3, cf, cf)
		ObjetoHorror.argola(P.ferro, dir * 1.35 + Vector3(0, 0.04, 0.1), 0.09, 0.016, 6, Basis(Vector3.RIGHT, PI * 0.5), cf)
		return {"partes": P, "col": ObjetoConjunto.pontos_cilindro(Vector3.ZERO, Vector3(0, hp, 0), 0.4, 8)}
	if rng.randf() < 0.7:
		FormaUtil.caixa(P.pedra, FormaUtil.xf(Vector3(0, 0.07, 0)), Vector3(w + 0.7, 0.14, d + 0.8), ObjetoCor.pedra(pal, rng) * 0.9, {"rng": rng, "jitter": 0.04})
	for sx in [-1.0, 1.0]:
		FormaUtil.tabua(m, Transform3D(Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.04), Vector3(float(sx) * (w * 0.5 + 0.07), 0.12, 0)),
			h, 0.14, 0.2, ObjetoCor.madeira(pal, rng, de), {"ponta": 0.0, "quebra": 0.08 if de > 0.5 else 0.0, "rng": rng})
	var yb := 0.12 + h * 0.5
	var hb := 0.1
	var nf := rng.randi_range(2, 4)
	var limites := [-w * 0.5]
	for i in nf:                               # furos igualmente espaçados; a tábua é o que sobra entre eles
		var xf_ := lerpf(-w * 0.3, w * 0.3, float(i) / float(nf - 1))
		limites.append(xf_ - 0.075)
		limites.append(xf_ + 0.075)
	limites.append(w * 0.5)
	for k in nf + 1:                           # tábua de baixo
		var x0: float = limites[k * 2]
		var x1: float = limites[k * 2 + 1]
		if rng.randf() < de * 0.1:
			continue
		FormaUtil.caixa(m, FormaUtil.xf(Vector3((x0 + x1) * 0.5, yb, 0)), Vector3(x1 - x0, hb, d), ObjetoCor.madeira(pal, rng, de), {"rng": rng, "jitter": 0.01})
	var tampa := MalhaProc.Malha.new()
	for k in nf + 1:
		var x0: float = limites[k * 2]
		var x1: float = limites[k * 2 + 1]
		FormaUtil.caixa(tampa, FormaUtil.xf(Vector3((x0 + x1) * 0.5, yb + hb, 0)), Vector3(x1 - x0, hb, d), ObjetoCor.madeira(pal, rng, de), {"rng": rng, "jitter": 0.01})
	var dob := Vector3(-w * 0.5, yb + hb * 0.5, 0)      # a de cima gira em torno da dobradiça
	var abre := 0.3 + de * 0.5 + rng.randf_range(0.0, 0.35)
	tampa.transformar(Transform3D(Basis.IDENTITY, dob) * Transform3D(Basis(Vector3.BACK, abre), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -dob))
	FormaUtil.anexar(m, tampa)
	FormaUtil.caixa(P.ferro, FormaUtil.xf(Vector3(-w * 0.5 - 0.02, yb + hb * 0.5, d * 0.5 + 0.01)), Vector3(0.14, 0.2, 0.015), cf)      # dobradiça
	FormaUtil.caixa(P.ferro, FormaUtil.xf(Vector3(w * 0.5 + 0.02, yb + hb * 0.5, d * 0.5 + 0.01)), Vector3(0.12, 0.16, 0.015), cf * 1.2)   # trinco
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, h * 0.5, 0), Vector3(w + 0.5, h, d + 0.3))}


## Pira apagada: círculo de pedras, cinzas escuras e troncos carbonizados em cone (tipi) que, com o desgaste,
## desabam e ficam deitados atravessados sobre as cinzas.
static func pira(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var R := (float(q.largura) + float(q.profundidade)) * 0.25
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var ns := clampi(int(q.detalhes) - 1, 5, 11)
	for k in ns:                               # círculo de pedras
		var a := TAU * (float(k) + rng.randf_range(-0.2, 0.2)) / float(ns)
		FormaUtil.caixa(P.pedra, FormaUtil.xf(Vector3(cos(a) * R, 0.1, sin(a) * R), Vector3(0, rng.randf() * TAU, 0)),
			Vector3(0.3, 0.2, 0.26) * rng.randf_range(0.8, 1.2), ObjetoCor.pedra(pal, rng) * 0.85, {"rng": rng, "jitter": 0.12})
	FormaUtil.leque(P.ferro, Vector3(0, 0.03, 0), FormaUtil.anel_poly(0.03, 8, R * 0.85, R * 0.85, rng.randf() * TAU), Color(0.13, 0.12, 0.11))
	if rng.randf() < 0.4:                      # cabana: camadas de toras cruzadas, a de cima desabada
		for l in 3:
			for i in 3:
				var c := ObjetoCor.queimar(ObjetoCor.madeira(pal, rng, de), rng.randf_range(0.75, 0.95))
				var y := 0.06 + float(l) * 0.115
				var sd := (float(i) - 1.0) * R * 0.3
				var alinha := Vector3(1, 0, 0) if l % 2 == 0 else Vector3(0, 0, 1)
				var lado := Vector3(alinha.z, 0, alinha.x) * sd
				var a := lado - alinha * R * 0.55 + Vector3(0, y, 0)
				var b := lado + alinha * R * 0.55 + Vector3(0, y, 0)
				if l == 2 and rng.randf() < 0.5 + de * 0.4:
					b = lado + alinha.rotated(Vector3.UP, rng.randf_range(-0.8, 0.8)) * R * 0.5 + Vector3(0, 0.06, 0)
					a.y = y - 0.02
				FormaUtil.haste(P.madeira, a, b, rng.randf_range(0.05, 0.07), rng.randf_range(0.045, 0.065), 5, c * 0.8, c * 1.2)
		return {"partes": P, "col": ObjetoConjunto.pontos_cilindro(Vector3.ZERO, Vector3(0, h * 0.4, 0), R * 0.9, 8)}
	var nl := clampi(int(q.detalhes), 4, 14)
	for k in nl:
		var a := float(k) * 2.4 + rng.randf_range(-0.3, 0.3)
		var rr := R * rng.randf_range(0.45, 0.8)
		var c := ObjetoCor.queimar(ObjetoCor.madeira(pal, rng, de), rng.randf_range(0.75, 0.95))
		var base := Vector3(cos(a) * rr, 0.05, sin(a) * rr)
		var punta: Vector3
		if rng.randf() < de * 0.55:           # desabou: deitado, atravessando as cinzas
			base.y = 0.07
			punta = Vector3(-cos(a) * rr * rng.randf_range(0.2, 0.8), 0.1 + rng.randf() * 0.12, -sin(a) * rr * rng.randf_range(0.2, 0.8))
		else:
			punta = Vector3(rng.randf_range(-1.0, 1.0) * 0.1, h * rng.randf_range(0.75, 1.0), rng.randf_range(-1.0, 1.0) * 0.1)
		FormaUtil.haste(P.madeira, base, punta, rng.randf_range(0.05, 0.075), rng.randf_range(0.035, 0.055), 5, c * 0.8, c * 1.2)
	return {"partes": P, "col": ObjetoConjunto.pontos_cilindro(Vector3.ZERO, Vector3(0, h * 0.6, 0), R * 0.9, 8)}
