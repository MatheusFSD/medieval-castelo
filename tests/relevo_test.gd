extends SceneTree
## Relevo por Perlin noise: colinas leves, buracos de lama que coincidem com a lama, chão plano
## junto às construções, colisão idêntica à malha e personagens assentando sobre o relevo.
##
## godot --headless --path . --script res://tests/relevo_test.gd

var _frames := 0
var _main: Node
var _falhas := 0
var _t: Terreno
var _inimigo_buraco
var _inimigo_colina
var _jogador_no_chao := 0
var _jogador_amostras := 0


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_t = _main.praca["terreno"]
		_main._iniciar_partida()
		_analise_cpu()
		_preparar_assentamento()
	if _frames == 8:
		_raios()
	if _frames == 60:
		Input.action_press("andar_frente")
	if _frames > 90 and _frames <= 420:
		_jogador_amostras += 1
		if _main.jogador.is_on_floor():
			_jogador_no_chao += 1
	if _frames == 420:
		Input.action_release("andar_frente")
		_assentamento()
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false


func _analise_cpu() -> void:
	var lama_n := 0
	var lama_funda := 0
	var lama_mais_rasa := -1e9
	var seco_n := 0
	var seco_plano := 0
	var fundo_n := 0
	var fundo_lama := 0
	var colinas := 0
	var h_max := -1e9
	var h_min := 1e9
	var x := -36.0
	while x <= 36.0:
		var z := -36.0
		while z <= 36.0:
			var h := _t.altura(x, z)
			h_max = maxf(h_max, h)
			h_min = minf(h_min, h)
			if h > 0.2:
				colinas += 1
			if _t.em_lama(x, z):
				lama_n += 1
				lama_mais_rasa = maxf(lama_mais_rasa, h)
				if h < -0.18:
					lama_funda += 1
			if _t.lama_em(x, z) < _t.corte_lama - Terreno.FAIXA_PAREDE - 0.01:
				seco_n += 1
				if h >= -0.02:
					seco_plano += 1
			if h < -0.33:
				fundo_n += 1
				if _t.em_lama(x, z):
					fundo_lama += 1
			z += 0.5
		x += 0.5
	_checar("há poças de lama (teste é significativo)", lama_n > 500, "%d pontos" % lama_n)
	_checar("toda lama está no fundo de um buraco (>= 99 % abaixo de -18 cm)", float(lama_funda) / maxf(lama_n, 1) >= 0.99, "%d de %d; ponto de lama mais raso: %.2f m" % [lama_funda, lama_n, lama_mais_rasa])
	_checar("nenhum ponto de lama fica à altura do chão seco (sempre abaixo de -8 cm)", lama_mais_rasa < -0.08, "mais raso %.2f m" % lama_mais_rasa)
	_checar("fora da faixa da lama o chão nunca afunda (sem buraco sem lama)", seco_plano == seco_n, "%d de %d" % [seco_plano, seco_n])
	_checar("todo buraco fundo tem lama dentro", fundo_n > 0 and fundo_lama == fundo_n, "%d de %d" % [fundo_lama, fundo_n])
	_checar("há colinas leves", colinas > 1000, "%d pontos acima de 20 cm" % colinas)
	_checar("colinas respeitam a altura máxima", h_max <= Terreno.AMPLITUDE_RELEVO + 0.01, "máx %.2f m" % h_max)
	_checar("buracos respeitam a profundidade", h_min >= -Terreno.PROFUNDIDADE_BURACO - 0.01 and h_min < -0.3, "mín %.2f m" % h_min)
	var graus := rad_to_deg(atan(_t.inclinacao_max))
	_checar("encostas suaves (andáveis, bem abaixo de 45°)", graus < 40.0, "maior encosta %.1f°" % graus)

	# Plano junto às construções e aos muros
	for ponto in [["centro da casa (24, 10)", 24.0, 10.0], ["torre (-30, 30)", -30.0, 30.0], ["poço (-8, 6)", -8.0, 6.0],
			["pé do muro leste", 39.5, 0.0], ["pé do muro sul", 0.0, 39.5], ["portão (0, -39)", 0.0, -39.0]]:
		var h := _t.altura(ponto[1], ponto[2])
		_checar("plano em: " + ponto[0], absf(h) < 0.01, "%.3f m" % h)
	_checar("a construção do terreno é rápida", _t.tempo_construcao_ms < 5000, "%d ms" % _t.tempo_construcao_ms)
	print("      (inclinação máxima %.1f°, construção do terreno %d ms)" % [graus, _t.tempo_construcao_ms])


## Raios de cima para baixo: a colisão tem que estar exatamente na altura da malha.
## Raio de `de` até `ate` que ignora os corpos de `fora` (o cenário em pé).
func _so_chao(de: Vector3, ate: Vector3, fora: Array[RID]) -> PhysicsRayQueryParameters3D:
	var q := PhysicsRayQueryParameters3D.create(de, ate, 1)
	q.exclude = fora
	return q


