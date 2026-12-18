extends SceneTree
## Captura o desmembramento na vista de cima (requer janela).
## godot --path . --script res://tests/capture_gore.gd -- <pasta_de_saida>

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


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 20:
		_main._iniciar_partida()
		for i in 4:
			_main.hud.confirmar()
		var j = _main.jogador
		j.zoom = 0.45
		var vivos := get_nodes_in_group("famintos")
		var regioes := ["half", "head", "arm_r"]
		for i in 3:
			var e = vivos[i]
			e.set_physics_process(false)
			e.global_position = j.global_position + Vector3(-1.6 + i * 1.6, 0, -2.2)
	if _frames == 40:
		var vivos := get_nodes_in_group("famintos")
		var regioes := ["half", "head", "arm_r"]
		for i in 3:
			vivos[i]._morrer(regioes[i], Vector3(0, 0, -1))
	if _frames == 50:
		root.get_texture().get_image().save_png(_saida.path_join("gore_1.png"))
	if _frames == 200:
		root.get_texture().get_image().save_png(_saida.path_join("gore_2.png"))
		quit(0)
	return false
