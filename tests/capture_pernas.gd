extends SceneTree
## Captura o herói andando com o escudo erguido (de lado e de costas) e um cadáver no chão.
## godot --path . --script res://tests/capture_pernas.gd -- <pasta_de_saida>

var _frames := 0
var _main: Node
var _saida := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://"
	DirAccess.make_dir_recursive_absolute(_saida)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	get_root().size = Vector2i(1280, 720)


func _salvar(nome: String) -> void:
	root.get_texture().get_image().save_png(_saida.path_join(nome))
	print("CAPTURA ", nome)


func _process(_delta: float) -> bool:
	_frames += 1
	var j = _main.jogador
	if _frames == 20:
		_main._iniciar_partida()
		for i in 4:
			_main.hud.confirmar()
		j.set_physics_process(false)
		j.zoom = 0.28
		# Um faminto morto ao lado, para ver o corpo no chão
		var e = get_nodes_in_group("famintos")[0]
		e.global_position = j.global_position + Vector3(-2.2, 0, -1.0)
		e.receber_golpe(100.0, Vector3.ZERO, false, Vector3(1, 0, 0))
	if _frames >= 25:
		j.estado = "livre"
		j.bloqueando = true
		j._virar_para(PI, 1.0)
		if _frames < 120:
			j.velocity = Vector3(1.4, 0, 0)       # de lado
		elif _frames < 200:
			j.velocity = Vector3(0, 0, 1.4)       # de costas
		else:
			j.velocity = Vector3(0, 0, -1.4)      # para a frente
		j._atualizar_animacao_base()
	if _frames == 110:
		_salvar("pernas_1_de_lado.png")
	if _frames == 190:
		_salvar("pernas_2_de_costas.png")
	if _frames == 270:
		_salvar("pernas_3_frente.png")
		quit(0)
	return false