func _raios() -> void:
	var espaco := root.get_world_3d().direct_space_state
	# O que o cenário procedural pôs em pé (pedras, árvores, objetos) fica de fora: aqui se mede o
	# CHÃO, e um raio que batesse numa rocha não diria nada sobre a malha do terreno.
	var fora: Array[RID] = []
	var cenario := _main.find_child("Cenario", true, false)
	if cenario != null:
		for c in cenario.find_children("*", "StaticBody3D", true, false):
			fora.append((c as StaticBody3D).get_rid())
	var testados := 0
	var no_vertice_ok := 0
	var no_meio_ok := 0
	var meio_n := 0
	var nome_ok := 0
	var x := -34.0
	while x <= 34.0:
		var z := -34.0
		while z <= 34.0:
			if LevelBuilder.distancia_ocupada(x, z) > 3.0:
				var r := espaco.intersect_ray(_so_chao(Vector3(x, 6, z), Vector3(x, -6, z), fora))
				testados += 1
				if not r.is_empty():
					if absf(r.position.y - _t.altura(x, z)) < 0.005:
						no_vertice_ok += 1
					if (r.collider as Node).name == "Chao":
						nome_ok += 1
				# Ponto no meio de uma célula (triângulo, não bilinear): tolerância maior
				var xm := x + 0.17
				var zm := z + 0.31
				var rm := espaco.intersect_ray(_so_chao(Vector3(xm, 6, zm), Vector3(xm, -6, zm), fora))
				meio_n += 1
				if not rm.is_empty() and absf(rm.position.y - _t.altura(xm, zm)) < 0.005:
					no_meio_ok += 1
			z += 4.5
		x += 4.5
	_checar("raios acertam o chão em todos os pontos testados (faces voltadas para cima)", no_vertice_ok == testados and testados > 100, "%d de %d" % [no_vertice_ok, testados])
	_checar("a colisão está na mesma altura da malha nos vértices", no_vertice_ok == testados, "%d de %d" % [no_vertice_ok, testados])
	_checar("e também entre vértices (até 5 mm: interpola pelos mesmos triângulos)", no_meio_ok == meio_n, "%d de %d" % [no_meio_ok, meio_n])
	_checar("o corpo de colisão do chão se chama Chao", nome_ok == testados)


## Escolhe o ponto mais fundo e o mais alto longe do jogador e solta um faminto em cada um.
func _preparar_assentamento() -> void:
	var fundo := Vector3(0, 1e9, 0)
	var topo := Vector3(0, -1e9, 0)
	var x := -34.0
	while x <= 34.0:
		var z := -34.0
		while z <= 34.0:
			if Vector2(x, z - 28.0).length() > 22.0 and LevelBuilder.distancia_ocupada(x, z) > 3.0:
				var h := _t.altura(x, z)
				if h < fundo.y:
					fundo = Vector3(x, h, z)
				if h > topo.y:
					topo = Vector3(x, h, z)
			z += 1.0
		x += 1.0
	print("      buraco mais fundo em (%.1f, %.1f): %.2f m;  colina mais alta em (%.1f, %.1f): %.2f m" % [fundo.x, fundo.z, fundo.y, topo.x, topo.z, topo.y])
	var vivos := get_nodes_in_group("famintos")
	_inimigo_buraco = vivos[0]
	_inimigo_colina = vivos[1]
	# Longe da tela eles dormem, e quem dorme não cai: acordados, só voltam a dormir depois de pousar.
	_inimigo_buraco.acordar()
	_inimigo_colina.acordar()
	_inimigo_buraco.global_position = Vector3(fundo.x, fundo.y + 1.5, fundo.z)
	_inimigo_colina.global_position = Vector3(topo.x, topo.y + 1.5, topo.z)
	for e in [_inimigo_buraco, _inimigo_colina]:
		e.move_and_slide()      # atualiza o is_on_floor(), que ainda era o do lugar antigo


func _assentamento() -> void:
	for par in [["no fundo do buraco", _inimigo_buraco], ["no alto da colina", _inimigo_colina]]:
		var e = par[1]
		var chao := _t.altura(e.global_position.x, e.global_position.z)
		_checar("faminto assenta " + par[0], absf(e.global_position.y - chao) < 0.12 and e.is_on_floor(),
			"y %.2f, chão %.2f" % [e.global_position.y, chao])
	var j = _main.jogador
	var chao_j := _t.altura(j.global_position.x, j.global_position.z)
	_checar("o jogador caminha sobre o relevo", absf(j.global_position.y - chao_j) < 0.12,
		"y %.2f, chão %.2f" % [j.global_position.y, chao_j])
	var fracao := float(_jogador_no_chao) / maxf(_jogador_amostras, 1)
	_checar("andando, o jogador não descola do chão nas encostas", fracao > 0.95, "%.1f %% dos frames no chão" % (fracao * 100.0))
	_checar("o jogador saiu do lugar (andou de verdade)", Vector2(j.global_position.x, j.global_position.z).distance_to(Vector2(0, 28)) > 4.0)
