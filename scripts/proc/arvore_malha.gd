class_name ArvoreMalha
extends RefCounted
## Do esqueleto (ArvoreEsqueleto) à malha: poda para caber no orçamento de triângulos, galhos como tubos de
## poucos lados (tronco 5-6, galhos 3-4, pontas fechando em ponto) e as copas (blobs de folhagem presos às
## pontas). Devolve {"madeira": Malha, "folhagem": Malha}.

const TRIS_BLOB := 20


## Orçamento (triângulos) por tipo.
static func orcamento(tipo: String) -> int:
	match tipo:
		"arbusto", "arbusto_seco":
			return 195
		"toco":
			return 145
		_:
			return 690


static func lados_de(g: Dictionary) -> int:
	var r0: float = g.raios[0]
	if g.nivel == 0 and r0 > 0.12:
		return 6
	if g.raiz:
		return 4 if r0 > 0.1 else 3
	return 4 if r0 > 0.1 else 3


static func _tris(g: Dictionary) -> int:
	var n: int = (g.pts as PackedVector3Array).size() - 1
	var l := lados_de(g)
	if g.raios[n] < 0.003:                      # fecha em ponta: o último segmento tem só `l` triângulos
		return l * 2 * (n - 1) + l
	return l * 2 * n + (l - 2)                  # termina em tampa


static func construir(q: Dictionary, galhos: Array) -> Dictionary:
	var rng := RuidoProc.rng(q.seed, 5)
	var cfg := ArvoreConfig.de(q)
	var pal := ArvoreCor.paleta(q.paleta)
	var des: float = q.desgaste
	var orc := orcamento(q.tipo)
	var reserva := int(float(orc) * (0.65 if q.tipo == "arbusto" else 0.45) * float(q.copa)) if bool(cfg.copa) else 0
	var vivo := _podar(galhos, orc - reserva)
	var mad := MalhaProc.Malha.new()
	var cor_pe := ArvoreCor.escurecer(pal.casca, des)
	var cor_alta := ArvoreCor.escurecer(pal.casca_alta, des)
	var usado := 0
	if q.tipo == "toco":
		ArvoreToco.corpo(mad, q, pal, rng)
		usado = 36
	for k in galhos.size():
		if not vivo[k]:
			continue
		var g: Dictionary = galhos[k]
		var f := rng.randf_range(0.88, 1.1)
		var ca := cor_pe.lerp(cor_alta, 0.0 if g.nivel == 0 else 0.35) * f
		var cb := cor_pe.lerp(cor_alta, 0.45 if g.nivel == 0 else 1.0) * f
		if g.raiz:
			ca = cor_pe * 0.8
			cb = cor_pe * 0.65
		FormaUtil.tubo(mad, g.pts, g.raios, lados_de(g), ca, cb, {"rng": rng, "jitter": 0.1 if g.nivel == 0 else 0.04})
		usado += _tris(g)
	var folha := MalhaProc.Malha.new()
	if bool(cfg.copa):
		_copas(folha, q, cfg, pal, galhos, vivo, rng, (orc - usado) / TRIS_BLOB)
	FormaUtil.variar(mad, rng, 0.05)
	return {"madeira": mad, "folhagem": folha}


## Remove (por ordem: nível mais fundo, galho mais fino) os galhos folha até caber em `orc` triângulos.
## Tronco, hastes e raízes ficam.
static func _podar(galhos: Array, orc: int) -> Array:
	var vivo := []
	var filhos := []
	var total := 0
	for g in galhos:
		vivo.append(true)
		filhos.append(0)
		total += _tris(g)
	for g in galhos:
		if g.pai >= 0 and not g.raiz:
			filhos[g.pai] += 1
	while total > orc:
		var pior := -1
		for k in galhos.size():
			var g: Dictionary = galhos[k]
			if not vivo[k] or g.raiz or g.nivel == 0 or filhos[k] > 0:
				continue
			if pior < 0 or g.nivel > galhos[pior].nivel or (g.nivel == galhos[pior].nivel and g.raios[0] < galhos[pior].raios[0]):
				pior = k
		if pior < 0:
			break
		vivo[pior] = false
		total -= _tris(galhos[pior])
		filhos[galhos[pior].pai] -= 1
	return vivo


