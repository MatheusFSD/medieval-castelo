class_name PedraForma
extends RefCounted
## As três formas do gerador de pedras (a API de uso é `GeradorPedra`). Cada função recebe os
## parâmetros JÁ normalizados e devolve uma `MalhaProc.Malha` com a base em y = -enterro e as
## dimensões pedidas, pintada e pronta para virar ArrayMesh.

const ENTERRO := 0.04            # fração da altura que a pedra afunda no chão (nada flutua num relevo)
const ENTERRO_FRAGMENTO := 0.02


## Pedra e rocha: icosfera -> cortes de Voronoi -> proporções assimétricas -> fBm radial ->
## desgaste (suavização) -> base achatada -> cor. Como cada vértice só anda ao longo da própria
## direção, a forma é uma "estrela" em torno do centro: não se auto-intersecta.
static func rocha(p: Dictionary) -> MalhaProc.Malha:
	var semente: int = p.seed
	var rng := RuidoProc.rng(semente, 1)
	var desgaste: float = p.desgaste
	var rocha_grande: bool = p.tipo == "rocha"
	var m := MalhaProc.icosfera(p.complexidade)
	# Desfaz a simetria da icosfera: cada vértice sai um pouco do lugar (fração da aresta).
	var aresta := 1.05 / pow(2.0, p.complexidade)
	var dirs := PackedVector3Array()
	for v in m.v:
		dirs.append((v + RuidoProc.direcao_aleatoria(rng) * aresta * 0.22).normalized())
	# Cortes: planos de Voronoi. O desgaste os afasta (cortam menos) e amolece as arestas.
	var planos := RuidoProc.planos_voronoi(rng, p.detalhes, 0.46 if rocha_grande else 0.60, 0.80 if rocha_grande else 0.88)
	for k in planos.size():
		planos[k] = Plane(planos[k].normal, lerpf(planos[k].d, 1.25, desgaste * 0.65))
	var suavidade := lerpf(90.0, 10.0, desgaste)
	var ruido := RuidoProc.fbm(semente, 2, 0.9, 2, 0.35)
	var amplitude := 0.16 * float(p.irregularidade)
	# Assimetria da seed: afilamento (topo mais largo/estreito) e inclinação (topo deslocado) por eixo.
	var afila := Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
	var inclina := Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25))
	# Mínimo suave (pedra gasta) misturado com o duro de arestas encaixadas (arestas vivas).
	var moles := PackedVector3Array()
	for k in m.v.size():
		var relevo := 1.0 + amplitude * ruido.get_noise_3dv(dirs[k])
		var mole := dirs[k] * RuidoProc.raio_voronoi(dirs[k], planos, suavidade)
		moles.append(mole * relevo)
		m.v[k] = mole.lerp(RuidoProc.ponto_voronoi(dirs[k], planos, aresta * 0.4), 0.75 * (1.0 - desgaste)) * relevo
	_desfazer_dobras(m, moles)
	MalhaProc.suavizar(m, int(desgaste * 3.0), 0.35)
	_achatar_base(m, 0.14 if rocha_grande else 0.10)
	for k in m.v.size():      # a assimetria vem DEPOIS de achatar: a base continua plana (o y não muda)
		var q := m.v[k]
		m.v[k] = Vector3(q.x * (1.0 + afila.x * q.y) + inclina.x * q.y, q.y, q.z * (1.0 + afila.y * q.y) + inclina.y * q.y)
	var tamanho := Vector3(p.largura, p.altura, p.profundidade)
	MalhaProc.ajustar_caixa(m, tamanho, tamanho.y * ENTERRO)
	PedraCor.pintar(m, p.paleta, semente)
	return m


