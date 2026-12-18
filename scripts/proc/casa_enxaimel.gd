class_name CasaEnxaimel
extends RefCounted
## Enxaimel dos andares de cima: painéis de reboco sujo com a estrutura de madeira aparente.
## Prumos nas fronteiras entre vãos de grade (por isso janela nenhuma corta viga), soleira, travessa acima
## das janelas e frechal; nos painéis cegos entram cruzetas (X, diagonal ou "K") conforme a seed da parede.
## Com desgaste: vigas quebradas/faltando e reboco caído (remendos recuados mostrando as ripas).


static func _livre(vaos: Array, a: float, b: float, v: float) -> Array:
	## Trechos [a, b] sem vão que cruze a altura `v`.
	var r := [[a, b]]
	for vao in vaos:
		if vao.v0 <= v + 0.1 and vao.v1 >= v - 0.1:
			var novo := []
			for t in r:
				if vao.u0 - 0.05 > t[0] + 0.05:
					novo.append([t[0], minf(t[1], vao.u0 - 0.05)])
				if vao.u1 + 0.05 < t[1] - 0.05:
					novo.append([maxf(t[0], vao.u1 + 0.05), t[1]])
			r = novo
	return r


static func estrutura(o: CasaObra, c: Dictionary, vaos: Array) -> void:
	var n: Vector3 = c.n
	var ls: float = c.L
	var hh: float = c.H
	var cm := o.cor("madeira", 0.08)
	var d := o.d
	var sl: Array = c.sl
	# Fronteiras dos prumos.
	var xs := [0.0]
	if sl.size() > 0:
		for k in sl.size() - 1:
			xs.append((sl[k] + sl[k + 1]) * 0.5)
	elif ls > 3.2:
		xs.append(ls * 0.5)
	xs.append(ls)
	var viga_u := o.re.randi() % 3
	# Altura da travessa (acima do topo das janelas).
	var vm := 0.0
	for vao in vaos:
		if vao.prof > 0.1:
			vm = maxf(vm, vao.v1 + 0.2)
	if vm < 0.5:
		vm = hh * 0.6
	var tem_mid := vm < hh - 0.35
	# Prumos (cantos mais grossos).
	for k in xs.size():
		var x: float = xs[k]
		var canto: bool = (k == 0 and c.e_canto) or (k == xs.size() - 1 and c.d_canto)
		if not canto and o.re.randf() < 0.22 * d:
			continue
		var xx := x + (0.1 if k == 0 else (-0.1 if k == xs.size() - 1 else 0.0))
		var topo := hh if not c.quebrado else hh - o.re.randf_range(0.0, 0.5)
		ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, xx, 0.0), CasaVaos._p(c, xx, topo), n, 0.22 if canto else 0.13, 0.08 if canto else 0.055,
			ConstrucaoUtil.variar(cm, o.rc, 0.1), canto)
	# Soleira, travessa e frechal.
	var topo_andar: bool = c.f == c.v.n - 1 or c.v.tel == "meia_agua"      # o frechal dos andares de baixo é a soleira do de cima
	var alturas := [0.09, vm if tem_mid else -1.0, hh - 0.08 if (not c.quebrado and topo_andar) else -1.0]
	for hv in alturas:
		if hv < 0.0:
			continue
		for t in _livre(vaos, 0.0, ls, hv):
			if o.re.randf() < 0.2 * d and t[1] - t[0] > 1.2:        # viga quebrada: falta um pedaço
				var cut: float = o.re.randf_range(0.3, 0.7) * (t[1] - t[0]) + t[0]
				ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, t[0], hv), CasaVaos._p(c, cut - 0.15, hv), n, 0.15, 0.05, cm, true, true)
				ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, cut + 0.3, hv + 0.03), CasaVaos._p(c, t[1], hv), n, 0.15, 0.05, cm, true, true)
			else:
				ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, t[0], hv), CasaVaos._p(c, t[1], hv), n, 0.15, 0.05, ConstrucaoUtil.variar(cm, o.rc, 0.1), true, true)
	# Cruzetas nos painéis cegos.
	var v_lo := 0.17
	var v_hi := (vm - 0.08) if tem_mid else (hh - 0.17)
	if v_hi - v_lo < 0.5:
		return
	for k in xs.size() - 1:
		var xa: float = xs[k] + 0.08
		var xb: float = xs[k + 1] - 0.08
		if xb - xa < 0.3:
			continue
		var cego := true
		for vao in vaos:
			if vao.prof > 0.1 and vao.u1 > xa - 0.1 and vao.u0 < xb + 0.1:
				cego = false
		if not cego or o.re.randf() < 0.18 * d:
			continue
		var cb := cm.darkened(0.05)
		var pad: int = (viga_u + k) % 3
		if pad == 0 or pad == 1:
			var inv: bool = (k + int(c.lado)) % 2 == 0
			ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, xa if inv else xb, v_lo), CasaVaos._p(c, xb if inv else xa, v_hi), n, 0.1, 0.04, cb, false)
			if pad == 1:
				ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, xb if inv else xa, v_lo), CasaVaos._p(c, xa if inv else xb, v_hi), n, 0.1, 0.04, cb, false)
		else:                                  # "K": duas escoras saindo do prumo
			var vm_ := (v_lo + v_hi) * 0.5
			ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, xa, v_lo), CasaVaos._p(c, xb, vm_), n, 0.1, 0.04, cb, false)
			ConstrucaoUtil.viga(o.madeira, CasaVaos._p(c, xa, v_hi), CasaVaos._p(c, xb, vm_), n, 0.1, 0.04, cb, false)