## Copas: aglomerados de blobs (achatados, deformados por fBm) presos às pontas dos galhos a partir do nível
## `copa_nivel`. `copa` (densidade) e o desgaste decidem quantas pontas ganham folha; o orçamento limita o total.
static func _copas(folha: MalhaProc.Malha, q: Dictionary, cfg: Dictionary, pal: Dictionary, galhos: Array,
		vivo: Array, rng: RandomNumberGenerator, max_blobs: int) -> void:
	var ruido := RuidoProc.fbm(q.seed, 6, 1.0, 2, 0.5)
	var ancoras := []
	var tem_filho := {}
	for g in galhos:
		if g.pai >= 0 and not g.raiz:
			tem_filho[g.pai] = true
	for k in galhos.size():
		var g: Dictionary = galhos[k]
		if not vivo[k] or g.raiz or g.nivel < int(cfg.copa_nivel):
			continue
		if tem_filho.has(k) and rng.randf() < 0.75:
			continue
		var pts: PackedVector3Array = g.pts
		ancoras.append({"p": pts[pts.size() - 2].lerp(pts[pts.size() - 1], 0.6), "f": clampf(float(g.pts[0].distance_to(pts[pts.size() - 1])) / 1.6, 0.75, 1.25)})
		if pts.size() > 3 and rng.randf() < 0.3:           # um blob no meio do galho também
			ancoras.append({"p": pts[pts.size() / 2], "f": 0.7})
	var dens := clampf(float(q.copa) * (1.0 - float(q.desgaste) * 0.5), 0.0, 1.0)
	var alvo := roundi(ancoras.size() * lerpf(0.25, 1.0, dens))
	for k in range(ancoras.size() - 1, 0, -1):             # embaralha (determinístico) e fica com os primeiros
		var j := rng.randi_range(0, k)
		var tmp = ancoras[k]
		ancoras[k] = ancoras[j]
		ancoras[j] = tmp
	var raio_base: float = cfg.copa_raio * (0.8 + 0.35 * float(q.copa))
	var seco := float(q.desgaste)
	var feitos := 0
	for k in mini(alvo, ancoras.size()):
		var a: Dictionary = ancoras[k]
		var r: float = raio_base * a.f * rng.randf_range(0.8, 1.25)
		var n_extra := 1 + int(rng.randf() < 0.5 * dens)
		for e in n_extra + 1:
			if feitos >= max_blobs:
				return
			var rr := r if e == 0 else r * rng.randf_range(0.55, 0.8)
			var off := Vector3.ZERO if e == 0 else Vector3(rng.randf_range(-1, 1), rng.randf_range(0.0, 0.8), rng.randf_range(-1, 1)).normalized() * r * 0.75
			_blob(folha, a.p + Vector3(0, r * 0.25, 0) + off, rr, pal, seco, rng, ruido)
			feitos += 1
	for k in int(cfg.get("blobs_base", 0)):                # arbustos: massa baixa rente ao chão
		if feitos >= max_blobs:
			return
		var ang := rng.randf() * TAU
		var d := rng.randf_range(0.15, 0.4) * float(q.largura)
		_blob(folha, Vector3(cos(ang) * d, float(q.altura) * 0.2, sin(ang) * d), rng.randf_range(0.8, 1.2) * cfg.copa_raio, pal, seco, rng, ruido)
		feitos += 1


static func _blob(folha: MalhaProc.Malha, c: Vector3, r: float, pal: Dictionary, seco: float,
		rng: RandomNumberGenerator, ruido: FastNoiseLite) -> void:
	var topo := (pal.folha_topo as Color).lerp(Color(0.2, 0.16, 0.07), seco * 0.5) * rng.randf_range(0.85, 1.15)
	var baixo := (pal.folha_baixo as Color) * rng.randf_range(0.9, 1.1)
	FormaUtil.blob(folha, c, Vector3(r, r * rng.randf_range(0.62, 0.82), r), baixo, topo,
		{"rng": rng, "ruido": ruido, "amp": 0.4, "achatar": 0.55, "sub": 0})
