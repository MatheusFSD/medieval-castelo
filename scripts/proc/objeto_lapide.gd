class_name ObjetoLapide
extends RefCounted
## Lápides e túmulos. Pedra = MalhaProc.poliedro (semiespaços) + cortes de plano (lascas); a seed escolhe a
## forma: arco, cruz, laje em pé, obelisco baixo, cruz celta tosca ou estaca de madeira com travessa.
## Sempre com a base enterrada (e `desgaste` afunda e inclina). largura x altura x profundidade = caixa da lápide.

const FORMAS := ["arco", "cruz", "laje", "obelisco", "celta", "estaca"]


## Caixa vertical como planos: |x| <= w/2 (levemente torta), |z| <= d/2 (afunilando para o topo), y de -enterro a `h`.
static func _caixa(w: float, h: float, d: float, enterro: float, rng: RandomNumberGenerator, ir: float, afunila := 0.05) -> Array[Plane]:
	var pl: Array[Plane] = []
	for s in [-1.0, 1.0]:
		var sg: float = s
		pl.append(Plane(Vector3(sg, rng.randf_range(-1.0, 1.0) * ir * 0.04, 0).normalized(), w * 0.5 * rng.randf_range(0.97, 1.03)))
		pl.append(Plane(Vector3(0, afunila * (1.0 if sg > 0 else 0.4), sg).normalized(), d * 0.5))
	pl.append(Plane(Vector3.DOWN, enterro))
	return pl


## Lascas: `n` planos que cortam cantos do topo e das laterais (profundidade de até 20 % do menor lado).
static func _lascas(pl: Array[Plane], w: float, h: float, d: float, n: int, rng: RandomNumberGenerator, fundo: float) -> void:
	for k in n:
		var sx := 1.0 if rng.randf() < 0.5 else -1.0
		var sz := 1.0 if rng.randf() < 0.5 else -1.0
		var nv := Vector3(sx * rng.randf_range(0.3, 1.0), rng.randf_range(0.4, 1.0), sz * rng.randf_range(0.0, 0.6)).normalized()
		var canto := Vector3(sx * w * 0.5, h * rng.randf_range(0.65, 1.0), sz * d * 0.5)
		pl.append(Plane(nv, nv.dot(canto) - rng.randf_range(0.3, 1.0) * fundo * minf(w, h) * 0.5))


## Uma lápide em `xf` (base em y = 0 local): devolve nada, escreve em P (pedra e, na estaca, madeira).
static func pedra(P: Dictionary, forma: String, w: float, h: float, d: float, de: float, ir: float, rng: RandomNumberGenerator,
		pal: Dictionary, xf: Transform3D, lascas: int) -> void:
	var cp := ObjetoCor.pedra(pal, rng)
	var enterro := 0.25 + de * 0.15
	var fundo := 0.1 + de * 0.3
	var m := MalhaProc.Malha.new()
	match forma:
		"arco", "laje":
			var pl := _caixa(w, h, d, enterro, rng, ir)
			if forma == "arco":                # arco: tangentes ao círculo de raio w/2 (3 de cada lado + topo)
				var cy := h - w * 0.5
				for sg in [-1.0, 1.0]:
					for th in [0.35, 0.8, 1.2]:
						var nv := Vector3(float(sg) * sin(th), cos(th), 0)
						pl.append(Plane(nv, nv.dot(Vector3(0, cy, 0)) + w * 0.5))
			pl.append(Plane(Vector3.UP, h))
			_lascas(pl, w, h, d, lascas, rng, fundo)
			FormaUtil.anexar(m, FormaUtil.poliedro_cor(pl, cp * 0.6, cp))
		"cruz", "celta":
			var gv := w * 0.24
			var pv := _caixa(gv, h, d, enterro, rng, ir, 0.0)
			pv.append(Plane(Vector3.UP, h))
			_lascas(pv, gv, h, d, lascas / 2, rng, fundo)
			FormaUtil.anexar(m, FormaUtil.poliedro_cor(pv, cp * 0.6, cp))
			var y1 := h * 0.58
			var ph: Array[Plane] = [Plane(Vector3.RIGHT, w * 0.5), Plane(Vector3.LEFT, w * 0.5), Plane(Vector3.UP, y1 + h * 0.1),
				Plane(Vector3.DOWN, -(y1 - h * 0.1)), Plane(Vector3.BACK, d * 0.5), Plane(Vector3.FORWARD, d * 0.5)]
			_lascas(ph, w, y1 + h * 0.1, d, lascas / 2, rng, fundo * 0.7)
			FormaUtil.anexar(m, FormaUtil.poliedro_cor(ph, cp * 0.65, cp * 1.05))
			if forma == "celta":               # aro de pedra no cruzamento: laço de 8 gomos
				var rr := w * 0.34
				var aneis: Array = []
				for i in 8:
					var a := TAU * float(i) / 8.0
					var rad := Vector3(cos(a), sin(a), 0)
					var c := Vector3(0, y1, 0) + rad * rr
					var hz := Vector3.BACK * (d * 0.4)
					var hr := rad * (w * 0.05)
					aneis.append(PackedVector3Array([c + hz + hr, c - hz + hr, c - hz - hr, c + hz - hr]))
				FormaUtil.solido(m, aneis, cp * 0.9, false, false, Transform3D.IDENTITY, true)
		"obelisco":
			d = maxf(d, w * 0.85)
			var pl: Array[Plane] = [Plane(Vector3.DOWN, enterro)]
			for k in 4:                        # 4 faces levemente inclinadas + pirâmide no topo
				var a := PI * 0.5 * float(k) + rng.randf_range(-1.0, 1.0) * ir * 0.04
				var cara := Vector3(sin(a), 0, cos(a))
				var meio := (w if k % 2 == 0 else d) * 0.5
				pl.append(Plane((cara * cos(0.07) + Vector3(0, sin(0.07), 0)).normalized(), meio))
				var np := cara * cos(1.0) + Vector3(0, sin(1.0), 0)
				pl.append(Plane(np.normalized(), np.normalized().dot(Vector3(0, h, 0))))
			_lascas(pl, w, h, d, lascas, rng, fundo * 0.6)
			FormaUtil.anexar(m, FormaUtil.poliedro_cor(pl, cp * 0.6, cp))
	FormaUtil.anexar(P.pedra, _com_xf(m, xf))
	if forma == "estaca":                      # estaca de madeira com travessa amarrada
		var cw := ObjetoCor.madeira(pal, rng, de)
		var ms := MalhaProc.Malha.new()
		FormaUtil.tabua(ms, FormaUtil.xf(Vector3(0, -enterro, 0)), h + enterro, w * 0.3, d * 0.8, cw, {"quebra": 0.15 + de * 0.2, "rng": rng})
		FormaUtil.viga(ms, Vector3(-w * 0.45, h * 0.66, 0.0), Vector3(w * 0.45, h * 0.66 + rng.randf_range(-0.05, 0.05), 0.0), d * 0.5, w * 0.12, cw * 0.9, {"quebra": 0.1, "rng": rng})
		FormaUtil.anexar(P.madeira, _com_xf(ms, xf))


