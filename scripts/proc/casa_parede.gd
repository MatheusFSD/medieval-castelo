class_name CasaParede
extends RefCounted
## Paredes da casa. Para cada volume, andar e lado, acha os TRECHOS visíveis (o que não está dentro de outro
## volume nem coincide com a parede de um volume anterior), sorteia vãos nos "vãos de grade" alinhados entre
## andares (janelas nunca cortam prumos nem cunhais), e monta: painel com vãos recuados, alvenaria no
## térreo (CasaAlvenaria), enxaimel nos andares de cima (CasaEnxaimel), vigas e mísulas do balanço,
## empenas e, na ruína, o topo quebrado com a face interna.
## Trecho = {v, f, lado, o (início da parede inteira, no chão do andar), u, n, L (parede inteira), s0, s1, porta}.

const LADOS := CasaPlanta.LADOS


## Frame da parede completa (v, andar f, lado): origem esquerda vista de fora, direção u, normal n, comprimento.
static func ref(v: Dictionary, f: int, lado: int) -> Dictionary:
	var r := CasaPlanta.fp(v, f)
	var y0: float = f * v.h
	match lado:
		0:
			return {"o": Vector3(r.position.x, y0, r.end.y), "u": Vector3(1, 0, 0), "L": r.size.x}
		1:
			return {"o": Vector3(r.end.x, y0, r.position.y), "u": Vector3(-1, 0, 0), "L": r.size.x}
		2:
			return {"o": Vector3(r.end.x, y0, r.end.y), "u": Vector3(0, 0, -1), "L": r.size.y}
	return {"o": Vector3(r.position.x, y0, r.position.y), "u": Vector3(0, 0, 1), "L": r.size.y}


static func _na_borda(r: Rect2, p: Vector3, n: Vector3) -> bool:
	if n.z > 0.5:
		return absf(p.z - r.end.y) < 0.02 and p.x > r.position.x and p.x < r.end.x
	if n.z < -0.5:
		return absf(p.z - r.position.y) < 0.02 and p.x > r.position.x and p.x < r.end.x
	if n.x > 0.5:
		return absf(p.x - r.end.x) < 0.02 and p.z > r.position.y and p.z < r.end.y
	return absf(p.x - r.position.x) < 0.02 and p.z > r.position.y and p.z < r.end.y


static func _coberto(o: CasaObra, v: Dictionary, f: int, p: Vector3, n: Vector3) -> bool:
	var q := Vector2(p.x + n.x * 0.06, p.z + n.z * 0.06)
	for w in o.vols:
		if w.id == v.id or w.n <= f:
			continue
		var rw := CasaPlanta.fp(w, f)
		if rw.grow(-0.01).has_point(q):
			return true
		if w.id < v.id and _na_borda(rw, p, n):
			return true
	return false


static func _intervalos(o: CasaObra, v: Dictionary, f: int, lado: int) -> Array:
	var rf := ref(v, f, lado)
	var org: Vector3 = rf.o
	var u: Vector3 = rf.u
	var n: Vector3 = LADOS[lado]
	var cortes := [0.0, rf.L]
	for w in o.vols:
		if w.id == v.id:
			continue
		var rw := CasaPlanta.fp(w, f)
		for c in ([rw.position.x, rw.end.x] if absf(u.x) > 0.5 else [rw.position.y, rw.end.y]):
			var s: float = ((c - org.x) * u.x) if absf(u.x) > 0.5 else ((c - org.z) * u.z)
			if s > 0.05 and s < rf.L - 0.05:
				cortes.append(s)
	cortes.sort()
	var r := []
	for k in cortes.size() - 1:
		var a: float = cortes[k]
		var b: float = cortes[k + 1]
		if b - a < 0.05 or _coberto(o, v, f, org + u * (a + b) * 0.5, n):
			continue
		if not r.is_empty() and absf(r[-1][1] - a) < 0.01:
			r[-1][1] = b
		else:
			r.append([a, b])
	return r.filter(func(iv): return iv[1] - iv[0] >= 0.7)


static func construir(o: CasaObra) -> void:
	var segs: Array = []
	for v in o.vols:
		for f in v.n:
			for lado in 4:
				var rf := ref(v, f, lado)
				for iv in _intervalos(o, v, f, lado):
					segs.append({"v": v, "f": f, "lado": lado, "o": rf.o, "u": rf.u, "n": LADOS[lado], "L": rf.L,
						"s0": iv[0], "s1": iv[1], "porta": -1})
	CasaExtras.planejar(o)
	_portas(o, segs)
	for s in segs:
		_trecho(o, s)
		if s.has("porta_pos") and s.f == 1 and s.v.id == 0:
			CasaExtras.escada(o, s)
	_empenas(o, segs)
	if not o.portas_pos.is_empty():
		var d: Dictionary = o.portas_pos[0]
		var u: Vector3 = d.u * (1.0 if d.L - d.pu > d.pu else -1.0)
		if o.p.tipo == "taverna":
			CasaExtras.placa(o, d.pos, d.n, u)
		if o.p.tipo == "taverna" or o.det >= 6:
			CasaExtras.barris(o, d.pos, d.n, u)


