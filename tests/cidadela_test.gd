extends SceneTree
## A CIDADELA (Cinza e Aço) cumpre o que o projeto pediu? Confere sobre os dados gerados por
## tools/cidadela/cidadela.py (assets/cidadela/cidadela.json + tools/cidadela/relatorio.json) e sobre a
## cena montada (castelo.tscn com CasteloMapa.CIDADELA = true):
##   41 ids, alcance com os atalhos FECHADOS, anéis de muralha contínuos e contendo os cinturões,
##   8-12 atalhos com Q, 6-8 mirantes, desnível, escadas helicoidais (Blondel), tempo estimado,
##   portões na cena, chão no ponto de partida e memória estática depois de carregar.
##   godot --headless --path . --script res://tests/cidadela_test.gd

const ATALHOS_MIN := 8
const ATALHOS_MAX := 12
const Q_ATALHO_MIN := 0.3
const MIRANTES_MIN := 6
const Q_MIRANTE_MIN := 0.5
const DESNIVEL := Vector2(120.0, 150.0)
const TEMPO_TOTAL := Vector2(32.0, 48.0)      # min (estimativa: deslocamento + orçamentos)
const BLONDEL := Vector2(0.60, 0.70)          # 2 espelhos + 1 piso na linha de passo (m)
const ESPELHO_MAX := 0.19
const FOLGA_EMENDA := 3.0                     # m: ponta de trecho de muro tem que encostar em algo
const MEMORIA_MAX_MB := 2048.0

var _falhas := 0
var _frames := 0
var _cena: Node


