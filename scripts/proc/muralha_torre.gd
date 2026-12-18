class_name MuralhaTorre
extends RefCounted
## Torre redonda (8-12 lados) ou quadrada (mesmo código, 4 lados girados 45 graus) centrada em (0, 0): base alargada
## (talude), fuste com seteiras, colar em balanço e coroamento de ameias, OU telhado cônico/piramidal (furado ou ausente
## com desgaste). Os tocos de muro (MuralhaModulo.tocos) a ligam aos módulos vizinhos.

const SEG_ALT := 3.0           # quanto a torre passa da altura da muralha


static func _anel(r: float, y: float, n: int, fase: float, jit: Array = []) -> Array:
	var pts := []
	for k in n:
		var a := fase + TAU * float(k) / float(n)
		var rr: float = r * (1.0 + (float(jit[k]) if jit.size() > 0 else 0.0))
		pts.append(Vector3(cos(a) * rr, y, sin(a) * rr))
	return pts


static func _faixa(m: MalhaProc.Malha, a: Array, b: Array, cor: Color, sinal: float, pular: Array = []) -> void:
	var n := a.size()
	for k in n:
		if pular.size() > 0 and pular[k]:
			continue
		var k2 := (k + 1) % n
		var rad: Vector3 = (a[k] + a[k2]) * 0.5
		rad.y = 0.0
		ConstrucaoUtil.quad(m, a[k], a[k2], b[k2], b[k], cor, rad * sinal + Vector3.UP * 0.05)


## Lados, fase, raio do vértice, altura total e apótema (distância do centro à face) da torre.
static func dim(o: MuralhaObra) -> Dictionary:
	var quad: bool = o.p.tipo == "torre_quadrada"
	var n := 4 if quad else 8 + 2 * o.cpx
	var rj := RuidoProc.rng(o.p.seed, 810)                       # a seed muda raio, altura e inclinação do telhado
	var raio := (o.esp * 2.05 if quad else o.esp * 1.7) * rj.randf_range(0.92, 1.12)
	return {"n": n, "fase": PI * 0.25 if quad else PI / n, "raio": raio, "ht": o.alt + SEG_ALT + rj.randf_range(-0.4, 1.2),
		"apotema": raio * cos(PI / n), "cone": rj.randf_range(0.95, 1.55)}


static func construir(o: MuralhaObra) -> void:
	var dm := dim(o)
	var n: int = dm.n
	var fase: float = dm.fase
	var raio: float = dm.raio
	var coberta: bool = o.p.cobertura == "conica"
	var ht: float = dm.ht
	var y_f := ht - o.merl_h - 1.0
	var jit := []
	for k in n:
		jit.append(o.irr * 0.09 * o.ruido.get_noise_2d(cos(fase + TAU * k / n) * 4.0, sin(fase + TAU * k / n) * 4.0))
	var cp: Color = o.cor("pedra", 0.05)
	var y_topo := (ht - 0.4) if coberta else (y_f - 0.7)
	var r0 := _anel(raio + 0.55, 0.0, n, fase, jit)
	var r1 := _anel(raio + 0.05, 1.8, n, fase, jit)
	var r2 := _anel(raio, y_topo, n, fase, jit)
	_faixa(o.pedra, r0, r1, cp.darkened(0.08), 1.0)
	_faixa(o.pedra, r1, r2, cp, 1.0)
	_seteiras(o, raio, n, fase, y_topo)
	if coberta:
		_telhado(o, raio, n, fase, y_topo, dm.cone)
		return
	# Colar em balanço (por baixo não se vê: a câmera olha de cima), parapeito, topo, face interna e piso.
	var ro := raio + 0.38
	var ri := ro - 0.45
	var lacunas := []
	for k in n:
		lacunas.append(o.d > 0.45 and o.tom(Vector3(cos(fase + k), 3.0, sin(fase + k)) * 3.0) > 1.15 - o.d)
	var c_baixo := _anel(ro, y_f - 0.65, n, fase)
	var c_f := _anel(ro, y_f, n, fase)
	var c_p := _anel(ro, y_f + 1.0, n, fase)
	var i_p := _anel(ri, y_f + 1.0, n, fase)
	var i_f := _anel(ri, y_f, n, fase)
	_faixa(o.pedra, c_baixo, c_f, cp.lightened(0.06), 1.0)
	_faixa(o.pedra, c_f, c_p, cp.lightened(0.03), 1.0, lacunas)
	_faixa(o.pedra, c_p, i_p, cp.lightened(0.1), 0.0, lacunas)
	_faixa(o.pedra, i_p, i_f, cp.darkened(0.2), -1.0, lacunas)
	ConstrucaoUtil.poligono(o.madeira if o.d > 2.0 else o.pedra, i_f, cp.darkened(0.3), Vector3.UP)
	_merloes(o, ro, n, fase, y_f + 1.0, lacunas)


