class_name ObjetoPoco
extends RefCounted
## Poço: anel de pedras irregulares em blocos (2 fiadas), vazio escuro no meio, 2 postes, travessa, sarilho com
## corda e balde e telhadinho de tábuas. largura/profundidade = diâmetro externo, altura = altura total.
## Desgaste: um lado do anel desmorona (blocos caem no chão), poste caído, balde tombado, telhado some.


static func poco(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var h: float = q.altura
	var Ro := (float(q.largura) + float(q.profundidade)) * 0.25
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var t := 0.26
	var Rm := Ro - t * 0.5
	var hr := clampf(h * 0.36, 0.45, 0.9)
	var nb := clampi(int(q.detalhes), 5, 12)
	var cursos := 2 + int(rng.randf() < 0.4)
	var hb := hr / float(cursos)
	var desmorona := de > 0.3 and rng.randf() < de + 0.2
	var arco0 := rng.randf() * TAU
	var arco_len := (0.15 + de * 0.6) * TAU
	var fa := FormaUtil.anel_poly(0.14, 8, Rm - t * 0.5, Rm - t * 0.5)
	FormaUtil.leque(P.ferro, Vector3(0, 0.14, 0), fa, Color(0.02, 0.02, 0.02))      # o vazio do poço
	for c in cursos:
		for i in nb:
			var fi := TAU * (float(i) + 0.5 * float(c)) / float(nb)
			var cai := desmorona and c == cursos - 1 and fposmod(fi - arco0, TAU) < arco_len
			var tam := Vector3(TAU * Rm / float(nb) * 1.04, hb * rng.randf_range(0.92, 1.05), t * rng.randf_range(0.9, 1.15))
			var pos := Vector3(sin(fi) * Rm, (float(c) + 0.5) * hb, cos(fi) * Rm)
			var giro := Basis(Vector3.UP, fi + rng.randf_range(-1.0, 1.0) * ir * 0.1)
			if cai:
				if rng.randf() < 0.6:           # o bloco caído repousa no chão, fora do anel
					var rf := Rm + rng.randf_range(0.25, 0.7)
					var fj := fi + rng.randf_range(-0.2, 0.2)
					FormaUtil.caixa(P.pedra, Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, rng.randf_range(-0.2, 0.2)),
						Vector3(sin(fj) * rf, tam.y * 0.5, cos(fj) * rf)), tam * 0.9, ObjetoCor.pedra(pal, rng), {"rng": rng, "jitter": 0.12})
				continue
			FormaUtil.caixa(P.pedra, Transform3D(giro, pos), tam, ObjetoCor.pedra(pal, rng) * (0.8 + 0.2 * float(c)), {"rng": rng, "jitter": 0.1})
	# postes: um pode ter caído (apoiado na borda do anel); sem os dois de pé não há sarilho nem telhado
	var caido := -1
	if de > 0.45 and rng.randf() < de:
		caido = rng.randi_range(0, 1)
	var cw := ObjetoCor.madeira(pal, rng, de)
	for s in 2:
		var x := (-1.0 if s == 0 else 1.0) * Rm
		if s == caido:
			FormaUtil.viga(P.madeira, Vector3(x * 0.95, hr, 0.1), Vector3(x * 0.95 + (1.0 if s == 1 else -1.0) * 0.5, 0.07, 1.1 + h * 0.3), 0.13, 0.13, cw, {"quebra": 0.2, "rng": rng})
		else:
			FormaUtil.tabua(P.madeira, Transform3D(Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.05), Vector3(x, hr - 0.06, 0)),
				h - hr + 0.06, 0.13, 0.13, cw, {"quebra": 0.1 if de > 0.6 else 0.0, "rng": rng})
	var bx := rng.randf_range(-0.15, 0.15) * Rm
	var cb := ObjetoCor.madeira(pal, rng, de)
	if caido < 0:
		var yw := h - 0.45
		FormaUtil.viga(P.madeira, Vector3(-Rm, h - 0.1, 0), Vector3(Rm, h - 0.1, 0), 0.1, 0.1, cw)     # travessa
		FormaUtil.haste(P.madeira, Vector3(-Rm, yw, 0), Vector3(Rm, yw, 0), 0.065, 0.065, 6, cb, cb)  # sarilho
		FormaUtil.haste(P.madeira, Vector3(Rm + 0.02, yw, 0), Vector3(Rm + 0.2, yw + 0.12, 0.2), 0.025, 0.025, 4, cb, cb)  # manivela
		var by := hr + 0.28
		var cc := ObjetoCor.ferro(pal, rng)
		var corda := PackedVector3Array([Vector3(bx, yw, 0), Vector3(bx + 0.01, (yw + by) * 0.5, 0.02), Vector3(bx, by + 0.2, 0)])
		FormaUtil.tubo(P.ferro, corda, PackedFloat32Array([0.02, 0.02, 0.02]), 3, pal.corda, pal.corda)
		_balde(P, Transform3D(Basis.IDENTITY, Vector3(bx, by, 0)), pal, rng, cb, cc)
		if int(q.complexidade) >= 1 and de < 0.8 and rng.randf() < 0.65:    # telhadinho de tábuas
			for sz in [-1.0, 1.0]:
				FormaUtil.caixa(P.madeira, Transform3D(Basis(Vector3.RIGHT, float(sz) * -0.62), Vector3(0, h + 0.06, float(sz) * Ro * 0.62)),
					Vector3(Rm * 2.0 + 0.5, 0.05, Ro * 1.3), ObjetoCor.madeira(pal, rng, de), {"rng": rng, "jitter": 0.015})
	else:                                      # balde tombado no chão
		_balde(P, Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, PI * 0.5), Vector3(Rm + 0.6, 0.15, rng.randf_range(-0.3, 0.3))),
			pal, rng, cb, ObjetoCor.ferro(pal, rng))
	return {"partes": P, "col": ObjetoConjunto.pontos_cilindro(Vector3.ZERO, Vector3(0, hr, 0), Ro, 8), "enterro": 0.03}


static func _balde(P: Dictionary, xf: Transform3D, pal: Dictionary, rng: RandomNumberGenerator, cb: Color, cf: Color) -> void:
	FormaUtil.cilindro(P.madeira, xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.14, 0)), 6, 0.12, 0.15, 0.28, cb * 0.8, cb, true, false)
	FormaUtil.solido(P.ferro, [FormaUtil.anel_poly(-0.1, 6, 0.134, 0.134), FormaUtil.anel_poly(-0.07, 6, 0.138, 0.138)], cf, false, false, xf)
	FormaUtil.solido(P.ferro, [FormaUtil.anel_poly(0.12, 6, 0.152, 0.152), FormaUtil.anel_poly(0.14, 6, 0.152, 0.152)], cf, false, false, xf)
