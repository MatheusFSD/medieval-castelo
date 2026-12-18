class_name CasaVaos
extends RefCounted
## Portas e janelas. Cada função devolve o VÃO (dicionário para ConstrucaoUtil.painel: buraco recuado com
## batente) e põe na casa a decoração (moldura, verga, peitoril, folha da porta, postigos, tábuas em cruz).
## `c` = contexto da parede (ver CasaParede._trecho): o, u, n, L, H, f, pedra, v, malha.
## Regras: porta >= 2,0 m; janela pequena e escura, recuada; sempre dentro de um vão de grade.


static func _p(c: Dictionary, uu: float, vv: float) -> Vector3:
	return ConstrucaoUtil.ponto(c.o, c.u, uu, vv)


static func porta(o: CasaObra, c: Dictionary, uc: float) -> Dictionary:
	var w := o.re.randf_range(1.0, 1.2)
	var hp := o.re.randf_range(2.1, 2.25)
	if c.v.get("capela", false):
		w = 1.5
		hp = 2.7
	var n: Vector3 = c.n
	var u0 := uc - w * 0.5
	var u1 := uc + w * 0.5
	var cm := o.cor("madeira", 0.08)
	ConstrucaoUtil.viga(o.madeira, _p(c, u0 - 0.08, 0.0), _p(c, u0 - 0.08, hp + 0.05), n, 0.16, 0.09, cm)
	ConstrucaoUtil.viga(o.madeira, _p(c, u1 + 0.08, 0.0), _p(c, u1 + 0.08, hp + 0.05), n, 0.16, 0.09, cm)
	ConstrucaoUtil.viga(o.madeira, _p(c, u0 - 0.26, hp + 0.14), _p(c, u1 + 0.26, hp + 0.14), n, 0.26, 0.12, cm)
	if c.f == 0:
		var degrau := Transform3D(Basis(c.u, Vector3.UP, n), _p(c, uc, 0.05) + n * 0.24)
		ConstrucaoUtil.caixa(o.pedra, degrau, Vector3(w + 0.5, 0.12, 0.54), o.cor("pedra", 0.06).darkened(0.12), ConstrucaoUtil.BAIXO | ConstrucaoUtil.TRAS)
	if o.re.randf() < 0.75 - 0.55 * o.d:                 # folha de madeira recuada; senão, um recesso negro
		var d := -n * 0.2
		var a := _p(c, u0, 0.0) + d
		var b := _p(c, u1, 0.0) + d
		var cf := o.cor("madeira", 0.06).lightened(0.05)
		ConstrucaoUtil.quad(o.madeira, a, b, b + Vector3.UP * hp, a + Vector3.UP * hp, cf, n)
		for k in [1, 2]:
			var x: float = u0 + w * k / 3.0
			ConstrucaoUtil.viga(o.madeira, _p(c, x, 0.0) + d, _p(c, x, hp) + d, n, 0.03, 0.012, cf.darkened(0.45), false)
		ConstrucaoUtil.viga(o.madeira, _p(c, u0, hp * 0.3) + d, _p(c, u1, hp * 0.3) + d, n, 0.1, 0.02, cf.darkened(0.5), false)
	return {"u0": u0, "u1": u1, "v0": 0.0, "v1": hp, "prof": 0.34, "lado": (o.cor("pedra", 0.05) as Color).darkened(0.35),
		"fundo": o.pal.vao, "malha_fundo": o.madeira}


