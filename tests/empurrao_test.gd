extends SceneTree
## O golpe empurra o inimigo uma distância curta (antes o empurrão se acumulava a cada frame
## e ele "voava"). Mede o deslizamento durante o atordoamento e a velocidade máxima.
##
## godot --headless --path . --script res://tests/empurrao_test.gd

var _frames := 0
var _main: Node
var _falhas := 0
var _casos: Array[Dictionary] = []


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
		_main._iniciar_partida()
		var vivos := get_nodes_in_group("famintos")
		var configuracoes := [["golpe comum", false, 1.2], ["golpe pesado", true, 2.0]]
		for i in 2:
			var e = vivos[i]
			# A 3,5 m e 8,9 m do jogador (início em z=28): já estão em alerta, como numa luta real
			e.global_position = Vector3(i * 8.0, Terreno.altura_em(i * 8.0, 24.5) + 0.05, 24.5)
			_casos.append({"nome": configuracoes[i][0], "e": e, "inicio": e.global_position, "limite": configuracoes[i][2],
				"vel_max": 0.0, "deslizou": -1.0, "atingido": false, "pesado": configuracoes[i][1]})
	if _frames == 6:
		for c in _casos:
			c.e.receber_golpe(24.0, Vector3.ZERO, c.pesado, Vector3(0, 0, -1))
			c.atingido = true
	if _frames > 6:
		for c in _casos:
			var e = c.e
			c.vel_max = maxf(c.vel_max, Vector2(e.velocity.x, e.velocity.z).length())
			if c.deslizou < 0.0 and e.estado != "atordoado":
				c.deslizou = e.global_position.distance_to(c.inicio)
	if _frames == 120:
		for c in _casos:
			_checar(c.nome + ": deslizamento curto", c.deslizou >= 0.0 and c.deslizou < c.limite, "%.2f m (limite %.1f)" % [c.deslizou, c.limite])
			_checar(c.nome + ": velocidade nunca dispara", c.vel_max < 6.5, "pico %.2f m/s" % c.vel_max)
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