## Vãos de grade de um trecho: centros (coordenada local) dos vãos possíveis, igualmente espaçados.
static func slots(o: CasaObra, ls: float) -> Array:
	var margem := 0.8
	var uso := ls - 2.0 * margem
	if uso < 0.9:
		return []
	var k := maxi(1, roundi(uso / lerpf(3.5, 2.3, float(o.p.janelas))))
	var r := []
	for i in k:
		r.append(margem + (i + 0.5) * uso / k)
	return r


## Escolhe onde ficam as portas do térreo: a principal na frente (+Z), a segunda em outro trecho.
static func _portas(o: CasaObra, segs: Array) -> void:
	var cand := []
	for s in segs:
		if s.f == 0 and s.s1 - s.s0 >= 2.7 and slots(o, s.s1 - s.s0).size() > 0 and (s.v.id == 0 or not s.v.pedra):
			cand.append(s)
	if cand.is_empty():
		return
	var frente := cand.filter(func(s): return s.lado == 0)
	var lista := frente if not frente.is_empty() else cand
	lista.sort_custom(func(a, b): return (a.s1 - a.s0) > (b.s1 - b.s0))
	var a: Dictionary = lista[0] if o.re.randf() < 0.65 else lista[o.re.randi() % lista.size()]
	a.porta = o.re.randi() % slots(o, a.s1 - a.s0).size()
	if not o.escada.is_empty():
		var alta := segs.filter(func(s): return s.f == 1 and s.v.id == 0 and s.lado == o.escada.lado and s.s1 - s.s0 >= 3.0 and slots(o, s.s1 - s.s0).size() > 0)
		if alta.is_empty():
			o.escada = {}
		else:
			alta.sort_custom(func(x, y): return (x.s1 - x.s0) > (y.s1 - y.s0))
			var b: Dictionary = alta[0]
			b.porta = slots(o, b.s1 - b.s0).size() / 2
	if int(o.p.portas) >= 2:
		var outros := cand.filter(func(s): return s != a and (s.lado != a.lado or s.v.id != a.v.id))
		if not outros.is_empty():
			var b: Dictionary = outros[o.re.randi() % outros.size()]
			b.porta = o.re.randi() % slots(o, b.s1 - b.s0).size()


static func _trecho(o: CasaObra, s: Dictionary) -> void:
	var v: Dictionary = s.v
	var f: int = s.f
	var ls: float = s.s1 - s.s0
	var topo: bool = f == v.n - 1
	var pedra: bool = v.pedra or f == 0
	var hh: float = v.h
	if topo and v.tel == "meia_agua" and (s.n as Vector3).dot(v.alta) > 0.9:
		hh += v.g.rise
	var c := {"o": (s.o as Vector3) + (s.u as Vector3) * s.s0, "u": s.u, "n": s.n, "L": ls, "H": hh, "f": f, "pedra": pedra,
		"lado": s.lado, "v": v, "malha": o.pedra if pedra else o.reboco, "e_canto": s.s0 < 0.01, "d_canto": s.s1 > s.L - 0.01,
		"quebrado": false}
	var sl := slots(o, ls)
	var vaos: Array = []
	var pj := (0.45 + 0.4 * float(o.p.janelas)) if f == 0 else 0.86
	for k in sl.size():
		if k == s.porta:
			vaos.append(CasaVaos.porta(o, c, sl[k]))
			s["porta_pos"] = (c.o as Vector3) + (c.u as Vector3) * sl[k]
			s["porta_u"] = s.s0 + sl[k]
			if f == 0:
				o.portas_pos.append({"pos": s.porta_pos, "n": s.n, "u": s.u, "L": s.L, "pu": s.porta_u})
		elif o.re.randf() < pj * (1.0 - 0.3 * o.ruina):
			vaos.append(CasaVaos.janela(o, c, sl[k]))
	c["sl"] = sl
	var hp := hh
	var pts_topo: Array = []
	if topo and o.ruina > 0.0:
		c.quebrado = true
		pts_topo = CasaTelhado.empena(v, s.lado)
		hp = _altura_segura(hh, vaos)
		c.H = hp
	if not pedra:
		vaos.append_array(CasaEnxaimel.remendos(o, c, vaos))
	var cor: Color = o.cor("pedra" if pedra else "reboco", 0.05)
	ConstrucaoUtil.painel(c.malha, c.o, c.u, c.n, ls, hp, vaos, cor, [0.55, 1.15] if pedra else [])
	if c.quebrado:
		_topo_quebrado(o, c, s, hp, hh, pts_topo, cor)
	elif o.d >= 0.4:
		var e := 0.34
		var p0: Vector3 = c.o
		var u: Vector3 = c.u
		ConstrucaoUtil.quad(c.malha, p0 - c.n * e, p0 + u * ls - c.n * e, p0 + u * ls - c.n * e + Vector3.UP * hp, p0 - c.n * e + Vector3.UP * hp,
			cor.darkened(0.45), -(c.n as Vector3))
	if pedra:
		CasaAlvenaria.detalhes(o, c, vaos)
	else:
		CasaEnxaimel.estrutura(o, c, vaos)
	if f >= 1 and v.bal > 0.05 and s.lado < 2:
		_balanco(o, c, s)


