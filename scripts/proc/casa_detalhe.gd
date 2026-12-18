class_name CasaDetalhe
extends RefCounted
## Elementos que não são parede nem telha: chaminés de pedra atravessando o telhado, lucarnas (águas-furtadas),
## interior da ruína (piso, laje), entulho ao pé das paredes e vigas caídas apoiadas. Tudo toca outra
## peça ou o chão.


static func construir(o: CasaObra) -> void:
	_chamines(o)
	_lucarnas(o)
	if o.p.tipo == "capela":
		_espadana(o)
	if o.d >= 0.4:
		_interior(o)
	if o.d >= 0.35:
		_entulho(o)
	if o.ruina > 0.0:
		_vigas_caidas(o)


## Chaminé: fuste desde o chão (dentro da casa) até acima da cumeeira, boca alargada e escura.
static func _chamines(o: CasaObra) -> void:
	var v: Dictionary = o.vols[0]
	var g: Dictionary = v.g
	for k in int(o.p.chamine):
		var sinal := 1.0 if (k == 0) == (o.re.randf() < 0.6) else -1.0
		var uc: float = sinal * (g.L * 0.5 - 0.85)
		var wc: float = o.re.randf_range(-0.35, 0.35) if v.tel != "meia_agua" else (-0.4 if v.alta.dot((g.xf as Transform3D).basis.z) < 0.0 else 0.4) * g.S * 0.3
		var topo: float = CasaTelhado.y_cume(v) + 0.95
		var xf := Transform3D((g.xf as Transform3D).basis, (g.xf as Transform3D) * Vector3(uc, 0.0, wc))
		var cp: Color = o.cor("pedra", 0.05).darkened(0.18)
		ConstrucaoUtil.caixa(o.pedra, Transform3D(xf.basis, xf.origin + Vector3(0, topo * 0.5, 0)), Vector3(0.85, topo, 0.85), cp, ConstrucaoUtil.BAIXO | ConstrucaoUtil.CIMA)
		ConstrucaoUtil.caixa(o.pedra, Transform3D(xf.basis, xf.origin + Vector3(0, topo - 0.12, 0)), Vector3(1.08, 0.24, 1.08), cp.lightened(0.08), ConstrucaoUtil.BAIXO | ConstrucaoUtil.CIMA)
		var ta := xf.origin + Vector3(0, topo - 0.02, 0)
		var b := xf.basis
		ConstrucaoUtil.quad(o.madeira, ta + b * Vector3(-0.38, 0, -0.38), ta + b * Vector3(0.38, 0, -0.38), ta + b * Vector3(0.38, 0, 0.38),
			ta + b * Vector3(-0.38, 0, 0.38), o.pal.vao, Vector3.UP)


static func _lucarnas(o: CasaObra) -> void:
	if o.cpx < 1 or o.ruina > 0.4:
		return
	for v in o.vols:
		if v.tel != "duas_aguas" and v.tel != "mansarda":
			continue
		var g: Dictionary = v.g
		var xf: Transform3D = g.xf
		var s: float = g.S
		var sw := 1.0 if (xf.basis.z.z > 0.5 or xf.basis.z.x > 0.5) else -1.0       # lado voltado para +Z / +X do mundo
		var quant := clampi(int(g.L / 3.2), 0, 2 + o.cpx)
		quant = mini(quant, o.cpx + (1 if o.p.tipo == "taverna" else 0))
		for i in quant:
			var uc: float = (-g.L * 0.5 + (i + 1) * g.L / (quant + 1)) + o.re.randf_range(-0.25, 0.25)
			_lucarna(o, v, g, sw, uc)


