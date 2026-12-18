class_name ObjetoCarroca
extends RefCounted
## Carroça (caixa de tábuas, eixo, 2 rodas, varais) e roda solta. largura = comprimento (x), profundidade =
## largura da caixa (z), altura = altura total. Desgaste: raios e gomos da roda faltando; carroça tombada
## (uma roda saiu: a caixa pousa no chão do lado sem roda); roda solta deitada, encostada numa tora ou partida.


## Roda no plano XY (eixo = Z, espessura `anch`): aro de 8 gomos (laço fechado; gomos que faltam abrem o laço),
## `nr` raios e cubo de 6 lados. `faltas` = 0..1 chance de faltar gomo/raio.
static func roda_malha(m: MalhaProc.Malha, R: float, anch: float, nr: int, rng: RandomNumberGenerator, faltas: float, ir: float, cor: Color) -> void:
	var nseg := 8
	var tr := maxf(0.04, R * 0.09)
	var aneis: Array = []
	var fase := rng.randf() * TAU
	for i in nseg:
		var ph := fase + TAU * float(i) / float(nseg)
		var rad := Vector3(cos(ph), sin(ph), 0)
		var rr := R * (1.0 + rng.randf_range(-1.0, 1.0) * ir * 0.03)
		var c := rad * (rr - tr * 0.5)
		var hz := Vector3.BACK * (anch * 0.5)
		var hr := rad * (tr * 0.5)
		aneis.append(PackedVector3Array([c + hz + hr, c - hz + hr, c - hz - hr, c + hz - hr]))
	var faltam := []
	for i in nseg:
		if rng.randf() < faltas * 0.4:
			faltam.append(i)
	if faltam.is_empty():
		FormaUtil.solido(m, aneis, cor, false, false, Transform3D.IDENTITY, true)
	else:                                      # laço aberto: cada trecho contínuo vira um sólido com tampas
		var corrente: Array = []
		for k in nseg:
			var s: int = (int(faltam[0]) + 1 + k) % nseg
			if faltam.has(s):
				_trecho(m, aneis, corrente, cor)
				corrente = []
			else:
				if corrente.is_empty():
					corrente.append(s)
				corrente.append((s + 1) % nseg)
		_trecho(m, aneis, corrente, cor)
	var rh := maxf(0.06, R * 0.14)
	for i in nr:
		if rng.randf() < faltas * 0.35:
			continue
		var ph := fase + TAU * (float(i) + 0.5) / float(nr)
		var rad := Vector3(cos(ph), sin(ph), 0)
		var base := Basis(rad.cross(Vector3.BACK), rad, Vector3.BACK)
		FormaUtil.tabua(m, Transform3D(base, rad * rh * 0.5), R - tr * 0.8 - rh * 0.5, maxf(0.04, R * 0.08), anch * 0.55, cor * 0.9,
			{"tampa_ini": false, "tampa_fim": false})
	FormaUtil.cilindro(m, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -anch * 0.6)), 6, rh, rh * 0.9, anch * 1.2, cor * 0.8, cor * 0.8)


