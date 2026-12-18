class_name ObjetoEntulho
extends RefCounted
## Madeira caída e restos: monte de tábuas soltas, viga caída/encostada e estrutura danificada. Tudo repousa
## no chão ou em outra peça (as pontas se apoiam na altura do que está embaixo).


## Altura do topo do que já está no chão perto de p (grade de 10 cm).
static func _topo(grade: Dictionary, p: Vector3, raio := 0.08) -> float:
	var t := 0.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			t = maxf(t, grade.get(Vector2i(int(floor((p.x + dx * raio) / 0.1)), int(floor((p.z + dz * raio) / 0.1))), 0.0))
	return t


static func _marcar(grade: Dictionary, p: Vector3, meia: float) -> void:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := Vector2i(int(floor((p.x + dx * meia) / 0.1)), int(floor((p.z + dz * meia) / 0.1)))
			grade[k] = maxf(grade.get(k, 0.0), p.y)


## Monte de tábuas soltas: cada tábua vai de uma ponta a outra apoiada na altura do que está embaixo (grade de
## alturas), então nenhuma flutua; as "apoiadas" encostam uma ponta no ponto mais alto do monte. Desgaste: lascadas.
static func tabuas(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var d: float = q.profundidade
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var grade := {}
	var alto := Vector3.ZERO
	for i in clampi(int(q.detalhes), 2, 18):
		var comp := clampf(w * rng.randf_range(0.55, 0.95), 0.45, 1.8)
		var lw := rng.randf_range(0.11, 0.2)
		var yaw := rng.randf_range(-1.0, 1.0) * (0.3 + ir * 1.1)
		var dir := Vector3(cos(yaw), 0, sin(yaw))
		var cen := Vector3(rng.randf_range(-1.0, 1.0) * w * 0.3, 0, rng.randf_range(-1.0, 1.0) * d * 0.3)
		var a := cen - dir * comp * 0.5
		var b := cen + dir * comp * 0.5
		if i > 1 and rng.randf() < 0.3 + de * 0.3:
			b = Vector3(alto.x, 0, alto.z)
			a = b - dir * comp
		var ya := _topo(grade, a) + 0.015
		var yb := _topo(grade, b) + 0.015
		var ym := _topo(grade, (a + b) * 0.5) + 0.015
		var sobe := maxf(0.0, ym - (ya + yb) * 0.5)
		a.y = ya + sobe
		b.y = yb + sobe
		FormaUtil.viga(P.madeira, a, b, lw, 0.03, ObjetoCor.madeira(pal, rng, de),
			{"quebra": 0.25 if rng.randf() < de * 0.5 else 0.0, "rng": rng})
		for t in 8:
			var p := a.lerp(b, float(t) / 7.0)
			p.y += 0.02
			_marcar(grade, p, lw * 0.5)
			if p.y > alto.y:
				alto = p
	return {"partes": P}


## Viga grossa caída: reta no chão, encostada num monte de pedras (uma ponta no alto) ou partida em duas,
## sempre com a ponta lascada. largura = comprimento, profundidade/altura = seção.
static func viga(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var L: float = q.largura
	var sd: float = q.profundidade
	var sh: float = q.altura
	var ir: float = q.irregularidade
	var c := ObjetoCor.madeira(pal, rng, float(q.desgaste)) * 0.8
	var var_ := rng.randi_range(0, 2)
	var ceu := {"quebra": 0.22, "rng": rng, "segs": 3, "empeno": rng.randf_range(-1.0, 1.0) * ir * 0.04}
	if var_ == 0:
		FormaUtil.viga(P.madeira, Vector3(-L * 0.5, sh * 0.5, 0), Vector3(L * 0.5, sh * 0.5 + rng.randf_range(0.0, 0.1) * ir, rng.randf_range(-0.1, 0.1) * ir), sd, sh, c, ceu)
	elif var_ == 1:
		var alt_pilha := sh * rng.randf_range(1.4, 2.2) + 0.2
		var bx := L * 0.5 * 0.85
		var n_ped := 2 + int(alt_pilha / 0.35)
		for k in n_ped:
			var y := 0.17 + float(k) * 0.3
			FormaUtil.caixa(P.pedra, FormaUtil.xf(Vector3(bx + rng.randf_range(-0.12, 0.12), y, rng.randf_range(-0.12, 0.12)), Vector3(0, rng.randf() * TAU, 0)),
				Vector3(0.5, 0.34, 0.45) * rng.randf_range(0.8, 1.1), ObjetoCor.pedra(pal, rng), {"rng": rng, "jitter": 0.1})
		var topo := 0.17 + float(n_ped - 1) * 0.3 + 0.17
		FormaUtil.viga(P.madeira, Vector3(-L * 0.5, sh * 0.5, 0), Vector3(bx, topo + sh * 0.5, 0), sd, sh, c, ceu)
	else:
		var xb := L * rng.randf_range(-0.15, 0.15)
		FormaUtil.viga(P.madeira, Vector3(-L * 0.5, sh * 0.5, 0), Vector3(xb, sh * 0.5, 0), sd, sh, c, ceu)
		FormaUtil.viga(P.madeira, Vector3(xb + 0.12, sh * 0.5 + 0.02, 0.35), Vector3(L * 0.5, sh * 0.5, 0.75 + ir * 0.3), sd, sh, c * 0.92,
			{"quebra": 0.0, "segs": 2})
		for k in 3:                            # lascas no chão
			FormaUtil.viga(P.madeira, Vector3(xb + rng.randf_range(0.0, 0.5), 0.02, rng.randf_range(0.1, 0.4)),
				Vector3(xb + rng.randf_range(0.0, 0.5) + 0.25, 0.02, rng.randf_range(0.1, 0.4) + 0.1), 0.06, 0.03, c * 0.9)
	return {"partes": P}


## Resto de construção: 2-3 vigas de pé enegrecidas (topo lascado), travessas que pendem de um poste e
## terminam APOIADAS num monte de entulho (tábuas e pedras) ao pé.
static func estrutura(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var d: float = q.profundidade
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var np := clampi(int(q.detalhes) / 3 + rng.randi_range(-1, 0), 2, 3)
	var topos := []
	var px := []
	for i in np:
		var x := lerpf(-w * 0.5, w * 0.5, float(i) / float(np - 1)) + rng.randf_range(-1.0, 1.0) * ir * 0.15
		var z := rng.randf_range(-1.0, 1.0) * d * 0.3
		var hi := h * (1.0 if i == 0 else rng.randf_range(0.55, 0.95))
		var sec := rng.randf_range(0.26, 0.36)
		var c := ObjetoCor.queimar(ObjetoCor.madeira(pal, rng, de), rng.randf_range(0.5, 0.85))
		FormaUtil.tabua(P.madeira, Transform3D(Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.07) * Basis(Vector3.UP, rng.randf() * 0.5),
			Vector3(x, -0.05, z)), hi, sec, sec, c, {"quebra": 0.22, "rng": rng, "cor_topo": c * 1.4})
		topos.append(Vector3(x, hi * 0.9, z))
		px.append(Vector3(x, 0, z))
	var monte := (px[0] as Vector3).lerp(px[np - 1], 0.5) + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(0.2, 0.5) * d)
	if rng.randf() < 0.55:                     # restos de um muro de pedra baixo entre os dois primeiros postes
		var x0: float = px[0].x
		var x1: float = px[1].x
		var nm := rng.randi_range(3, 5)
		for k in nm:
			var xm := lerpf(x0, x1, (float(k) + 0.5) / float(nm))
			FormaUtil.caixa(P.pedra, FormaUtil.xf(Vector3(xm, 0.15, px[0].z * 0.5 + px[1].z * 0.5), Vector3(0, rng.randf_range(-0.2, 0.2), 0)),
				Vector3(absf(x1 - x0) / float(nm) * 1.05, 0.3 * rng.randf_range(0.8, 1.2) * (0.5 if k == nm - 1 and de > 0.5 else 1.0), 0.4), ObjetoCor.pedra(pal, rng), {"rng": rng, "jitter": 0.08})
	# pedras do entulho (algumas empilhadas)
	var nped := 4 + int(de * 3.0)
	for k in nped:
		var base := monte + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.4, 0.4))
		var tam := Vector3(rng.randf_range(0.2, 0.45), rng.randf_range(0.16, 0.3), rng.randf_range(0.2, 0.4))
		var y := tam.y * 0.5 - 0.02
		if k >= 3:                             # sobe numa pedra de baixo
			y += 0.25
			base = monte + Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.2, 0.2))
		FormaUtil.caixa(P.pedra, FormaUtil.xf(Vector3(base.x, y, base.z), Vector3(0, rng.randf() * TAU, 0)), tam, ObjetoCor.pedra(pal, rng), {"rng": rng, "jitter": 0.12})
	# travessas quebradas: pendem do poste e apoiam a outra ponta no monte
	for i in np - 1:
		var a: Vector3 = topos[i]
		var cb := ObjetoCor.queimar(ObjetoCor.madeira(pal, rng, de), 0.6)
		var fim := monte + Vector3(rng.randf_range(-0.3, 0.3), 0.5, rng.randf_range(-0.2, 0.2))
		FormaUtil.viga(P.madeira, a, fim, 0.12, 0.16, cb, {"quebra": 0.3, "rng": rng})
	for k in 3:                                # tábuas apoiadas no monte e no chão
		var cen := monte + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.5, 0.5))
		var dir := Vector3(cos(rng.randf() * TAU), 0, sin(rng.randf() * TAU))
		FormaUtil.viga(P.madeira, cen + dir * 0.6 + Vector3(0, 0.03, 0), cen - dir * 0.6 + Vector3(0, 0.45 if k == 0 else 0.1, 0), 0.15, 0.03,
			ObjetoCor.queimar(ObjetoCor.madeira(pal, rng, de), 0.4), {"quebra": 0.2, "rng": rng})
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, h * 0.4, 0), Vector3(w + 0.3, h * 0.8, d + 0.4))}
