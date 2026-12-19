extends SceneTree
## Famintos no castelo, em janela de verdade: closes, perseguição e desmembramento, e o custo por quadro
## com o sono por tela ligado e desligado.
## godot --path . --script res://tests/capture_famintos.gd -- <pasta_de_saida>

var _c: Node
var _f := 0
var _saida := "user://"
var _t0 := 0
var _proc := 0.0
var _fis := 0.0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_saida = OS.get_cmdline_user_args()[0]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	load("res://scripts/castelo.gd").modo_exploracao = false   # este teste precisa do combate
	_c = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_c)
	root.size = Vector2i(1280, 720)


func _ir(p: Vector3, zoom: float) -> void:
	var j = _c.jogador
	j.global_position = p
	j.zoom = zoom
	j._zoom_atual = zoom
	j.mira_roteirizada = p + Vector3(0, 0, -2)
	j.camera.global_position = j._alvo_camera()


func _salvar(nome: String) -> void:
	root.get_texture().get_image().save_png(_saida.path_join(nome))
	print("CAPTURA ", nome)


func _medir(rotulo: String) -> void:
	print("MEDIDA %-34s %.2f ms/quadro  proc %.2f  fis %.2f  chamadas %d  dormindo %d" % [rotulo,
		(Time.get_ticks_usec() - _t0) / 400000.0, _proc / 400.0 * 1000.0, _fis / 400.0 * 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), _c._atividade.dormindo_agora])


func _process(_d: float) -> bool:
	_f += 1
	var j = _c.jogador
	j.vida = 100.0
	j.resistencia = 100.0
	_proc += Performance.get_monitor(Performance.TIME_PROCESS)
	_fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	match _f:
		60: _ir(Vector3(0, 0.1, 96.0), 0.45)
		200: _salvar("fam_1_barbaca.png")
		420: _salvar("fam_2_ataque.png")
		430:
			_ir(Vector3(-13.5, 0.1, 72.0), 0.4)
		520:
			_salvar("fam_3_patio.png")
			for e in get_nodes_in_group("famintos"):
				if not e.dormindo and e.global_position.distance_to(j.global_position) < 8.0:
					e._morrer(["head", "half", "arm_r"][get_nodes_in_group("famintos").size() % 3], Vector3(1, 0, 0))
		900: _salvar("fam_4_mortos.png")
		910: _ir(Vector3(-53.0, 0.1, 67.5), 1.0)
		1200: _salvar("fam_5_largo.png")
		1300, 1800, 2300:
			_t0 = Time.get_ticks_usec()
			_proc = 0.0
			_fis = 0.0
		1700: _medir("largo da vila, sono por tela")
		1701:
			_c._atividade.set_process(false)
			for e in get_nodes_in_group("famintos"):
				e.acordar()
				e.animar(true)
		2200: _medir("largo da vila, todos acordados")
		2201:
			for e in get_nodes_in_group("famintos"):
				e.queue_free()
		2700:
			_medir("largo da vila, sem famintos")
			quit()
	return false
