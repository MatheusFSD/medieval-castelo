class_name ObjetoRecipientes
extends RefCounted
## Barril, caixote e pilha de caixotes. Cada construtor devolve {"partes": {superfície: Malha}, "col": pontos}
## (col opcional: sem ele o gerador usa o casco dos pontos extremos).


## Barril de aduelas com barriga (3 anéis de altura), aros de ferro e tampa rebaixada. Cada aduela é uma
## fita de dupla face (mostra o lado de dentro quando as vizinhas faltam). Desgaste: aduelas faltando, aro
## caído no chão, tampa quebrada ou sumida, e até tombado de lado.
static func barril(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var h: float = q.altura
	var R := (float(q.largura) + float(q.profundidade)) * 0.25
	var n := clampi(int(q.detalhes), 6, 14)
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var meia := PI / float(n)
	var ang0 := rng.randf() * TAU
	var faltam := {}
	var ini := rng.randi_range(0, n - 1)
	for k in int(round(de * float(n) * 0.3)):
		faltam[(ini + k) % n] = true
	for k in n:
		if faltam.has(k):
			continue
		var ac := ang0 + TAU * float(k) / float(n)
		var jr := 1.0 + rng.randf_range(-0.04, 0.04) * (0.3 + ir)
		var corte := rng.randf_range(0.0, 0.05) * h * ir
		var aneis := []
		for j in 3:
			var f := float(j) * 0.5
			var rj := R * (0.84 + 0.16 * sin(PI * f)) * jr / cos(meia)
			var y := h * f - (corte if j == 2 else 0.0)
			aneis.append(PackedVector3Array([Vector3(sin(ac - meia) * rj, y, cos(ac - meia) * rj),
				Vector3(sin(ac + meia) * rj, y, cos(ac + meia) * rj)]))
		var c := ObjetoCor.madeira(pal, rng, de)
		FormaUtil.solido(P.madeira, aneis, [c * 0.7, c, c * 0.9], false, false)
	# aros de ferro (2, ou 3 com complexidade alta); o de cima pode ter caído e ficar no chão
	var fr := [0.14, 0.86] if int(q.complexidade) < 2 else [0.12, 0.5, 0.88]
	var caido := rng.randf() < (de - 0.2) * 1.3
	for i in fr.size():
		var f: float = fr[i]
		var r_aro := R * (0.84 + 0.16 * sin(PI * f)) / cos(meia) + 0.012
		var cf := ObjetoCor.ferro(pal, rng)
		if caido and i == fr.size() - 1:
			var rg := R * 1.2 / cos(meia)
			var off := Vector3(rng.randf_range(0.0, 0.25) * R, 0.035, rng.randf_range(0.0, 0.25) * R)
			FormaUtil.solido(P.ferro, [FormaUtil.anel_poly(-0.03, n, rg, rg, ang0 + meia), FormaUtil.anel_poly(0.03, n, rg, rg, ang0 + meia),
				FormaUtil.anel_poly(0.03, n, rg - 0.05, rg - 0.05, ang0 + meia)], cf, false, false,
				Transform3D(Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12)), off))
		else:
			FormaUtil.solido(P.ferro, [FormaUtil.anel_poly(h * f - 0.028, n, r_aro, r_aro, ang0 + meia),
				FormaUtil.anel_poly(h * f + 0.028, n, r_aro, r_aro, ang0 + meia)], cf, false, false)
	# fundo e tampa (rebaixada; com desgaste perde fatias ou some, deixando ver o escuro lá dentro)
	var r0 := R * 0.84
	FormaUtil.solido(P.madeira, [FormaUtil.anel_poly(0.02, n, r0, r0, ang0 + meia)], ObjetoCor.madeira(pal, rng, de) * 0.6, true, false)
	var rt := r0 * 0.97
	var pts := FormaUtil.anel_poly(h - 0.06, n, rt, rt, ang0 + meia)
	if rng.randf() < (de - 0.35):
		FormaUtil.leque(P.ferro, Vector3(0, h * 0.5, 0), FormaUtil.anel_poly(h * 0.5, n, rt, rt, ang0 + meia), Color(0.03, 0.025, 0.02))
	else:
		var puladas := []
		if rng.randf() < de * 1.3:
			var p0 := rng.randi_range(0, n - 1)
			for k in rng.randi_range(1, maxi(1, n / 4)):
				puladas.append((p0 + k) % n)
		FormaUtil.leque(P.madeira, Vector3(0, h - 0.06, 0), pts, ObjetoCor.madeira(pal, rng, de), puladas)
		if not puladas.is_empty():             # fundo escuro por baixo do buraco da tampa
			FormaUtil.leque(P.ferro, Vector3(0, h * 0.6, 0), FormaUtil.anel_poly(h * 0.6, n, rt, rt, ang0 + meia), Color(0.03, 0.025, 0.02))
	var col := ObjetoConjunto.pontos_cilindro(Vector3(0, 0, 0), Vector3(0, h, 0), R * 0.95, 8)
	if rng.randf() < (de - 0.25) * 1.4:       # tombado de lado, rolado ao acaso
		var giro := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, PI * 0.5 * (1.0 if rng.randf() < 0.5 else -1.0))
		var xf := Transform3D(giro, giro * Vector3(0, -h * 0.5, 0))
		ObjetoConjunto.transformar_partes(P, xf)
		for k in col.size():
			col[k] = xf * col[k]
	return {"partes": P, "col": col}


