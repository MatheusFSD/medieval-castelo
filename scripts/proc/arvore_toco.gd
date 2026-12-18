class_name ArvoreToco
extends RefCounted
## Corpo do toco: tronco curto de 6 lados, pé alargado, topo LASCADO (cantos em alturas diferentes e uma
## lasca comprida) com a madeira clara do corte. As raízes vêm do esqueleto (ArvoreEsqueleto._raizes).


static func corpo(m: MalhaProc.Malha, q: Dictionary, pal: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = q.altura
	var r: float = q.espessura
	var rot := rng.randf() * TAU
	var des := float(q.desgaste)
	var pe := ArvoreCor.escurecer(pal.casca, des)
	var corte := Color(0.52, 0.48, 0.42) * lerpf(1.0, 0.6, des)
	var aneis := [FormaUtil.anel_poly(-0.05, 6, r * 1.7, r * 1.7, rot),
		FormaUtil.anel_poly(h * 0.28, 6, r * 1.2, r * 1.2, rot + 0.1),
		FormaUtil.anel_poly(h * 0.72, 6, r * 1.02, r * 1.0, rot + 0.15),
		FormaUtil.anel_poly(h, 6, r * 0.96, r * 0.92, rot + 0.2)]
	for j in aneis.size():                     # casca irregular
		var a: PackedVector3Array = aneis[j]
		for k in a.size():
			a[k] = a[k] * Vector3(1.0 + rng.randf_range(-0.1, 0.1), 1.0, 1.0 + rng.randf_range(-0.1, 0.1))
		aneis[j] = a
	var topo: PackedVector3Array = aneis[3]
	var lasca := rng.randi_range(0, 5)
	for k in topo.size():                      # topo partido: cantos em alturas diferentes + uma lasca
		var dy := rng.randf_range(-0.14, 0.1) * h
		if k == lasca:
			dy = h * rng.randf_range(0.35, 0.6)
		elif k == (lasca + 1) % 6 or k == (lasca + 5) % 6:
			dy = h * 0.14
		topo[k] = topo[k] + Vector3(0, dy, 0)
	aneis[3] = topo
	FormaUtil.solido(m, aneis, [pe * 0.8, pe, pe.lerp(corte, 0.35), corte], false, true)
