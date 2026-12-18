class_name MuralhaAmeias
extends RefCounted
## Ameias (merlões) sobre o parapeito. A seção padrão passa pelo CENTRO de um merlão na extremidade livre: ali fica
## meio merlão (m/2), e dois módulos que se encostam formam um merlão inteiro. Com desgaste os merlões do miolo
## quebram (altura menor, topo torto) ou somem; os das pontas nunca mudam. `evitar` = faixas de s sem merlão (brecha).


## Centros (distância s desde `a`) dos merlões de um trecho: de c0 a c1, passo parecido com 4 / `ameias` m.
static func centros(o: MuralhaObra, c0: float, c1: float) -> Array:
	var amei: int = o.p.ameias
	if amei <= 0 or c1 - c0 < 0.3:
		return []
	var n := clampi(roundi((c1 - c0) * amei / 4.0), 1, maxi(1, int((c1 - c0) / (o.merl_w + 0.6))))
	var r := []
	for k in n + 1:
		r.append(c0 + (c1 - c0) * float(k) / n)
	return r


static func trecho(o: MuralhaObra, a: Vector3, dir: Vector3, lat: Vector3, comp: float, fim_a: bool, fim_b: bool,
		folga_a := 0.0, folga_b := 0.0, evitar := []) -> void:
	var c0 := 0.0 if fim_a else folga_a
	var c1 := comp if fim_b else comp - folga_b
	var cs := centros(o, c0, c1)
	# A ponta livre SEMPRE leva o meio merlão da seção padrão (mesmo num trecho curto); os de dentro que ficariam colados nele somem.
	var fixos := []
	if fim_a:
		fixos.append(0.0)
	if fim_b:
		fixos.append(comp)
	cs = cs.filter(func(x): return fixos.all(func(f): return absf(float(x) - f) < 1e-4 or absf(float(x) - f) > o.merl_w + 0.45))
	for f in fixos:
		if not cs.any(func(x): return absf(float(x) - f) < 1e-4):
			cs.append(f)
	cs.sort()
	for k in cs.size():
		var s: float = cs[k]
		var ponta: bool = (fim_a and absf(float(cs[k])) < 1e-4) or (fim_b and absf(float(cs[k]) - comp) < 1e-4)
		var skip := false
		for e in evitar:
			if s > e[0] and s < e[1]:
				skip = true
		if skip:
			continue
		var w := o.merl_w
		var sc := s
		if ponta:
			w = o.merl_w * 0.5
			sc = s + (w * 0.5 if s < comp * 0.5 else -w * 0.5)
		var h := o.merl_h + 0.02
		var topo := [0.0, 0.0, 0.0, 0.0]
		var jit := o.irr * 0.04
		if not ponta:
			for i in 4:
				topo[i] = o.re.randf_range(-jit, jit)
			if o.d > 0.12 and o.re.randf() < 0.5 * o.d:
				if o.re.randf() < 0.3:
					continue
				var baixo := o.re.randf_range(0.2, 0.7) * h
				for i in 4:
					topo[i] = -baixo + o.re.randf_range(-0.12, 0.12)
		var centro := a + dir * sc + lat * (o.t - o.pt * 0.5) + Vector3(0, o.y_p - 0.02 + h * 0.5, 0)
		ConstrucaoUtil.bloco(o.pedra, Transform3D(Basis(dir, Vector3.UP, lat), centro), Vector3(w, h, o.pt), o.cor("pedra", 0.08).lightened(0.05), topo)