## O encaixe nas arestas desliza vértices sobre as faces e, raramente, dobra um triângulo para dentro:
## os vértices desses triângulos (ou dos achatados) voltam à posição suave (sem encaixe), que é estrela em torno do centro.
static func _desfazer_dobras(m: MalhaProc.Malha, moles: PackedVector3Array) -> void:
	for _t in 3:
		var dobrou := false
		for k in range(0, m.i.size(), 3):
			var a := m.v[m.i[k]]
			var b := m.v[m.i[k + 1]]
			var c := m.v[m.i[k + 2]]
			var cruz := (c - a).cross(b - a)
			if cruz.length() < 2e-3 or cruz.normalized().dot(a + b + c) <= 0.0:      # dobrado para dentro ou achatado
				dobrou = true
				for e in 3:
					m.v[m.i[k + e]] = moles[m.i[k + e]]
		if not dobrou:
			return

## Ruído e suavização de uma forma de arestas vivas podem, raramente, virar um triângulo do avesso: o que
## ficou com a normal mais de ~85° fora da original volta à posição de antes (`antes`).
static func _reverter_dobras(m: MalhaProc.Malha, antes: PackedVector3Array) -> void:
	for _t in 3:
		var dobrou := false
		for k in range(0, m.i.size(), 3):
			var a: int = m.i[k]
			var b: int = m.i[k + 1]
			var c: int = m.i[k + 2]
			if MalhaProc.normal_cara(antes[a], antes[b], antes[c]).dot(MalhaProc.normal_cara(m.v[a], m.v[b], m.v[c])) < 0.1:
				dobrou = true
				for j in [a, b, c]:
					m.v[j] = antes[j]
		if not dobrou:
			return

## A forma é cortada por um plano a `fracao` da altura: a pedra assenta numa base plana. Cada vértice
## abaixo do plano sobe PELO PRÓPRIO RAIO (do centro até o plano), então a forma continua uma "estrela"
## em torno do centro e nenhuma face dobra para dentro (subir em linha reta dobrava as faces do rodapé).
static func _achatar_base(m: MalhaProc.Malha, fracao: float) -> void:
	var caixa := m.aabb()
	var corte := caixa.position.y + caixa.size.y * fracao
	for k in m.v.size():
		var q := m.v[k]
		if q.y < corte:
			m.v[k] = q * (corte / q.y) if corte < 0.0 else Vector3(q.x, corte, q.z)


## Fragmento de alvenaria: um bloco (silhar/tijolo) fechado por 6 planos quase retos, com 1 a 4
## cantos QUEBRADOS por planos oblíquos. Poliedro exato (arestas vivas), subdividido só para o ruído
## fazer a pedra "áspera". Tem que ler como pedaço de parede, não como pedregulho.
static func fragmento(p: Dictionary) -> MalhaProc.Malha:
	var semente: int = p.seed
	var rng := RuidoProc.rng(semente, 11)
	var dim := Vector3(p.largura, p.altura, p.profundidade)
	var metade := dim * 0.5
	var menor := minf(dim.x, minf(dim.y, dim.z))
	var planos: Array[Plane] = []
	# Faces do bloco: normais tortas em ~2° e distâncias em ±3 %: corte feito à mão, não de fábrica.
	for eixo in 3:
		for lado in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[eixo] = lado
			n = (n + RuidoProc.direcao_aleatoria(rng) * 0.035).normalized()
			planos.append(Plane(n, metade[eixo] * rng.randf_range(0.97, 1.03)))
	# Cantos quebrados: plano que corta o canto, com normal entre a diagonal e uma face.
	for _k in clampi(p.detalhes, 1, 4):
		var sinal := Vector3(rng.randi_range(0, 1) * 2 - 1, rng.randi_range(0, 1) * 2 - 1, rng.randi_range(0, 1) * 2 - 1)
		var n := (sinal * Vector3(rng.randf_range(0.25, 1.0), rng.randf_range(0.25, 1.0), rng.randf_range(0.25, 1.0))).normalized()
		planos.append(Plane(n, n.dot(sinal * metade) - rng.randf_range(0.18, 0.5) * menor))
	var m := MalhaProc.poliedro(planos)
	MalhaProc.subdividir(m, int(p.get("subdivisao", p.complexidade)))
	var ruido := RuidoProc.fbm(semente, 12, 2.0 / maxf(menor, 0.1), 2)
	var antes := m.v.duplicate()
	var amplitude := 0.05 * menor * float(p.irregularidade)
	var curta := MalhaProc.menor_aresta_por_vertice(m)      # o ruído não pode passar de 30 % da menor aresta do vértice
	for k in m.v.size():
		m.v[k] = RuidoProc.deformar(ruido, m.v[k], minf(amplitude, 0.3 * curta[k]))
	MalhaProc.suavizar(m, 1 if m.triangulos() < 60 else 2, 0.3 * float(p.desgaste))      # poucos vértices: um passo só
	_reverter_dobras(m, antes)
	MalhaProc.ajustar_caixa(m, dim, dim.y * ENTERRO_FRAGMENTO)
	PedraCor.pintar(m, p.paleta, semente)
	return m