func _checar(nome: String, ok: bool, detalhe := "") -> void:
	print(("OK    " if ok else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not ok:
		_falhas += 1


func _initialize() -> void:
	if not CasteloMapa.CIDADELA:
		print("CasteloMapa.CIDADELA = false: nada a conferir")
		print("RESULTADO: APROVADO")
		quit(0)
		return
	_dados()
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 6:
		return false
	_na_cena()
	print("RESULTADO: " + ("APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas))
	quit(0 if _falhas == 0 else 1)
	return true


func _ret(s: Setor, p: Vector2, folga: float) -> bool:
	return p.x > s.x0() - folga and p.x < s.x1() + folga and p.y > s.z0() - folga and p.y < s.z1() + folga


func _dentro(p: Vector2, poli: Array) -> bool:
	var dentro := false
	var n := poli.size()
	for i in n:
		var a := Vector2(poli[i][0], poli[i][1])
		var b := Vector2(poli[(i + 1) % n][0], poli[(i + 1) % n][1])
		if (a.y > p.y) != (b.y > p.y) and p.x < a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x):
			dentro = not dentro
	return dentro


func _dados() -> void:
	var setores: Array = CasteloMapa.setores()
	var por_nome := {}
	for s in setores:
		por_nome[s.nome] = s
	var doc: Dictionary = CasteloMapa.documento()
	var rel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/cidadela/relatorio.json"))

	# 1. Os 41 ids do castelo antigo, todos presentes com o mesmo nome
	var faltam := []
	for s in CasteloMapa.setores_legado():
		if not por_nome.has(s.nome):
			faltam.append(s.nome)
	_checar("os 41 ids do castelo continuam lá", CasteloMapa.setores_legado().size() == 41 and faltam.is_empty(),
		"%d legados, faltam %s" % [CasteloMapa.setores_legado().size(), faltam])

	# 2. Grafo de vãos (mesmo pareamento do castelo_test)
	var portas := []
	for s in setores:
		for v in s.vaos:
			var p: Vector2
			match v.lado:
				"norte": p = Vector2(s.x + float(v.pos), s.z0())
				"sul": p = Vector2(s.x + float(v.pos), s.z1())
				"oeste": p = Vector2(s.x0(), s.z + float(v.pos))
				_: p = Vector2(s.x1(), s.z + float(v.pos))
			var y: float = float(v.y) if s.logico and v.has("y") else s.altura_em(p.x, p.y)
			portas.append({"s": s.nome, "p": p, "y": y})
	var viz := {}
	for s in setores:
		viz[s.nome] = []
	for a in portas:
		for b in portas:
			if a.s != b.s and a.p.distance_to(b.p) < 1.6 and absf(a.y - b.y) < 0.8 and not viz[a.s].has(b.s):
				viz[a.s].append(b.s)

	# 3. Alcance com os atalhos FECHADOS: o setor do atalho não entra na busca
	var atalhos: Array = CasteloMapa.atalhos()
	var fechados := {}
	for at in atalhos:
		fechados[at.setor] = true
	var visto := {"ponte": true}
	var fila := ["ponte"]
	while not fila.is_empty():
		var n: String = fila.pop_front()
		for m in viz[n]:
			if not visto.has(m) and not fechados.has(m):
				visto[m] = true
				fila.append(m)
	var fora := []
	for s in setores:
		if not fechados.has(s.nome) and not visto.has(s.nome):
			fora.append(s.nome)
	_checar("da ponte se chega a todo setor com os atalhos fechados", fora.is_empty(), str(fora))
	_checar("o trono é alcançável", visto.has("trono"))
	var sem_lado := []
	for at in atalhos:
		if not visto.has(at.abre_de) and at.abre_de != at.setor:
			sem_lado.append(at.id)
	_checar("todo atalho é aberto de um lado que se alcança sem ele", sem_lado.is_empty(), str(sem_lado))

	# 4. Atalhos: quantidade, estado inicial e qualidade Q = 1 - T_depois/T_antes
	var ruins := []
	for q in rel.atalhos:
		if float(q.Q) < Q_ATALHO_MIN:
			ruins.append("%s Q=%.2f" % [q.id, q.Q])
	var abertos := atalhos.filter(func(a): return a.estado_inicial != "fechado").map(func(a): return a.id)
	_checar("%d a %d atalhos" % [ATALHOS_MIN, ATALHOS_MAX],
		atalhos.size() >= ATALHOS_MIN and atalhos.size() <= ATALHOS_MAX, "%d" % atalhos.size())
	_checar("todo atalho começa fechado", abertos.is_empty(), str(abertos))
	_checar("todo atalho encurta (Q >= %.1f)" % Q_ATALHO_MIN, ruins.is_empty(), str(ruins))

	# 5. Mirantes
	var mir: Array = CasteloMapa.mirantes()
	var mir_ruins := []
	for m in mir:
		if float(m.Q) < Q_MIRANTE_MIN or not por_nome.has(m.setor):
			mir_ruins.append("%s Q=%.2f" % [m.id, m.Q])
	_checar("pelo menos %d mirantes" % MIRANTES_MIN, mir.size() >= MIRANTES_MIN, "%d" % mir.size())
	_checar("todo mirante vê (Q >= %.1f) e está num setor" % Q_MIRANTE_MIN, mir_ruins.is_empty(), str(mir_ruins))

	# 6. Muralhas: três anéis; cada ponta de trecho encosta em outro trecho, numa torre ou num setor
	#    (o portão/poterna que o recorta); os cinturões ficam dentro do anel deles
	var aneis: Array = CasteloMapa.muralhas()
	_checar("três anéis de muralha", aneis.size() == 3, "%d" % aneis.size())
	var soltas := []
	var fora_anel := []
	for an in aneis:
		var pontas := []
		for t in an.trechos:
			pontas.append(Vector2(t.a[0], t.a[1]))
			pontas.append(Vector2(t.b[0], t.b[1]))
		for i in pontas.size():
			var p: Vector2 = pontas[i]
			var ok := false
			for j in pontas.size():
				if j != i and j != (i ^ 1) and p.distance_to(pontas[j]) < FOLGA_EMENDA:
					ok = true
					break
			if not ok:
				for t in an.torres:
					if p.distance_to(Vector2(t.x, t.z)) < float(t.r) + FOLGA_EMENDA:
						ok = true
						break
			if not ok:
				for s in setores:
					if _ret(s, p, FOLGA_EMENDA):
						ok = true
						break
			if not ok:
				soltas.append("anel %d (%.0f, %.0f)" % [an.anel, p.x, p.y])
		for s in setores:
			if s.cinturao >= int(an.anel) and s.cinturao != 9 and not s.sub and s.tipo != "mirante" \
					and not (int(an.anel) == 1 and (s.tipo in ["adarve", "helice"] or s.nome.begins_with("torre_"))) \
					and not _dentro(Vector2(s.x, s.z), an.poligono):
				fora_anel.append("%s fora do anel %d" % [s.nome, an.anel])
	_checar("muralhas contínuas (toda ponta encosta em muro, torre ou portão)", soltas.is_empty(), str(soltas.slice(0, 6)))
	_checar("cada cinturão dentro do seu anel", fora_anel.is_empty(), str(fora_anel))

	# 7. Desnível explorável e tamanho
	var y0 := INF
	var y1 := -INF
	for s in setores:
		var f: Vector2 = s.faixa_y()
		y0 = minf(y0, f.x)
		y1 = maxf(y1, f.y)
	_checar("desnível explorável entre %.0f e %.0f m" % [DESNIVEL.x, DESNIVEL.y],
		y1 - y0 >= DESNIVEL.x and y1 - y0 <= DESNIVEL.y, "%.1f m (%.1f a %.1f)" % [y1 - y0, y0, y1])

	# 8. Escadas helicoidais (medidas pelo Blender ao gerar): Blondel e espelho
	var resumo_txt := FileAccess.get_file_as_string("res://tools/cidadela/resumo_blender.json")
	var hel_ruins := []
	var hel: Array = []
	if resumo_txt != "":
		hel = JSON.parse_string(resumo_txt).get("helices", [])
	for h in hel:
		if float(h.blondel) < BLONDEL.x or float(h.blondel) > BLONDEL.y or float(h.espelho) > ESPELHO_MAX:
			hel_ruins.append("%s 2e+p=%.3f e=%.3f" % [h.setor, h.blondel, h.espelho])
	var n_hel := setores.filter(func(s): return s.logico).size()
	_checar("escadas helicoidais dentro de Blondel", hel.size() == n_hel and hel_ruins.is_empty(),
		"%d de %d medidas %s" % [hel.size(), n_hel, hel_ruins])

	# 9. Tempo de uma partida (estimativa do gerador: T = Σd/v_eff + orçamentos de luta/exploração)
	var total := float(rel.total_estimado_min)
	_checar("partida estimada entre %.0f e %.0f min" % [TEMPO_TOTAL.x, TEMPO_TOTAL.y],
		total >= TEMPO_TOTAL.x and total <= TEMPO_TOTAL.y,
		"%.1f min (deslocamento %.1f, luta %.1f, exploração %.1f, transições %.1f)" % [total,
			rel.rota_deslocamento_min, rel.luta_orcada_min, rel.exploracao_orcada_min, rel.transicoes_min])
	_checar("o documento da cidadela tem partida, muralhas e terreno",
		doc.has("inicio") and doc.has("muralhas") and doc.has("terreno"))


func _na_cena() -> void:
	# Portões dos atalhos: um por atalho, fechados (colisão ligada) no começo
	var portoes := _cena.find_children("Atalho_*", "", true, false)
	_checar("um portão por atalho na cena", portoes.size() == CasteloMapa.atalhos().size(),
		"%d portões, %d atalhos" % [portoes.size(), CasteloMapa.atalhos().size()])
	var abertos := []
	for p in portoes:
		for c in p.find_children("*", "CollisionShape3D", true, false):
			if (c as CollisionShape3D).disabled:
				abertos.append(p.name)
	_checar("portões começam fechados", abertos.is_empty(), str(abertos))
	# Muralha com colisão de verdade
	var muros := _cena.find_children("SolidoArq_muralha_*", "", true, false)
	_checar("as muralhas têm colisão", muros.size() >= 3, "%d corpos" % muros.size())
	# Chão no ponto de partida
	var ini := CasteloMapa.inicio()
	var q := PhysicsRayQueryParameters3D.create(ini + Vector3(0, 2.0, 0), ini + Vector3(0, -6.0, 0))
	var fora: Array[RID] = []
	for j in get_nodes_in_group("jogador"):
		if j is CollisionObject3D:
			fora.append((j as CollisionObject3D).get_rid())
	q.exclude = fora    # o raio nasce dentro da cápsula do próprio jogador
	var r := root.get_world_3d().direct_space_state.intersect_ray(q)
	_checar("há chão onde o jogador nasce", not r.is_empty() and absf(r.position.y - ini.y) < 0.6,
		"acertou %s" % (str(r.position) if not r.is_empty() else "nada"))
	# A terra não fura o piso: em cada setor ao ar livre (não escavado), 9 pontos com a terra abaixo do piso
	var furos := []
	for s in CasteloMapa.setores():
		if s.sub or s.logico or not s.aberto:
			continue
		for fx in [0.1, 0.5, 0.9]:
			for fz in [0.1, 0.5, 0.9]:
				var x: float = lerpf(s.x0(), s.x1(), fx)
				var z: float = lerpf(s.z0(), s.z1(), fz)
				var t: float = TerrenoCastelo.altura_em(x, z)
				if t > s.altura_em(x, z) + 0.05:
					furos.append("%s (%.0f, %.0f) +%.2f m" % [s.nome, x, z, t - s.altura_em(x, z)])
	_checar("a terra não fura o piso dos setores ao ar livre", furos.is_empty(), str(furos.slice(0, 6)))
	# Memória (estática da CPU; headless não sobe textura para a GPU)
	var mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	_checar("memória estática depois de carregar < %.0f MB" % MEMORIA_MAX_MB, mb < MEMORIA_MAX_MB, "%.0f MB" % mb)
