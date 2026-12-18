class_name CasaExtras
extends RefCounted
## Acessórios presos à casa: escada externa de madeira com patamar (leva a uma porta no andar de cima), placa
## de taverna pendurada num suporte de ferro, barris e caixotes ao lado da porta. Tudo apoiado no chão ou na parede.


## Sorteia se a casa tem escada externa e em qual lado (o 0 = +X ou o 1 = -X do corpo principal).
static func planejar(o: CasaObra) -> void:
	o.escada = {}
	var v0: Dictionary = o.vols[0]
	if v0.n < 2 or o.p.tipo == "capela":
		return
	var p := 0.08 + 0.06 * o.det
	if o.p.tipo == "taverna":
		p = 0.7
	if o.re.randf() < p:
		o.escada = {"lado": 2 if o.re.randf() < 0.65 else 3}


## Monta a escada a partir da porta alta já aberta no trecho `s` (s.porta_pos = centro da porta, no piso do andar 1;
## s.porta_u = posição da porta ao longo da parede inteira).
static func escada(o: CasaObra, s: Dictionary) -> void:
	var pos: Vector3 = s.porta_pos
	var n: Vector3 = s.n
	var u: Vector3 = s.u
	var h: float = o.h
	var cm := o.cor("madeira", 0.1)
	var cl := cm.lightened(0.08)
	var xf := Transform3D(Basis(u, Vector3.UP, n), pos + n * 0.65 + Vector3(0, -0.07, 0))
	ConstrucaoUtil.caixa(o.madeira, xf, Vector3(1.7, 0.14, 1.3), cl, ConstrucaoUtil.BAIXO)
	# Prumos do patamar e guarda-corpo.
	for lado in [-1.0, 1.0]:
		var pe: Vector3 = pos + n * 1.22 + u * (0.75 * lado)
		pe.y = 0.0
		ConstrucaoUtil.barra(o.madeira, pe, pe + Vector3(0, h + 0.95, 0), 0.13, 0.13, cm)
	var rail: Vector3 = pos + n * 1.22 + Vector3(0, 0.9, 0)
	ConstrucaoUtil.barra(o.madeira, rail + u * 0.75, rail - u * 0.75, 0.06, 0.08, cm)
	# Lanço paralelo à parede, descendo para o lado com mais parede.
	var pu: float = s.porta_u
	var d := u * (1.0 if (s.L - pu) >= pu else -1.0)
	var passos := roundi(h / 0.2)
	var rs := h / passos
	var td := 0.27
	var w := n * 0.5
	var topo: Vector3 = pos + n * 0.65 + d * 0.85
	for i in passos:
		var y1 := h - i * rs
		var y2 := h - (i + 1) * rs
		var a0: Vector3 = topo + d * (i * td)
		var a1: Vector3 = topo + d * ((i + 1) * td)
		var q0 := Vector3(a0.x, y2, a0.z)
		var q1 := Vector3(a1.x, y2, a1.z)
		ConstrucaoUtil.quad(o.madeira, q0 - w, q1 - w, q1 + w, q0 + w, cl, Vector3.UP)
		var r0 := Vector3(a0.x, y1, a0.z)
		ConstrucaoUtil.quad(o.madeira, r0 - w, r0 + w, q0 + w, q0 - w, cm, d)
	var fim: Vector3 = topo + d * (passos * td)
	for lado in [-1.0, 1.0]:
		var p0: Vector3 = topo + n * 0.5 * lado
		p0.y = h - 0.1
		var p1: Vector3 = fim + n * 0.5 * lado
		p1.y = 0.17
		ConstrucaoUtil.barra(o.madeira, p0, p1, 0.07, 0.3, cm)


## Placa da taverna: suporte horizontal saindo da parede e uma tábua pendurada por duas correntes.
static func placa(o: CasaObra, pos: Vector3, n: Vector3, u: Vector3) -> void:
	var cm := o.cor("madeira", 0.1)
	var ferro := Color(0.10, 0.09, 0.09)
	var y := 2.7
	var p0: Vector3 = pos + u * 1.9 + Vector3(0, y, 0) + n * 0.02
	var p1: Vector3 = p0 + n * 1.15
	ConstrucaoUtil.barra(o.madeira, p0, p1, 0.07, 0.07, ferro, true)
	ConstrucaoUtil.barra(o.madeira, p0 + Vector3(0, -0.55, 0) + n * 0.02, p1 - n * 0.02 - Vector3(0, 0.02, 0), 0.05, 0.05, ferro)
	var cs: Vector3 = p1 - n * 0.15
	for lado in [-1.0, 1.0]:
		var c0: Vector3 = cs + u * (0.3 * lado)
		ConstrucaoUtil.barra(o.madeira, c0, c0 - Vector3(0, 0.42, 0), 0.03, 0.03, ferro, true)
	var xf := Transform3D(Basis(u, Vector3.UP, n), cs - Vector3(0, 0.72, 0))
	ConstrucaoUtil.caixa(o.madeira, xf, Vector3(0.85, 0.55, 0.07), cm.lightened(0.15))
	ConstrucaoUtil.caixa(o.madeira, Transform3D(xf.basis, xf.origin + n * 0.045), Vector3(0.45, 0.28, 0.02), cm.darkened(0.35), ConstrucaoUtil.TRAS)


## Barris (dois troncos de cone) e um caixote ao lado da porta.
static func barris(o: CasaObra, pos: Vector3, n: Vector3, u: Vector3) -> void:
	var cm := o.cor("madeira", 0.1).lightened(0.05)
	for k in 2:
		var c: Vector3 = pos + u * (1.25 + k * 0.7) + n * (0.45 + k * 0.1)
		c.y = 0.0
		ConstrucaoUtil.cilindro(o.madeira, c, 0.27, 0.34, 0.38, 8, cm, false, 0.2 * k)
		ConstrucaoUtil.cilindro(o.madeira, c + Vector3(0, 0.38, 0), 0.34, 0.27, 0.38, 8, cm, true, 0.2 * k)
		ConstrucaoUtil.cilindro(o.madeira, c + Vector3(0, 0.34, 0), 0.345, 0.345, 0.07, 8, cm.darkened(0.45), false, 0.2 * k)
	var c2: Vector3 = pos - u * 1.4 + n * 0.45
	ConstrucaoUtil.caixa_base(o.madeira, c2, Vector3(0.6, 0.5, 0.6), 0.3, cm.darkened(0.1), ConstrucaoUtil.BAIXO)
	ConstrucaoUtil.caixa_base(o.madeira, c2 + Vector3(0.05, 0.5, 0.0), Vector3(0.45, 0.4, 0.45), 0.7, cm.darkened(0.05), ConstrucaoUtil.BAIXO)
