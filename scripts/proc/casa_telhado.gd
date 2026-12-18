class_name CasaTelhado
extends RefCounted
## Telhados. Cada volume ganha `g` = {L, S, xf, ytop, bei, sag, rise, perfil}: no quadro LOCAL do telhado a
## cumeeira corre em X (u), o vão em Z (w) e y é a altura; `xf` leva o local para o mundo. O telhado é uma
## laje: planos de telha em grade (N x M células; célula faltando = buraco mostrando caibros), fachadas
## de beiral, bordas de empena, cumeeira em cunha e forro escuro por baixo. Duas águas, mansarda e
## meia-água vêm de um PERFIL extrudado; quatro águas tem planos próprios (trapézios + triângulos).

const RAKE := 0.28      # avanço da telha além da empena
const ESP := 0.10       # espessura da laje


static func preparar(o: CasaObra) -> void:
	for v in o.vols:
		var r := CasaPlanta.fp(v, v.n - 1)
		var c := r.get_center()
		var rg := RuidoProc.rng(o.p.seed, 950 + v.id)
		var g := {}
		var ex: bool = v.eixo == "x"
		g.L = r.size.x if ex else r.size.y
		g.S = r.size.y if ex else r.size.x
		g.xf = Transform3D(Basis.IDENTITY if ex else Basis(Vector3.UP, -PI * 0.5), Vector3(c.x, 0.0, c.y))
		g.ytop = v.n * v.h
		g.bei = rg.randf_range(0.34, 0.5)
		g.sag = o.irr * rg.randf_range(0.14, 0.34)
		g.rise = 0.0
		g.perfil = _perfil(v, g)
		v["g"] = g


static func _perfil(v: Dictionary, g: Dictionary) -> Array:
	var s: float = g.S
	var yt: float = g.ytop
	var bei: float = g.bei
	var k: float = v.incl
	match v.tel:
		"mansarda":
			var a := s * 0.15
			var s1 := k * 1.75
			var yk := yt + a * s1
			var yr := yk + (s * 0.5 - a) * k * 0.42
			return [Vector2(-s * 0.5 - bei, yt - bei * s1), Vector2(-s * 0.5 + a, yk), Vector2(0, yr),
				Vector2(s * 0.5 - a, yk), Vector2(s * 0.5 + bei, yt - bei * s1)]
		"meia_agua":
			var hi: float = v.y_alto if v.y_alto > 0.0 else yt + s * k * 0.55
			var pend := (hi - yt) / s
			g.rise = hi - yt
			var xf: Transform3D = g.xf
			var alto := Vector2((s * 0.5 + 0.1) * signf(v.alta.dot(xf.basis.z)), hi + 0.1 * pend)
			var baixo := Vector2(-signf(alto.x) * (s * 0.5 + bei), yt - bei * pend)
			return [alto, baixo] if alto.x < baixo.x else [baixo, alto]
		_:
			var yr := yt + s * 0.5 * k
			return [Vector2(-s * 0.5 - bei, yt - bei * k), Vector2(0, yr), Vector2(s * 0.5 + bei, yt - bei * k)]


static func _y_em(perfil: Array, w: float) -> float:
	for k in perfil.size() - 1:
		var a: Vector2 = perfil[k]
		var b: Vector2 = perfil[k + 1]
		if w <= b.x or k == perfil.size() - 2:
			return lerpf(a.y, b.y, (w - a.x) / (b.x - a.x))
	return 0.0


## Altura máxima do telhado (cumeeira) acima do chão.
static func y_cume(v: Dictionary) -> float:
	var g: Dictionary = v.g
	if v.tel == "quatro_aguas":
		return g.ytop + minf(g.S, g.L) * 0.5 * v.incl
	var y := 0.0
	for q in g.perfil:
		y = maxf(y, (q as Vector2).y)
	return y


## Topo da empena na parede `lado` (0..3 = +Z -Z +X -X): pontos (u, altura acima do topo da parede), u de 0 a S.
## Lista vazia se a parede é de beiral (sem empena).
static func empena(v: Dictionary, lado: int) -> Array:
	var ponta: bool = (v.eixo == "x" and lado >= 2) or (v.eixo == "z" and lado < 2)
	if v.tel == "quatro_aguas" or not ponta:
		return []
	var g: Dictionary = v.g
	var s: float = g.S
	var xf: Transform3D = g.xf
	var pts := [Vector2(-s * 0.5, _y_em(g.perfil, -s * 0.5) - g.ytop), Vector2(s * 0.5, _y_em(g.perfil, s * 0.5) - g.ytop)]
	for q in g.perfil:
		if absf((q as Vector2).x) < s * 0.5 - 1e-3:
			pts.append(Vector2(q.x, q.y - g.ytop))
	var sinal := Vector3.UP.cross(CasaPlanta.LADOS[lado]).dot(xf.basis.z)
	var r := []
	for q in pts:
		r.append(Vector2(q.x + s * 0.5 if sinal > 0.0 else s * 0.5 - q.x, q.y))
	r.sort_custom(func(a, b): return a.x < b.x)
	return r


