extends SceneTree
## Ninguém entra em ninguém: famintos param ao chegar no jogador e não se sobrepõem entre si;
## o jogador não atravessa um faminto; um corpo morto não bloqueia o caminho.
##
## godot --headless --path . --script res://tests/colisao_test.gd

const RAIO_SOMADO := 0.73      # 0,35 (jogador) + 0,38 (faminto)
const FOLGA := 0.05
var _frames := 0
var _main: Node
var _falhas := 0
var _multidao: Array = []
var _parado
var _menor_caminhada := 1e9


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _plano(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _process(_delta: float) -> bool:
	_frames += 1
	var j = _main.jogador
	if _frames == 3:
		_main._iniciar_partida()
		var vivos := get_nodes_in_group("famintos")
		# Fase 1: três famintos vindos do mesmo lado perseguem o jogador parado (em 0, 28)
		var pontos := [Vector3(-1.2, 0, 23.0), Vector3(0.0, 0, 22.5), Vector3(1.2, 0, 23.0)]
		for i in 3:
			vivos[i].global_position = Vector3(pontos[i].x, Terreno.altura_em(pontos[i].x, pontos[i].z) + 0.05, pontos[i].z)
			_multidao.append(vivos[i])
		_parado = vivos[3]
	if _frames == 480:
		var menor_jogador := 1e9
		var menor_entre := 1e9
		for i in _multidao.size():
			menor_jogador = minf(menor_jogador, _plano(_multidao[i].global_position, j.global_position))
			for k in range(i + 1, _multidao.size()):
				menor_entre = minf(menor_entre, _plano(_multidao[i].global_position, _multidao[k].global_position))
		_checar("famintos não entram no jogador", menor_jogador >= RAIO_SOMADO - FOLGA, "menor distância %.2f m" % menor_jogador)
		_checar("famintos não entram uns nos outros", menor_entre >= 2.0 * 0.38 - FOLGA, "menor distância %.2f m" % menor_entre)
		var chegou := false
		for e in _multidao:
			chegou = chegou or _plano(e.global_position, j.global_position) < 2.2
		_checar("os famintos chegaram perto (teste é significativo)", chegou)
		# Fase 2: mata a multidão (corpos ficam no chão) e põe um faminto parado a noroeste
		for e in _multidao:
			e.receber_golpe(999.0, Vector3.ZERO, false, Vector3(0, 0, -1))
		_parado.set_physics_process(false)
		var alvo: Vector3 = j.global_position + Vector3(-3.0, 0, -3.0)
		alvo.y = Terreno.altura_em(alvo.x, alvo.z) + 0.05
		_parado.global_position = alvo
		Input.action_press("andar_frente")           # W: sobe na tela = noroeste
	if _frames > 485 and _frames <= 840 and _parado != null:
		_menor_caminhada = minf(_menor_caminhada, _plano(j.global_position, _parado.global_position))
	if _frames == 840:
		Input.action_release("andar_frente")
		var d := _plano(j.global_position, _parado.global_position)
		_checar("o jogador chega ao faminto parado (atravessou os corpos mortos)", d < 1.1, "distância %.2f m" % d)
		_checar("o jogador nunca entra no faminto durante a caminhada", _menor_caminhada >= RAIO_SOMADO - FOLGA, "menor distância %.2f m" % _menor_caminhada)
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