## Altura até onde o painel inteiro vai na ruína: acima dos vãos (que sobrevivem); sem vãos, só até a cintura.
static func _altura_segura(hh: float, vaos: Array) -> float:
	var m := 0.0
	for vao in vaos:
		m = maxf(m, vao.v1)
	return minf(hh, maxf(m + 0.18, hh * 0.45))


## Topo quebrado da ruína: faixa irregular entre `hp` e a altura que a parede teria (com a empena), mais a face interna.
static func _topo_quebrado(o: CasaObra, c: Dictionary, s: Dictionary, hp: float, hh: float, pts: Array, cor: Color) -> void:
	var us := []
	var hs := []
	var ls: float = c.L
	var passos := maxi(2, ceili(ls / 0.8))
	for k in passos + 1:
		var u := ls * float(k) / passos
		var hmax := hh
		var ug: float = s.s0 + u
		for j in pts.size() - 1:
			if ug >= pts[j].x and ug <= pts[j + 1].x:
				hmax = hh + lerpf(pts[j].y, pts[j + 1].y, (ug - pts[j].x) / maxf(pts[j + 1].x - pts[j].x, 1e-3))
		var w: Vector3 = (c.o as Vector3) + (c.u as Vector3) * u
		var t := lerpf(1.0, o.tom(w * 1.3 + Vector3(0, 11, 0)), o.ruina)
		us.append(u)
		hs.append(hp + (hmax - hp) * clampf(t * 1.1 - 0.05, 0.0, 1.0))
	ConstrucaoUtil.topo_quebrado(c.malha, c.o, c.u, c.n, hp, us, hs, 0.34, cor, cor.darkened(0.35))
	ConstrucaoUtil.quad(c.malha, c.o - c.n * 0.34, (c.o as Vector3) + (c.u as Vector3) * ls - (c.n as Vector3) * 0.34,
		(c.o as Vector3) + (c.u as Vector3) * ls - (c.n as Vector3) * 0.34 + Vector3.UP * hp, (c.o as Vector3) - (c.n as Vector3) * 0.34 + Vector3.UP * hp,
		cor.darkened(0.45), -(c.n as Vector3))


## Empenas: triângulo/pentágono de parede sob o telhado nas pontas da cumeeira (uma vez por volume e lado).
static func _empenas(o: CasaObra, segs: Array) -> void:
	var feitos := {}
	for s in segs:
		var v: Dictionary = s.v
		if s.f != v.n - 1 or o.ruina > 0.0:
			continue
		var chave := "%d_%d" % [v.id, s.lado]
		if feitos.has(chave):
			continue
		feitos[chave] = true
		var pts: Array = CasaTelhado.empena(v, s.lado)
		if pts.is_empty():
			continue
		var rf := ref(v, s.f, s.lado)
		var org: Vector3 = rf.o + Vector3(0, v.h, 0)
		var poli := [Vector2(0, 0), Vector2(rf.L, 0)]
		for k in range(pts.size() - 1, -1, -1):
			poli.append(pts[k])
		var pedra: bool = v.pedra
		var cor: Color = o.cor("pedra" if pedra else "reboco", 0.05)
		ConstrucaoUtil.empena(o.pedra if pedra else o.reboco, org, rf.u, LADOS[s.lado], poli, cor)
		if not pedra:
			CasaEnxaimel.empena(o, org, rf.u, LADOS[s.lado], pts, rf.L)


## Viga de piso e mísulas sob o andar que avança sobre a rua.
static func _balanco(o: CasaObra, c: Dictionary, s: Dictionary) -> void:
	var v: Dictionary = c.v
	var d_bal: float = ((c.o as Vector3) - (ref(v, c.f - 1, s.lado).o as Vector3)).dot(c.n)
	if d_bal < 0.08:
		return
	var n: Vector3 = c.n
	var u: Vector3 = c.u
	var ls: float = c.L
	var cm := o.cor("madeira", 0.08)
	var base: Vector3 = c.o
	var xf := Transform3D(Basis(u, Vector3.UP, n), base + u * ls * 0.5 + n * 0.03 + Vector3(0, 0.0, 0))
	ConstrucaoUtil.caixa(o.madeira, xf, Vector3(ls + 0.1, 0.3, 0.42), cm, ConstrucaoUtil.BAIXO)
	var xs := [0.3, ls - 0.3]
	for k in c.sl.size() - 1:
		xs.append((c.sl[k] + c.sl[k + 1]) * 0.5)
	var cont := 0
	for x in xs:
		if cont >= (3 if s.lado == 0 else 2):
			break
		var topo_b: Vector3 = base + u * x - n * 0.08 + Vector3(0, -0.12, 0)
		var pe: Vector3 = base + u * x - n * (d_bal + 0.04) + Vector3(0, -0.95, 0)
		ConstrucaoUtil.barra(o.madeira, pe, topo_b, 0.14, 0.14, cm)
		cont += 1