static func carroca(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var d: float = q.profundidade
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var Rw := clampf(h * 0.4, 0.3, 0.9)
	var anch := 0.08
	var y0 := Rw + 0.07
	var zw := d * 0.5 + anch * 0.5 + 0.03
	var tomba := rng.randf() < (de - 0.3) * 1.8
	var nb := clampi(int(q.detalhes) / 3, 2, 3)
	var cb := ObjetoCor.madeira(pal, rng, de)
	var m: MalhaProc.Malha = P.madeira
	FormaUtil.caixa(m, FormaUtil.xf(Vector3(0, y0, 0)), Vector3(w, 0.06, d), cb * 0.8, {"rng": rng, "jitter": 0.01})
	var alto_p := h - y0 - 0.03
	var carga := rng.randi_range(0, 2)            # carga: caixas, tonelzinho ou trouxa sobre o piso
	for k in carga:
		var cc := ObjetoCor.madeira(pal, rng, de)
		var px := rng.randf_range(-0.3, 0.3) * w
		var pz := rng.randf_range(-0.2, 0.2) * d
		var tipo := rng.randi_range(0, 2)
		if tipo == 0:
			FormaUtil.caixa(m, FormaUtil.xf(Vector3(px, y0 + 0.03 + 0.14, pz), Vector3(0, rng.randf() * TAU, 0)), Vector3(0.4, 0.28, 0.34) * rng.randf_range(0.8, 1.2), cc * 0.9, {"rng": rng, "jitter": 0.03})
		elif tipo == 1:
			FormaUtil.cilindro(m, FormaUtil.xf(Vector3(px, y0 + 0.03, pz)), 6, 0.17, 0.17, 0.4, cc * 0.8, cc, true, true)
		else:
			FormaUtil.blob(P.ferro, Vector3(px, y0 + 0.16, pz), Vector3(0.3, 0.2, 0.22), Color(0.14, 0.12, 0.09), Color(0.3, 0.26, 0.19), {"rng": rng, "ruido": null, "amp": 0.15, "achatar": 0.6, "sub": 0})
	for sz in [-1.0, 1.0]:
		for k in nb:
			if rng.randf() < de * 0.25:
				continue
			var hb := alto_p / float(nb)
			FormaUtil.caixa(m, FormaUtil.xf(Vector3(rng.randf_range(-1.0, 1.0) * ir * 0.04, y0 + 0.03 + (float(k) + 0.5) * hb, float(sz) * (d * 0.5 - 0.02)),
				Vector3(0, 0, rng.randf_range(-1.0, 1.0) * ir * 0.02)), Vector3(w * rng.randf_range(0.95, 1.0), hb * 0.9, 0.04), ObjetoCor.madeira(pal, rng, de))
	for k in nb:                               # fundo (traseira) e frente baixa
		if rng.randf() < de * 0.3:
			continue
		FormaUtil.caixa(m, FormaUtil.xf(Vector3(-w * 0.5 + 0.02, y0 + 0.03 + (float(k) + 0.5) * alto_p / float(nb), 0)),
			Vector3(0.04, alto_p / float(nb) * 0.9, d - 0.06), ObjetoCor.madeira(pal, rng, de))
	for sz in [-1.0, 1.0]:                     # varais: do chão até a frente da caixa (curtos se tombada)
		var fim := Vector3(w * 0.5 + (0.3 if tomba else 0.9), (y0 if tomba else 0.06), float(sz) * d * 0.3)
		FormaUtil.viga(m, Vector3(w * 0.5 - 0.1, y0 - 0.02, float(sz) * d * 0.3), fim, 0.07, 0.07, ObjetoCor.madeira(pal, rng, de), {"quebra": 0.2 if tomba else 0.0, "rng": rng})
	var za := zw
	var cr := ObjetoCor.madeira(pal, rng, de) * 0.9
	var nr := clampi(int(q.detalhes), 4, 10)
	var eixo_a := Vector3(0, Rw, -(d * 0.5 if tomba else zw))
	FormaUtil.haste(P.ferro, eixo_a, Vector3(0, Rw, zw), 0.05, 0.05, 6, ObjetoCor.ferro(pal, rng), ObjetoCor.ferro(pal, rng))
	var roda_a := MalhaProc.Malha.new()
	roda_malha(roda_a, Rw, anch, nr, rng, de * (0.8 if tomba else 0.6), ir, cr)
	roda_a.transformar(Transform3D(Basis.IDENTITY, Vector3(0, Rw, za)))
	FormaUtil.anexar(m, roda_a)
	if tomba:                                  # sem a outra roda: gira em torno do pé da roda que sobrou
		var th := -atan((Rw - 0.05) / (zw + d * 0.5))
		var piv := Vector3(0, 0, zw)
		ObjetoConjunto.transformar_partes(P, Transform3D(Basis.IDENTITY, piv) * Transform3D(Basis(Vector3.RIGHT, th), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -piv))
		var rb := MalhaProc.Malha.new()          # a roda que caiu fica no chão ao lado
		roda_malha(rb, Rw, anch, nr, rng, 0.8, ir, cr)
		rb.transformar(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(-w * 0.15, anch * 0.6, -zw - Rw - 0.35)))
		FormaUtil.anexar(P.madeira, rb)
	else:
		var rb := MalhaProc.Malha.new()
		roda_malha(rb, Rw, anch, nr, rng, de * 0.6, ir, cr)
		rb.transformar(Transform3D(Basis.IDENTITY, Vector3(0, Rw, -zw)))
		FormaUtil.anexar(m, rb)
	return {"partes": P}


## Roda solta: deitada, partida (deitada com gomos/raios faltando) ou encostada numa tora.
static func roda(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var R := minf(float(q.largura), float(q.altura)) * 0.5
	var anch := clampf(float(q.profundidade), 0.05, 0.2)
	var de: float = q.desgaste
	var cr := ObjetoCor.madeira(pal, rng, de) * 0.9
	var m: MalhaProc.Malha = P.madeira
	var v := rng.randi_range(0, 2)
	var rm := MalhaProc.Malha.new()
	roda_malha(rm, R, anch, clampi(int(q.detalhes), 4, 10), rng, de * (1.4 if v == 1 else 0.6), q.irregularidade, cr)
	if v == 2:                                 # encostada: a borda de baixo no chão e a face de baixo sobre uma tora
		var tau_ := rng.randf_range(1.0, 1.2)
		var rl := 0.1
		var zl := (-(rl + anch * 0.5) - rl * sin(tau_)) / cos(tau_)
		rm.transformar(Transform3D(Basis(Vector3.RIGHT, -tau_), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, R, 0)))
		FormaUtil.anexar(m, rm)
		FormaUtil.cilindro(m, Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-R * 0.9, rl, zl)), 6, rl, rl * 0.9, R * 1.8, cr * 0.7, cr * 0.7)
	else:                                      # deitada
		rm.transformar(Transform3D(Basis(Vector3.RIGHT, PI * 0.5) , Vector3(0, anch * 0.6, 0)))
		FormaUtil.anexar(m, rm)
	return {"partes": P, "col": PackedVector3Array(), "sem_col": v != 2}


static func _trecho(m: MalhaProc.Malha, aneis: Array, idx: Array, cor: Color) -> void:
	if idx.size() < 2:
		return
	var rs: Array = []
	for i in idx:
		rs.append(aneis[i])
	FormaUtil.solido(m, rs, cor, true, true)
