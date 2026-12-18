extends SceneTree
## As rampas do castelo têm que ser SUBÍVEIS: superfície contínua, sem degrau e sem buraco, e
## encostando na altura certa do piso vizinho nas duas pontas. Degrau de 25 cm trava o personagem
## (CharacterBody3D escorrega em ladeira, mas não sobe degrau) — foi assim que as escadas ficaram
## intransponíveis. Aqui a conferência é por RAIO: o que o raio acerta é o que o jogador pisa.
##   godot --headless --path . --script res://tests/castelo_rampa_test.gd

const TOLERANCIA := 0.08      # m de diferença entre o chão real e o pretendido
const DEGRAU_MAX := 0.18      # m de salto entre dois pontos a 50 cm um do outro

var _frames := 0
var _cena: Node
var _falhas := 0
var _tetos: Array[RID] = []


func _initialize() -> void:
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)


func _checar(nome: String, ok: bool, detalhe := "") -> void:
	print(("OK    " if ok else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not ok:
		_falhas += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false
	var espaco := root.get_world_3d().direct_space_state
	for t in get_nodes_in_group(ArquiteturaCastelo.GRUPO_TETO):
		_tetos.append((t as CollisionObject3D).get_rid())
	var fora_do_lugar := []
	var degraus := []
	var buracos := []
	var rampas := 0
	for s in _cena.setores:
		if s.rampa.is_empty():
			continue
		rampas += 1
		var eixo_x: bool = s.rampa.eixo == "x"
		var n := 40
		var anterior := INF
		var alvo_anterior := 0.0
		var faixa: Vector2 = s.faixa_y()
		for k in n + 1:
			var t := float(k) / n
			# Pelo meio da rampa, recuando 1,5 m das pontas (ali começa a parede do setor vizinho)
			var x: float = lerpf(s.x0() + 1.5, s.x1() - 1.5, t) if eixo_x else s.x
			var z: float = s.z if eixo_x else lerpf(s.z0() + 1.5, s.z1() - 1.5, t)
			var alvo: float = s.altura_em(x, z)
			# O raio começa 3 m acima do piso pretendido: o arco, o passadiço ou a abóbada que passa por
			# cima da rampa não é chão (e o que ficar abaixo de 3 m já barraria o personagem de qualquer jeito)
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, alvo + 3.0, z), Vector3(x, faixa.x - 3.0, z), 1)
			q.exclude = _tetos   # a abóbada da arquitetura nova não é chão
			var r := espaco.intersect_ray(q)
			# o cenário (casa, carroça) em cima de uma RUA em rampa não é o chão dela
			var fora := _tetos.duplicate()
			# a encosta da montanha (cidadela) passa por cima das salas escavadas: não é chão delas
			for solo in _cena.find_children("SoloCidadela", "StaticBody3D", true, false):
				fora.append((solo as CollisionObject3D).get_rid())
			q.exclude = fora
			r = espaco.intersect_ray(q)
			while not r.is_empty() and String((r.collider as Node).name).begins_with("Pedra_"):
				fora.append((r.collider as CollisionObject3D).get_rid())
				q.exclude = fora
				r = espaco.intersect_ray(q)
			if r.is_empty():
				buracos.append("%s em %.0f%%" % [s.nome, t * 100.0])
				anterior = INF
				continue
			var h: float = r.position.y
			if absf(h - alvo) > TOLERANCIA:
				fora_do_lugar.append("%s em %.0f%% (%.2f m de diferença, %s)" % [s.nome, t * 100.0, h - alvo, (r.collider as Node).get_parent().name + "/" + (r.collider as Node).name])
			# degrau = salto ALÉM do que a própria rampa sobe entre duas amostras
			if anterior != INF and absf((h - anterior) - (alvo - alvo_anterior)) > DEGRAU_MAX:
				degraus.append("%s em %.0f%% (degrau de %.2f m)" % [s.nome, t * 100.0, absf(h - anterior)])
			anterior = h
			alvo_anterior = alvo
	_checar("todas as rampas foram percorridas", rampas >= 6, "%d rampas" % rampas)
	_checar("o chão existe em toda a rampa (sem buraco para cair)", buracos.is_empty(), str(buracos.slice(0, 4)))
	_checar("a rampa está na altura pretendida de ponta a ponta", fora_do_lugar.is_empty(), str(fora_do_lugar.slice(0, 4)))
	_checar("sem degrau: a subida é contínua (o personagem consegue subir)", degraus.is_empty(), str(degraus.slice(0, 4)))
	print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
	quit(0 if _falhas == 0 else 1)
	return true