## Seteiras: fendas escuras (quadrados negros logo à frente da face) em facetas alternadas, em duas alturas.
static func _seteiras(o: MuralhaObra, raio: float, n: int, fase: float, y_topo: float) -> void:
	for k in n:
		if (k + (1 if n == 4 else 0)) % 2 != 0 and n != 4:
			continue
		var a := fase + TAU * (k + 0.5) / n
		var d := Vector3(cos(a), 0, sin(a))
		var t := Vector3(-d.z, 0, d.x)
		var ap := raio * cos(PI / n) + 0.014
		for y in [2.6, y_topo - 1.7]:
			if y > y_topo - 0.8 or y < 2.2:
				continue
			var c := d * ap + Vector3(0, y, 0)
			ConstrucaoUtil.quad(o.pedra, c - t * 0.08 - Vector3(0, 0.45, 0), c + t * 0.08 - Vector3(0, 0.45, 0), c + t * 0.08 + Vector3(0, 0.45, 0),
				c - t * 0.08 + Vector3(0, 0.45, 0), o.pal.vao, d)


static func _merloes(o: MuralhaObra, ro: float, n: int, fase: float, y0: float, lacunas: Array) -> void:
	var amei: int = o.p.ameias
	if amei <= 0:
		return
	var h := o.merl_h + 0.02
	for k in n:
		if lacunas[k]:
			continue
		var a0 := fase + TAU * float(k) / n
		var a1 := fase + TAU * float(k + 1) / n
		var p0 := Vector3(cos(a0), 0, sin(a0)) * ro
		var p1 := Vector3(cos(a1), 0, sin(a1)) * ro
		var lf := p0.distance_to(p1)
		var nf := maxi(1, roundi(lf * amei / 4.0))
		var tang := (p1 - p0) / lf
		var am := (a0 + a1) * 0.5
		var out := Vector3(cos(am), 0, sin(am))
		for j in nf:
			var topo := [0.0, 0.0, 0.0, 0.0]
			if o.d > 0.12 and o.re.randf() < 0.5 * o.d:
				if o.re.randf() < 0.3:
					continue
				var baixo := o.re.randf_range(0.2, 0.7) * h
				for i in 4:
					topo[i] = -baixo + o.re.randf_range(-0.12, 0.12)
			var s := (j + 0.5) / nf
			var c := (p0 + tang * lf * s) - out * 0.225 * 1.0
			c.y = y0 - 0.02 + h * 0.5
			ConstrucaoUtil.bloco(o.pedra, Transform3D(Basis(tang, Vector3.UP, out), c), Vector3(minf(1.1, lf / nf * 0.55), h, 0.45),
				o.cor("pedra", 0.08).lightened(0.05), topo)


## Telhado cônico/piramidal: n faces até o ápice; com desgaste tem faces faltando (mostrando o forro negro e caibros);
## com desgaste alto sobram duas ou três.
static func _telhado(o: MuralhaObra, raio: float, n: int, fase: float, y_e: float, cone: float) -> void:
	var re := raio + 0.85
	var y_b := y_e - 0.45
	var apice := Vector3(0, y_e + re * cone, 0)
	var ct: Color = o.cor("telha", 0.06)
	var cm: Color = o.cor("madeira", 0.1)
	var borda := _anel(re, y_b, n, fase)
	var falta := []
	var restam := 0
	for k in n:
		var f: bool = o.d > 0.3 and o.tom(Vector3(cos(fase + k) * 2.0, 5.0, sin(fase + k) * 2.0)) > 1.25 - o.d * 1.1
		if o.d > 0.8 and k % 3 != 0:
			f = true
		falta.append(f)
		restam += 0 if f else 1
	if restam == 0:
		falta[0] = false
	for k in n:
		var k2 := (k + 1) % n
		var rad: Vector3 = (borda[k] + borda[k2]) * 0.5
		rad.y = 0.0
		if not falta[k]:
			ConstrucaoUtil.tri(o.telha, borda[k], borda[k2], apice, ConstrucaoUtil.variar(ct, o.rc, 0.1), rad + Vector3.UP * 0.8)
			ConstrucaoUtil.quad(o.madeira, borda[k], borda[k2], borda[k2] - Vector3(0, 0.14, 0), borda[k] - Vector3(0, 0.14, 0), cm, rad)
		else:
			ConstrucaoUtil.barra(o.madeira, borda[k], apice - Vector3(0, 0.2, 0), 0.11, 0.15, cm)
	if falta.has(true):
		var piso := _anel(raio - 0.1, y_e - 0.05, n, fase)
		ConstrucaoUtil.poligono(o.madeira, piso, o.pal.vao, Vector3.UP)