## Lucarna "de parede": a frente sai do plano da parede do último andar; o telhado dela é uma empena que
## penetra no telhado principal. Montada em coordenadas locais do telhado e levada ao mundo por g.xf.
static func _lucarna(o: CasaObra, v: Dictionary, g: Dictionary, sw: float, uc: float) -> void:
	var xf: Transform3D = g.xf
	var s: float = g.S
	var yt: float = g.ytop
	var wd := 1.3
	var y_e := yt + 1.35 if v.tel == "duas_aguas" else yt + 1.2
	var y_g := y_e + wd * 0.5 * 0.95
	var wp := sw * s * 0.5                                  # w do plano da parede
	var a_e := _a_em(g, sw, y_e) + 0.12
	var a_g := _a_em(g, sw, y_g) + 0.12
	var cor_r: Color = o.cor("reboco", 0.05)
	var cm: Color = o.cor("madeira", 0.08)
	# Frente (reboco com janelinha recuada) vista de fora, em coordenadas do mundo.
	var n_l := Vector3(0, 0, sw)
	var u_l := Vector3(sw, 0, 0)
	var org := xf * Vector3(uc - sw * wd * 0.5, yt - 0.06, wp)
	var nm := xf.basis * n_l
	var um := xf.basis * u_l
	var jan := {"u0": wd * 0.5 - 0.27, "u1": wd * 0.5 + 0.27, "v0": 0.4, "v1": 1.08, "prof": 0.16, "lado": cm.darkened(0.1), "fundo": o.pal.vao,
		"malha_lado": o.madeira, "malha_fundo": o.madeira}
	ConstrucaoUtil.painel(o.reboco, org, um, nm, wd, y_e - yt + 0.06, [jan], cor_r)
	ConstrucaoUtil.viga(o.madeira, ConstrucaoUtil.ponto(org, um, 0.2, 1.2), ConstrucaoUtil.ponto(org, um, wd - 0.2, 1.2), nm, 0.13, 0.07, cm, false)
	ConstrucaoUtil.viga(o.madeira, ConstrucaoUtil.ponto(org, um, 0.2, 0.34), ConstrucaoUtil.ponto(org, um, wd - 0.2, 0.34), nm, 0.1, 0.1, cm)
	var base_e := org + Vector3(0, y_e - yt + 0.06, 0)
	ConstrucaoUtil.tri(o.reboco, base_e, ConstrucaoUtil.ponto(base_e, um, wd, 0.0), ConstrucaoUtil.ponto(base_e, um, wd * 0.5, y_g - y_e), cor_r, nm)
	# Bochechas (triângulos verticais) e águas do telhadinho.
	for lado in [-1.0, 1.0]:
		var ub: float = uc + lado * wd * 0.5
		var p0 := xf * Vector3(ub, yt - 0.06, wp)
		var p1 := xf * Vector3(ub, y_e, wp)
		var p2 := xf * Vector3(ub, y_e, wp - sw * a_e)
		ConstrucaoUtil.tri(o.reboco, p0, p1, p2, cor_r.darkened(0.1), xf.basis * Vector3(lado, 0, 0))
		var ue: float = uc + lado * (wd * 0.5 + 0.14)
		var f0 := xf * Vector3(ue, y_e - 0.04, wp + sw * 0.22)
		var f1 := xf * Vector3(uc, y_g + 0.05, wp + sw * 0.22)
		var f2 := xf * Vector3(uc, y_g, wp - sw * a_g)
		var f3 := xf * Vector3(ue, y_e, wp - sw * a_e)
		ConstrucaoUtil.quad(o.telha, f0, f1, f2, f3, o.cor("telha", 0.1), (f1 - f0).cross(f3 - f0).normalized() * (1.0 if (f1 - f0).cross(f3 - f0).y > 0.0 else -1.0))
		ConstrucaoUtil.quad(o.madeira, f0, f0 - Vector3(0, 0.12, 0), f1 - Vector3(0, 0.12, 0), f1, cm.darkened(0.1), nm)


## Distância para dentro (a partir do plano da parede) em que o telhado principal atinge a altura y.
static func _a_em(g: Dictionary, sw: float, y: float) -> float:
	var s: float = g.S
	var a := 0.0
	while a < s * 0.5:
		if CasaTelhado._y_em(g.perfil, sw * (s * 0.5 - a)) >= y:
			return a
		a += 0.05
	return s * 0.5


## Piso de terra e laje do último andar (o que se vê dentro de uma ruína).
static func _interior(o: CasaObra) -> void:
	for v in o.vols:
		var r := CasaPlanta.fp(v, 0).grow(-0.1)
		var cs: Color = (o.pal.vao as Color).lerp(o.pal.madeira, 0.5)
		ConstrucaoUtil.quad(o.madeira, Vector3(r.position.x, 0.05, r.position.y), Vector3(r.end.x, 0.05, r.position.y), Vector3(r.end.x, 0.05, r.end.y),
			Vector3(r.position.x, 0.05, r.end.y), cs, Vector3.UP)
		if o.ruina > 0.0 and v.n >= 2:
			var r2 := CasaPlanta.fp(v, v.n - 1).grow(-0.1)
			var y: float = (v.n - 1) * v.h
			ConstrucaoUtil.quad(o.madeira, Vector3(r2.position.x, y, r2.position.y), Vector3(r2.end.x, y, r2.position.y), Vector3(r2.end.x, y, r2.end.y),
				Vector3(r2.position.x, y, r2.end.y), o.cor("madeira", 0.1).darkened(0.3), Vector3.UP)


