class_name MuralhaAlvenaria
extends RefCounted
## Alvenaria em relevo de um trecho reto: a parede é lisa (a textura "pedra" faz as fiadas) e aqui entram, em número
## controlado por `detalhes`, silhares salientes em fiadas de altura e largura variadas (aparelho em amarração), furos
## de andaime, blocos faltando (buracos escuros, mais com desgaste) e blocos grandes e irregulares ao pé (a "base de
## Voronoi" do talude). Tudo longe das extremidades livres (>= 1 m): lá vale só a seção padrão.


## `ests` = estações do trecho (para apoiar os blocos na face real); `a`, `dir`, `lat`, `comp` definem o trecho.
static func relevo(o: MuralhaObra, ests: Array, a: Vector3, dir: Vector3, lat: Vector3, comp: float, fim_a: bool, fim_b: bool) -> void:
	var s_ini := 1.0 if fim_a else 0.5
	var s_fim := comp - (1.0 if fim_b else 0.5)
	if s_fim - s_ini < 1.0:
		return
	var meta := roundi(o.det * (s_fim - s_ini) / 4.0 * 2.2)
	var feitos := 0
	var y := o.y_t + 0.02
	var parte := 0
	while y < o.y_p - 0.2 and feitos < meta:
		var hc := o.re.randf_range(0.28, 0.5)
		var s := s_ini + o.re.randf_range(0.0, 0.8) * (1.0 if parte % 2 == 0 else 0.5)
		while s < s_fim - 0.4 and feitos < meta:
			var w := minf(o.re.randf_range(0.6, 1.5), s_fim - s)
			if o.re.randf() < 0.5 and w > 0.35 and minf(MuralhaPerfil.corte_em(ests, s), MuralhaPerfil.corte_em(ests, s + w)) > y + hc + 0.25:
				var lado := 1 if o.re.randf() < 0.65 else -1
				var sc := s + w * 0.5
				var yc := y + hc * 0.5
				var q := MuralhaPerfil.q_cara(o, ests, sc, yc, lado)
				var rel := o.re.randf_range(0.025, 0.07)
				var n := lat * float(lado)
				var p0 := a + dir * (s + 0.02) + lat * q + Vector3(0, yc, 0)
				var p1 := a + dir * (s + w - 0.02) + lat * q + Vector3(0, yc, 0)
				var c := ConstrucaoUtil.variar(o.pal.pedra, o.rc, 0.14)
				ConstrucaoUtil.viga(o.pedra, p0, p1, n, hc - 0.05, rel, c, true, true)
				feitos += 1
			s += w
		y += hc
		parte += 1
	# Furos de andaime e blocos faltando: quadrados escuros um pouco à frente da face.
	var escuros := roundi(o.det * 0.5 * (s_fim - s_ini) / 4.0) + roundi(o.d * 7.0 * (s_fim - s_ini) / 8.0)
	for i in escuros:
		var lado := 1 if o.re.randf() < 0.6 else -1
		var sc := o.re.randf_range(s_ini + 0.3, s_fim - 0.3)
		var falta := i >= roundi(o.det * 0.5 * (s_fim - s_ini) / 4.0)
		var yc := o.re.randf_range(o.y_t + 0.3, o.y_p - 0.4) if falta else lerpf(o.y_m, o.y_w, o.re.randf())
		var w := o.re.randf_range(0.35, 0.8) if falta else 0.2
		var h := o.re.randf_range(0.2, 0.4) if falta else 0.18
		if MuralhaPerfil.corte_em(ests, sc) < yc + h + 0.3:
			continue
		var q := MuralhaPerfil.q_cara(o, ests, sc, yc, lado) + 0.012 * lado
		var base := a + dir * sc + lat * q + Vector3(0, yc, 0)
		ConstrucaoUtil.quad(o.pedra, base - dir * w * 0.5 - Vector3(0, h * 0.5, 0), base + dir * w * 0.5 - Vector3(0, h * 0.5, 0),
			base + dir * w * 0.5 + Vector3(0, h * 0.5, 0), base - dir * w * 0.5 + Vector3(0, h * 0.5, 0), o.pal.vao, lat * float(lado))
	# Blocos grandes irregulares ao pé do talude externo (e alguns do interno).
	var pes := roundi(o.det * 0.45 * (s_fim - s_ini) / 4.0)
	for i in pes:
		var sc := o.re.randf_range(s_ini + 0.2, s_fim - 0.2)
		var tam := Vector3(o.re.randf_range(0.5, 1.1), o.re.randf_range(0.3, 0.55), o.re.randf_range(0.5, 0.9))
		var lado := 1.0 if o.re.randf() < 0.75 else -1.0
		var q := (o.t + o.to * 0.5 + o.re.randf_range(0.0, 0.35)) * lado if lado > 0.0 else -(o.t + o.ti * 0.5 + o.re.randf_range(0.0, 0.25))
		var tmp := ConstrucaoUtil.nova()
		ConstrucaoUtil.caixa_base(tmp, Vector3.ZERO, tam, o.re.randf() * TAU, ConstrucaoUtil.variar(o.pal.pedra, o.rc, 0.12).darkened(0.1), ConstrucaoUtil.BAIXO,
			Vector3(o.re.randf_range(-0.15, 0.15), 0.0, o.re.randf_range(-0.15, 0.15)))
		var ymin := 1e9
		for v in tmp.v:
			ymin = minf(ymin, v.y)
		ConstrucaoUtil.anexar(o.pedra, tmp, Transform3D(Basis.IDENTITY, a + dir * sc + lat * q + Vector3(0, -ymin - 0.03, 0)))


## Entulho da brecha: duas camadas de blocos em monte, dos dois lados da muralha, apoiados no chão ou nos de baixo.
static func entulho(o: MuralhaObra, a: Vector3, dir: Vector3, lat: Vector3, centro: float, largura: float) -> void:
	var camada1 := []
	for i in 16:
		var sc := centro + o.re.randf_range(-0.5, 0.5) * (largura + 1.2)
		var lado := 1.0 if i % 2 == 0 else -1.0
		var q := lado * (o.t + o.re.randf_range(-0.3, 1.6))
		var tam := Vector3(o.re.randf_range(0.4, 1.0), o.re.randf_range(0.25, 0.55), o.re.randf_range(0.4, 0.9))
		var topo_y := 0.0
		var base_y := 0.0
		if i >= 9 and not camada1.is_empty():           # segunda camada: sobre um bloco já posto, perto
			var c: Dictionary = camada1[o.re.randi() % camada1.size()]
			sc = c.s + o.re.randf_range(-0.2, 0.2)
			q = c.q + o.re.randf_range(-0.2, 0.2)
			base_y = c.topo * 0.8
		var tmp := ConstrucaoUtil.nova()
		ConstrucaoUtil.caixa_base(tmp, Vector3.ZERO, tam, o.re.randf() * TAU, ConstrucaoUtil.variar(o.pal.pedra, o.rc, 0.14).darkened(0.12), ConstrucaoUtil.BAIXO,
			Vector3(o.re.randf_range(-0.2, 0.2), 0.0, o.re.randf_range(-0.2, 0.2)))
		var ymin := 1e9
		var ymax := -1e9
		for v in tmp.v:
			ymin = minf(ymin, v.y)
			ymax = maxf(ymax, v.y)
		topo_y = base_y + (ymax - ymin)
		if i < 9:
			camada1.append({"s": sc, "q": q, "topo": topo_y})
		ConstrucaoUtil.anexar(o.pedra, tmp, Transform3D(Basis.IDENTITY, a + dir * sc + lat * q + Vector3(0, base_y - ymin - 0.03, 0)))