static func construir(o: CasaObra) -> void:
	for v in o.vols:
		var g: Dictionary = v.g
		var mt := ConstrucaoUtil.nova()
		var mm := ConstrucaoUtil.nova()
		for pl in _planos(v, g):
			_plano(o, v, g, pl, mt, mm)
		ConstrucaoUtil.anexar(o.telha, mt, g.xf)
		ConstrucaoUtil.anexar(o.madeira, mm, g.xf)
		if o.d < 0.12 or o.ruina > 0.5:
			continue
		var r := CasaPlanta.fp(v, v.n - 1).grow(-0.12)     # forro do sótão: o que se vê por um buraco no telhado
		var y: float = g.ytop - 0.02
		ConstrucaoUtil.quad(o.madeira, Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
			Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y), o.pal.vao.lerp(o.pal.madeira, 0.3), Vector3.UP)


static func _planos(v: Dictionary, g: Dictionary) -> Array:
	var u0: float = -g.L * 0.5 - RAKE
	var u1: float = g.L * 0.5 + RAKE
	var planos := []
	if v.tel == "quatro_aguas":
		var bei: float = g.bei * 0.8
		var hl: float = g.L * 0.5 + bei
		var hs: float = g.S * 0.5 + bei
		var ye: float = g.ytop - bei * v.incl
		var yr: float = y_cume(v)
		var rr := maxf(0.0, (g.L - g.S) * 0.5)
		var a := Vector3(-rr, yr, 0)
		var b := Vector3(rr, yr, 0)
		planos.append({"E0": Vector3(-hl, ye, hs), "E1": Vector3(hl, ye, hs), "T0": a, "T1": b, "borda": true, "cume": false, "rake": false})
		planos.append({"E0": Vector3(hl, ye, -hs), "E1": Vector3(-hl, ye, -hs), "T0": b, "T1": a, "borda": true, "cume": false, "rake": false})
		planos.append({"E0": Vector3(hl, ye, hs), "E1": Vector3(hl, ye, -hs), "T0": b, "T1": b, "borda": true, "cume": false, "rake": false})
		planos.append({"E0": Vector3(-hl, ye, -hs), "E1": Vector3(-hl, ye, hs), "T0": a, "T1": a, "borda": true, "cume": false, "rake": false})
		return planos
	var perfil: Array = g.perfil
	for k in perfil.size() - 1:
		var p: Vector2 = perfil[k]
		var q: Vector2 = perfil[k + 1]
		var baixo := p if p.y < q.y else q
		var alto := q if p.y < q.y else p
		var eave: bool = (k == 0 and baixo == p) or (k == perfil.size() - 2 and baixo == q)
		var cume: bool = v.tel != "meia_agua" and (alto.x == 0.0 or (v.tel == "mansarda" and absf(alto.x) < 1e-3))
		planos.append({"E0": Vector3(u0, baixo.y, baixo.x), "E1": Vector3(u1, baixo.y, baixo.x), "T0": Vector3(u0, alto.y, alto.x),
			"T1": Vector3(u1, alto.y, alto.x), "borda": eave, "cume": cume, "rake": true})
	return planos


## Ponto da grade do plano em (tu ao longo da borda, tv do alto (0) ao beiral (1)), com afundamento da cumeeira e beiral torto.
static func _pt(o: CasaObra, v: Dictionary, g: Dictionary, pl: Dictionary, tu: float, tv: float) -> Vector3:
	var e: Vector3 = (pl.E0 as Vector3).lerp(pl.E1, tu)
	var t: Vector3 = (pl.T0 as Vector3).lerp(pl.T1, tu)
	var p := t.lerp(e, tv)
	var ponta := smoothstep(0.1, 0.3, tu) * smoothstep(0.1, 0.3, 1.0 - tu)
	if pl.cume and ponta > 0.0:
		p.y -= float(g.sag) * ponta * (0.45 + 0.55 * (0.5 + 0.5 * o.ruido.get_noise_2d(tu * g.L * 0.7 + v.id * 13.0, 4.0))) * pow(1.0 - tv, 1.4)
	if pl.borda and tv > 0.0:
		p.y -= o.irr * 0.16 * tv * tv * (0.5 + 0.5 * o.ruido.get_noise_2d(tu * g.L * 1.1 + v.id * 17.0, 9.0))
	return p