static func _com_xf(m: MalhaProc.Malha, xf: Transform3D) -> MalhaProc.Malha:
	m.transformar(xf)
	return m


static func lapide(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var w: float = q.largura
	var h: float = q.altura
	var d: float = q.profundidade
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var forma: String = FORMAS[rng.randi_range(0, FORMAS.size() - 1)]
	var giro := Basis(Vector3.UP, rng.randf_range(-1.0, 1.0) * ir * 0.3) * Basis(Vector3.RIGHT, rng.randf_range(-1.0, 1.0) * (ir * 0.2 + de * 0.12)) \
		* Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * (ir * 0.2 + de * 0.12))
	var xf := Transform3D(giro, Vector3(0, -de * 0.25 * h, 0))
	pedra(P, forma, w, h, d, de, ir, rng, pal, xf, 1 + int(de * 3.0) + int(q.detalhes) / 6)
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, h * 0.5, 0), Vector3(w * 0.9, h, d * 0.9)), "so_xz": true}


## Túmulo: montinho de terra, laje rachada em duas partes (uma levantada) por cima e lápide à cabeceira.
static func tumulo(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var L: float = q.largura
	var W: float = q.profundidade
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var terra: Color = pal.terra
	var ruido := RuidoProc.fbm(q.seed, 8, 1.2, 2, 0.5)
	FormaUtil.blob(P.pedra, Vector3(L * 0.08, 0.04, 0), Vector3(L * 0.46, 0.3, W * 0.46), terra * 0.6, terra * 1.2,
		{"rng": rng, "ruido": ruido, "amp": 0.18, "achatar": 0.2, "sub": 1})
	var cp := ObjetoCor.pedra(pal, rng) * 0.9
	var ls := L * 0.62
	var ws := W * 0.7
	var ang := rng.randf_range(-0.5, 0.5)
	var corte := Vector3(cos(ang), 0, sin(ang))
	for lado in 2:
		var s := 1.0 if lado == 0 else -1.0
		var pl: Array[Plane] = [Plane(Vector3.RIGHT, ls * 0.5), Plane(Vector3.LEFT, ls * 0.5), Plane(Vector3.BACK, ws * 0.5),
			Plane(Vector3.FORWARD, ws * 0.5), Plane(Vector3.UP, 0.06), Plane(Vector3.DOWN, 0.06),
			Plane(corte * s, -0.035)]          # meia laje de cada lado da rachadura (folga de 7 cm)
		var peca := FormaUtil.poliedro_cor(pl, cp * 0.7, cp)
		var tilt := 0.0 if lado == 0 else rng.randf_range(0.1, 0.28) * (0.5 + de)
		var eixo := Vector3(-corte.z, 0, corte.x)
		peca.transformar(Transform3D(Basis.IDENTITY, Vector3(L * 0.1, 0.27, 0)) * Transform3D(Basis(eixo, tilt * s), Vector3.ZERO))
		FormaUtil.anexar(P.pedra, peca)
	var Pl := ObjetoCor.partes()
	var forma: String = ["arco", "cruz", "laje", "estaca"][rng.randi_range(0, 3)]
	pedra(Pl, forma, W * 0.8, h, minf(W * 0.25, 0.22), de, ir, rng, pal, Transform3D(Basis(Vector3.UP, PI * 0.5 + rng.randf_range(-0.2, 0.2)) * Basis(Vector3.BACK, rng.randf_range(-1.0, 1.0) * de * 0.15), Vector3(-L * 0.5 + 0.1, 0, 0)), 1 + int(de * 3.0))
	for k in Pl:
		FormaUtil.anexar(P[k], Pl[k])
	return {"partes": P, "col": ObjetoConjunto.pontos_caixa(Vector3(0, 0.25, 0), Vector3(L, 0.5, W)), "so_xz": true}