static func janela(o: CasaObra, c: Dictionary, uc: float) -> Dictionary:
	var fenda: bool = c.v.pedra and c.f > 0
	var w: float
	var h: float
	var sill: float
	if c.v.get("capela", false):                    # janela alta e estreita de nave
		w = 0.55
		h = 1.7
		sill = 1.5
		fenda = true
	elif fenda:
		w = 0.3
		h = 0.95
		sill = 1.0
	elif c.f == 0:
		w = o.re.randf_range(0.5, 0.66)
		h = o.re.randf_range(0.7, 0.85)
		sill = 1.15
	else:
		w = o.re.randf_range(0.72, 0.92)
		h = o.re.randf_range(0.95, 1.1)
		sill = 0.92
	var hh: float = c.H
	sill = minf(sill, hh - h - 0.3)
	var u0 := uc - w * 0.5
	var u1 := uc + w * 0.5
	var v0 := sill
	var v1 := sill + h
	var n: Vector3 = c.n
	var cm := o.cor("madeira", 0.08)
	var estado := o.re.randf()
	var tapada := estado < 0.04 + 0.5 * o.d
	if c.pedra:
		ConstrucaoUtil.viga(o.madeira, _p(c, u0 - 0.1, v1 + 0.08), _p(c, u1 + 0.1, v1 + 0.08), n, 0.15, 0.08, cm, false)
	if o.re.randf() < 0.65:
		ConstrucaoUtil.viga(o.madeira, _p(c, u0 - 0.08, v0 - 0.06), _p(c, u1 + 0.08, v0 - 0.06), n, 0.1, 0.12, cm, true, true)
	if tapada:
		for par in [[-0.12, 0.1], [0.1, -0.12]]:     # duas tábuas em cruz + uma travessa
			var ca := cm.darkened(0.1)
			ConstrucaoUtil.viga(o.madeira, _p(c, u0 - 0.12 if par[0] < 0.0 else u1 + 0.12, v0 - 0.1), _p(c, u1 + 0.12 if par[0] < 0.0 else u0 - 0.12, v1 + 0.1), n, 0.16, 0.035, ca)
		ConstrucaoUtil.viga(o.madeira, _p(c, u0 - 0.14, (v0 + v1) * 0.5 + o.re.randf_range(-0.1, 0.1)), _p(c, u1 + 0.14, (v0 + v1) * 0.5 + o.re.randf_range(-0.1, 0.1)), n, 0.15, 0.05, cm.lightened(0.06))
	elif estado < 0.42 and not fenda:
		_postigo(o, c, u0 - 0.03, v0, v1, -1.0, (u1 - u0) * 0.52)
		if o.re.randf() < 0.55:
			_postigo(o, c, u1 + 0.03, v0, v1, 1.0, (u1 - u0) * 0.52)
	elif estado < 0.52 and not fenda:                 # postigos fechados
		var a := _p(c, u0 - 0.03, v0 - 0.02)
		var b := _p(c, u1 + 0.03, v0 - 0.02)
		ConstrucaoUtil.quad(o.madeira, a, b, b + Vector3.UP * (h + 0.04), a + Vector3.UP * (h + 0.04), cm.lightened(0.04), n)
		ConstrucaoUtil.viga(o.madeira, _p(c, uc, v0 - 0.02), _p(c, uc, v1 + 0.02), n, 0.03, 0.012, cm.darkened(0.4), false)
	var prof := 0.2
	if c.pedra:
		prof = 0.34
	return {"u0": u0, "u1": u1, "v0": v0, "v1": v1, "prof": prof, "lado": cm.darkened(0.15) if not c.pedra else (o.cor("pedra", 0.05) as Color).darkened(0.35),
		"fundo": o.pal.vao, "malha_lado": o.madeira if not c.pedra else c.malha, "malha_fundo": o.madeira, "sem_topo": true}


## Postigo pendurado numa dobradiça lateral, aberto para fora e torto (a ponta livre cai).
static func _postigo(o: CasaObra, c: Dictionary, uh: float, v0: float, v1: float, lado: float, largura: float) -> void:
	var n: Vector3 = c.n
	var u: Vector3 = c.u
	var ang := o.re.randf_range(0.9, 1.55)
	var dir := (u * cos(ang) * lado + n * sin(ang)) * largura
	var queda := o.re.randf_range(0.0, 0.1 + 0.2 * o.d)
	var h0 := _p(c, uh, v0 - 0.02)
	var h1 := _p(c, uh, v1 + 0.02)
	var f0 := h0 + dir - Vector3.UP * queda
	var f1 := h1 + dir - Vector3.UP * (queda * 0.4)
	var cor := o.cor("madeira", 0.1).lightened(0.03)
	var nn := (f0 - h0).cross(h1 - h0).normalized()
	ConstrucaoUtil.quad(o.madeira, h0, h1, f1, f0, cor, nn)
	ConstrucaoUtil.quad(o.madeira, h0, h1, f1, f0, cor.darkened(0.2), -nn)