static func _plano(o: CasaObra, v: Dictionary, g: Dictionary, pl: Dictionary, mt: MalhaProc.Malha, mm: MalhaProc.Malha) -> void:
	var e0: Vector3 = pl.E0
	var e1: Vector3 = pl.E1
	var t0: Vector3 = pl.T0
	var nrm := (e1 - e0).cross(t0 - e0)
	if nrm.length() < 1e-4:
		nrm = (e1 - e0).cross((pl.T1 as Vector3) - e0)
	nrm = nrm.normalized()
	if nrm.y < 0.0:
		nrm = -nrm
	var ancho := e0.distance_to(e1)
	var largo := ((e0 + e1) * 0.5).distance_to(((pl.T0 as Vector3) + (pl.T1 as Vector3)) * 0.5)
	var nn := clampi(roundi(ancho / 1.5), 1, 8)
	if pl.cume and o.irr > 0.15:
		nn = maxi(nn, 3)
	var mmm := 1
	if o.d > 0.12 or largo > 3.4:
		mmm = clampi(roundi(largo / 1.7), 1, 3)
	var buraco := _buracos(o, v, g, pl, nn, mmm)
	var cor_base := o.cor("telha", 0.05)
	for j in mmm:
		for i in nn:
			if buraco[j][i]:
				continue
			var a := _pt(o, v, g, pl, float(i) / nn, float(j + 1) / mmm)
			var b := _pt(o, v, g, pl, float(i + 1) / nn, float(j + 1) / mmm)
			var c := _pt(o, v, g, pl, float(i + 1) / nn, float(j) / mmm)
			var d := _pt(o, v, g, pl, float(i) / nn, float(j) / mmm)
			var cor := ConstrucaoUtil.variar(cor_base, o.rc, 0.12)
			ConstrucaoUtil.quad(mt, a, b, c, d, cor, nrm)
			if pl.cume and j == 0:        # cumeeira em cunha
				var ca := _pt(o, v, g, pl, float(i) / nn, 0.0) + Vector3(0, 0.09, 0)
				var cb := _pt(o, v, g, pl, float(i + 1) / nn, 0.0) + Vector3(0, 0.09, 0)
				var tv := minf(0.2 / maxf(largo, 0.5), 0.9 / mmm)
				var da := _pt(o, v, g, pl, float(i) / nn, tv)
				var db := _pt(o, v, g, pl, float(i + 1) / nn, tv)
				ConstrucaoUtil.quad(mt, da, db, cb, ca, cor_base.darkened(0.15), nrm)
			if pl.borda and j == mmm - 1:  # fachada do beiral
				var dir := (a - d)
				dir.y = 0.0
				ConstrucaoUtil.quad(mm, a, b, b - nrm * ESP * 1.4, a - nrm * ESP * 1.4, o.cor("madeira", 0.1), dir)
			if pl.rake and i == 0:
				ConstrucaoUtil.quad(mm, d, a, a - nrm * ESP, d - nrm * ESP, o.cor("madeira", 0.1), Vector3(-1, 0, 0))
			if pl.rake and i == nn - 1:
				ConstrucaoUtil.quad(mm, c, b, b - nrm * ESP, c - nrm * ESP, o.cor("madeira", 0.1), Vector3(1, 0, 0))
	# Caibros escuros ao longo das colunas vizinhas de um buraco.
	for i in nn + 1:
		for j in mmm:
			var viz := false
			for ii in [i - 1, i]:
				if ii >= 0 and ii < nn and buraco[j][ii]:
					viz = true
			if viz and o.re.randf() > 0.2 + 0.35 * o.ruina:
				var a := _pt(o, v, g, pl, float(i) / nn, float(j + 1) / mmm) - nrm * (ESP + 0.02)
				var d := _pt(o, v, g, pl, float(i) / nn, float(j) / mmm) - nrm * (ESP + 0.02)
				ConstrucaoUtil.viga(mm, a, d, nrm, 0.11, 0.08, o.cor("madeira", 0.1))


## Células faltando (telhas caídas): ruído do desgaste; na ruína só fica o que ainda se liga ao beiral.
static func _buracos(o: CasaObra, v: Dictionary, g: Dictionary, pl: Dictionary, nn: int, mmm: int) -> Array:
	var b := []
	for j in mmm:
		var linha := []
		for i in nn:
			var c := (_pt(o, v, g, pl, (i + 0.5) / nn, (j + 0.5) / mmm))
			var w: Vector3 = (g.xf as Transform3D) * c
			var val := o.ruido.get_noise_3dv(Vector3(w.x * 1.3 + v.id * 5.0, w.y * 0.5, w.z * 1.3))
			linha.append(o.d > 0.12 and val > 1.05 - 1.35 * o.d)
		b.append(linha)
	if o.ruina > 0.0:
		var vivo := []
		var fila := []
		for j in mmm:
			vivo.append([])
			for i in nn:
				vivo[j].append(false)
		for i in nn:
			if not b[mmm - 1][i]:
				vivo[mmm - 1][i] = true
				fila.append(Vector2i(i, mmm - 1))
		while not fila.is_empty():
			var q: Vector2i = fila.pop_back()
			for dq in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var r: Vector2i = q + dq
				if r.x >= 0 and r.x < nn and r.y >= 0 and r.y < mmm and not b[r.y][r.x] and not vivo[r.y][r.x]:
					vivo[r.y][r.x] = true
					fila.append(r)
		for j in mmm:
			for i in nn:
				b[j][i] = not vivo[j][i]
	return b