## Entulho: pedras, lajes de telha e tábuas jogadas ao pé das paredes e dentro da casa, todas apoiadas no chão.
static func _entulho(o: CasaObra) -> void:
	var quant := roundi(lerpf(2.0, 13.0, clampf((o.d - 0.35) / 0.6, 0.0, 1.0)) + o.ruina * 5.0)
	for i in quant:
		var v: Dictionary = o.vols[o.re.randi() % o.vols.size()]
		var r := CasaPlanta.fp(v, 0)
		var pos := Vector3.ZERO
		var lado := o.re.randi() % 4
		var t := o.re.randf()
		var fora := o.re.randf_range(-0.9, 1.3)
		match lado:
			0:
				pos = Vector3(r.position.x + t * r.size.x, 0, r.end.y + fora)
			1:
				pos = Vector3(r.position.x + t * r.size.x, 0, r.position.y - fora)
			2:
				pos = Vector3(r.end.x + fora, 0, r.position.y + t * r.size.y)
			_:
				pos = Vector3(r.position.x - fora, 0, r.position.y + t * r.size.y)
		var tipo := o.re.randf()
		var tmp := ConstrucaoUtil.nova()
		var yaw := o.re.randf() * TAU
		var inc := Vector3(o.re.randf_range(-0.2, 0.2), 0, o.re.randf_range(-0.25, 0.25))
		var destino: MalhaProc.Malha = o.pedra
		if tipo < 0.55:
			var tam := Vector3(o.re.randf_range(0.25, 0.6), o.re.randf_range(0.15, 0.38), o.re.randf_range(0.2, 0.5))
			ConstrucaoUtil.caixa_base(tmp, Vector3.ZERO, tam, yaw, ConstrucaoUtil.variar(o.cor("pedra", 0.06), o.rc, 0.14), 0, inc)
		elif tipo < 0.78:
			destino = o.telha
			ConstrucaoUtil.caixa_base(tmp, Vector3.ZERO, Vector3(o.re.randf_range(0.5, 0.9), 0.07, o.re.randf_range(0.4, 0.7)), yaw, o.cor("telha", 0.1), 0, inc * 0.6)
		else:
			destino = o.madeira
			ConstrucaoUtil.caixa_base(tmp, Vector3.ZERO, Vector3(o.re.randf_range(0.9, 1.7), 0.1, 0.16), yaw, o.cor("madeira", 0.12), 0, inc * 0.5)
		var ymin := 1e9
		for q in tmp.v:
			ymin = minf(ymin, q.y)
		ConstrucaoUtil.anexar(destino, tmp, Transform3D(Basis.IDENTITY, pos + Vector3(0, -ymin - 0.02, 0)))


## Vigas caídas: de um ponto da face da parede ao chão, a alguns metros.
static func _vigas_caidas(o: CasaObra) -> void:
	for i in 2 + int(o.ruina * 3.0):
		var v: Dictionary = o.vols[o.re.randi() % o.vols.size()]
		var lado := o.re.randi() % 4
		var rf := CasaParede.ref(v, 0, lado)
		var n: Vector3 = CasaPlanta.LADOS[lado]
		var org: Vector3 = rf.o
		var u: Vector3 = rf.u
		var topo := org + u * o.re.randf_range(0.8, rf.L - 0.8) + n * 0.12 + Vector3(0, (v.n - 1) * v.h + v.h * 0.5 + 0.2, 0)
		var pe := topo + n * o.re.randf_range(1.5, 2.6) + u * o.re.randf_range(-0.6, 0.6)
		pe.y = 0.1
		ConstrucaoUtil.barra(o.madeira, pe, topo, 0.15, 0.2, o.cor("madeira", 0.12).darkened(0.1))


## Espadana (campanário de empena) da capela: bloco de pedra sobre a cumeeira, junto à empena da frente, com vão negro e capelo.
static func _espadana(o: CasaObra) -> void:
	var v: Dictionary = o.vols[0]
	var g: Dictionary = v.g
	var xf: Transform3D = g.xf
	var y_c: float = CasaTelhado.y_cume(v)
	var u0: float = g.L * 0.5 - 0.15
	var alt := 2.0
	var base := y_c - 0.9
	var cp: Color = o.cor("pedra", 0.05).lightened(0.05)
	var c0 := xf * Vector3(u0, base + alt * 0.5, 0.0)
	ConstrucaoUtil.caixa(o.pedra, Transform3D(xf.basis, c0), Vector3(0.65, alt, 1.5), cp, ConstrucaoUtil.BAIXO | ConstrucaoUtil.CIMA)
	for lado in [-1.0, 1.0]:
		var c := xf * Vector3(u0 + lado * 0.335, base + alt * 0.62, 0.0)
		var dx := xf.basis * Vector3(0, 0, 0.26)
		var dy := Vector3(0, 0.5, 0)
		ConstrucaoUtil.quad(o.madeira, c - dx - dy, c + dx - dy, c + dx + dy, c - dx + dy, o.pal.vao, xf.basis * Vector3(lado, 0, 0))
	var cima := xf * Vector3(u0, base + alt, 0.0)
	var perfil := PackedVector2Array([Vector2(-0.95, 0.0), Vector2(0.95, 0.0), Vector2(0.0, 0.7)])
	var pf := Transform3D(Basis(xf.basis * Vector3(0, 0, 1), Vector3.UP, xf.basis * Vector3(1, 0, 0)), cima)
	ConstrucaoUtil.prisma(o.pedra, perfil, pf, 0.95, o.cor("pedra", 0.05).darkened(0.1))