## Um caixote (sem colisor): núcleo escuro + `ns` ripas por face (as que faltam mostram o escuro), postes de
## canto e travessas em X opcionais, tampa (às vezes torta). Base em y = 0, centrado.
static func caixote_malha(tam: Vector3, ns: int, rng: RandomNumberGenerator, de: float, ir: float, pal: Dictionary, op: Dictionary) -> Dictionary:
	var P := ObjetoCor.partes()
	var m: MalhaProc.Malha = P.madeira
	var w := tam.x
	var h := tam.y
	var d := tam.z
	var t := 0.03
	FormaUtil.caixa(m, FormaUtil.xf(Vector3(0, h * 0.5, 0)), Vector3(w - 2.0 * t + 0.01, h - 0.01, d - 2.0 * t + 0.01), Color(0.07, 0.06, 0.05))
	var alt := h / float(ns)
	for cara in 4:
		var yaw := PI * 0.5 * float(cara)
		var meio := (d if cara % 2 == 0 else w) * 0.5
		var largo := (w if cara % 2 == 0 else d - 2.0 * t)
		for i in ns:
			if rng.randf() < de * 0.35:
				continue
			var tilt := rng.randf_range(-1.0, 1.0) * ir * 0.05
			var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt)
			var pos := Vector3(sin(yaw), 0, cos(yaw)) * (meio - t * 0.5) + Vector3(0, (float(i) + 0.5) * alt, 0)
			FormaUtil.caixa(m, Transform3D(basis, pos), Vector3(largo * (1.0 - ir * 0.05 * rng.randf()), alt * 0.82, t), ObjetoCor.madeira(pal, rng, de))
	if op.get("postes", false):
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				FormaUtil.caixa(m, FormaUtil.xf(Vector3(sx * (w * 0.5 - t * 0.6), h * 0.5, sz * (d * 0.5 - t * 0.6))), Vector3(t * 1.5, h, t * 1.5), ObjetoCor.madeira(pal, rng, de))
	if op.get("x", false):
		for sz in [-1.0, 1.0]:
			var zf: float = sz * (d * 0.5 + 0.005)
			FormaUtil.viga(m, Vector3(-w * 0.5 + 0.06, 0.06, zf), Vector3(w * 0.5 - 0.06, h - 0.06, zf), 0.07, 0.025, ObjetoCor.madeira(pal, rng, de))
			FormaUtil.viga(m, Vector3(w * 0.5 - 0.06, 0.06, zf), Vector3(-w * 0.5 + 0.06, h - 0.06, zf), 0.07, 0.025, ObjetoCor.madeira(pal, rng, de))
	if op.get("tampa", true):
		var tampa := MalhaProc.Malha.new()
		var nt := 3
		for i in nt:
			if rng.randf() < de * 0.35:
				continue
			var x := (float(i) + 0.5) / float(nt) * w - w * 0.5
			FormaUtil.caixa(tampa, FormaUtil.xf(Vector3(x, h + 0.015, 0), Vector3(0, rng.randf_range(-1.0, 1.0) * ir * 0.1, 0)),
				Vector3(w / float(nt) * 0.92, 0.03, d + 0.04), ObjetoCor.madeira(pal, rng, de))
		if de > 0.45 or rng.randf() < ir * 0.3:       # tampa torta: gira em torno de uma aresta
			var lado := 1.0 if rng.randf() < 0.5 else -1.0
			var piv := Vector3(lado * w * 0.5, h, 0)
			var ang := -lado * rng.randf_range(0.12, 0.45) * clampf(de + 0.3, 0.3, 1.0)
			tampa.transformar(Transform3D(Basis.IDENTITY, piv) * Transform3D(Basis(Vector3.BACK, ang), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -piv))
		FormaUtil.anexar(m, tampa)
	return P


static func caixote(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var pal := ObjetoCor.paleta(q.paleta)
	var ns := clampi(int(q.detalhes) / 2, 2, 6)
	var cx := int(q.complexidade)
	var P := caixote_malha(Vector3(q.largura, q.altura, q.profundidade), ns, rng, q.desgaste, q.irregularidade, pal,
		{"postes": cx >= 1, "x": cx >= 1 and rng.randf() < 0.55, "tampa": true})
	return {"partes": P}


## 2-4 caixotes empilhados tortos (colunas lado a lado; cada um girado, deslocado e levemente inclinado).
static func pilha(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var pal := ObjetoCor.paleta(q.paleta)
	var n := clampi(int(q.detalhes) / 3, 2, 4)
	var ncol := 2 if n >= 3 else 1
	var bw: float = float(q.largura) / (1.04 * float(ncol)) if ncol == 2 else float(q.largura) * 0.7
	var bh: float = float(q.altura) / 2.0
	var bd: float = float(q.profundidade) * 0.92
	var ir: float = q.irregularidade
	var altura_col := PackedFloat32Array([0.0, 0.0])
	var P := ObjetoCor.partes()
	for i in n:
		var col := i % ncol
		var tam := Vector3(bw, bh, bd) * rng.randf_range(0.92, 1.06)
		var topo := (i + ncol) >= n                      # o último de cada coluna leva tampa
		var Pc := caixote_malha(tam, 2, rng, q.desgaste, ir, pal, {"tampa": topo})
		var x := (float(col) - 0.5 * float(ncol - 1)) * bw * 1.04 + rng.randf_range(-1.0, 1.0) * ir * 0.1
		var pos := Vector3(x, altura_col[col] - 0.01, rng.randf_range(-1.0, 1.0) * ir * 0.08)
		var giro := Basis(Vector3.UP, rng.randf_range(-1.0, 1.0) * (0.05 + ir * 0.4)) * Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * ir * 0.08)
		ObjetoConjunto.transformar_partes(Pc, Transform3D(giro, pos))
		for k in Pc:
			FormaUtil.anexar(P[k], Pc[k])
		altura_col[col] += tam.y
	return {"partes": P}