## Entulho: `detalhes` peças (fragmentos e pedras) de tamanhos variados num disco de largura x
## profundidade, mais densas no centro, as maiores perto do meio. Cada peça repousa no chão; as que
## caem sobre outra ficam apoiadas nela (a base afunda na peça de baixo, nunca flutua). Uma malha só.
static func entulho(p: Dictionary) -> MalhaProc.Malha:
	return MalhaProc.fundir(entulho_pecas(p).map(func(x): return x.malha))


## As peças do entulho, cada uma com onde se apoia ({malha, apoio: índice da peça de baixo ou -1}).
static func entulho_pecas(p: Dictionary) -> Array:
	var semente: int = p.seed
	var rng := RuidoProc.rng(semente, 31)
	var n := clampi(p.detalhes, 2, 24)
	var tamanhos := []
	var raios := []
	for k in n:
		tamanhos.append(float(p.altura) * lerpf(1.0, 0.3, pow(rng.randf(), 0.8)))
		raios.append(pow(rng.randf(), 1.5))
	tamanhos.sort()
	tamanhos.reverse()
	raios.sort()
	var pecas := []
	for k in n:
		var h: float = tamanhos[k]
		var fragmento_ := rng.randf() < 0.45
		var sub := {"seed": RuidoProc.semente(semente, 100 + k), "tipo": "pedra", "altura": h,
			"largura": h * (rng.randf_range(1.5, 2.4) if fragmento_ else rng.randf_range(1.2, 1.9)),
			"profundidade": h * (rng.randf_range(0.9, 1.5) if fragmento_ else rng.randf_range(1.0, 1.6)),
			"irregularidade": p.irregularidade, "desgaste": p.desgaste, "complexidade": clampi(int(p.complexidade) - 1 + (1 if k < 3 else 0), 0, 1),
			"detalhes": rng.randi_range(4, 7), "paleta": p.paleta}
		var malha: MalhaProc.Malha
		if fragmento_:
			sub["detalhes"] = rng.randi_range(1, 3)
			sub["subdivisao"] = sub["complexidade"]
			malha = fragmento(sub)
		else:
			malha = rocha(sub)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3.ZERO)
		if fragmento_ and rng.randf() < 0.5:    # bloco tombado, apoiado numa aresta
			var eixo := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
			xf.basis = Basis(eixo, rng.randf_range(0.12, 0.35)) * xf.basis
		malha.transformar(xf)
		var caixa := malha.aabb()
		var ang := rng.randf() * TAU
		var pos := Vector2(cos(ang) * raios[k] * p.largura * 0.5, sin(ang) * raios[k] * p.profundidade * 0.5)
		var base := 0.0
		var apoio := -1
		for j in pecas.size():
			var q: Dictionary = pecas[j]
			if q.apoio < 0 and pos.distance_to(q.pos) < 0.4 * q.raio and q.topo * 0.6 > base:
				base = q.topo * 0.6
				apoio = j
		malha.transformar(Transform3D(Basis.IDENTITY, Vector3(pos.x, base - caixa.position.y, pos.y)))
		var final := malha.aabb()
		pecas.append({"malha": malha, "apoio": apoio, "pos": pos, "topo": final.end.y,
			"raio": (final.size.x + final.size.z) * 0.25})
	return pecas