## Reboco caído: retângulos recuados (mostram as ripas escuras) fora de vãos e entre os prumos.
static func remendos(o: CasaObra, c: Dictionary, vaos: Array) -> Array:
	var quant := roundi(o.d * 2.6 * float(c.L) / 3.0 + o.ruina * 1.5)
	var r: Array = []
	var cr: Color = o.pal.madeira
	var tent := 0
	while r.size() < quant and tent < 25:
		tent += 1
		var w := o.re.randf_range(0.35, 0.85)
		var h := o.re.randf_range(0.35, 0.9)
		var hh: float = c.H
		if hh < h + 0.7 or c.L < w + 0.7:
			break
		var uc := o.re.randf_range(0.45 + w * 0.5, c.L - 0.45 - w * 0.5)
		var vc := o.re.randf_range(0.3 + h * 0.5, hh - 0.3 - h * 0.5)
		var ok := true
		for vao in vaos + r:
			if uc + w * 0.5 > vao.u0 - 0.12 and uc - w * 0.5 < vao.u1 + 0.12 and vc + h * 0.5 > vao.v0 - 0.12 and vc - h * 0.5 < vao.v1 + 0.12:
				ok = false
		if ok:
			r.append({"u0": uc - w * 0.5, "u1": uc + w * 0.5, "v0": vc - h * 0.5, "v1": vc + h * 0.5, "prof": 0.05,
				"lado": cr, "fundo": ConstrucaoUtil.variar(cr.darkened(0.2), o.rc, 0.2), "malha_fundo": o.madeira})
	return r


## Madeiramento da empena: prumo central e tirante, sobre o reboco.
static func empena(o: CasaObra, org: Vector3, u: Vector3, n: Vector3, pts: Array, ls: float) -> void:
	var pico := 0.0
	for q in pts:
		pico = maxf(pico, q.y)
	if pico < 0.6:
		return
	var cm := o.cor("madeira", 0.08)
	ConstrucaoUtil.viga(o.madeira, ConstrucaoUtil.ponto(org, u, ls * 0.5, 0.0), ConstrucaoUtil.ponto(org, u, ls * 0.5, pico - 0.05), n, 0.14, 0.06, cm)
	var yc := pico * 0.42
	var xs := []
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		if (a.y - yc) * (b.y - yc) <= 0.0 and absf(b.y - a.y) > 1e-4:
			xs.append(lerpf(a.x, b.x, (yc - a.y) / (b.y - a.y)))
	if xs.size() >= 2:
		ConstrucaoUtil.viga(o.madeira, ConstrucaoUtil.ponto(org, u, xs.min() + 0.05, yc), ConstrucaoUtil.ponto(org, u, xs.max() - 0.05, yc), n, 0.14, 0.05, cm)
