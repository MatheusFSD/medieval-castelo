extends SceneTree
## Captura a câmera isométrica: início, atrás de uma casa e junto ao muro sudeste (requer janela).
## godot --path . --script res://tests/capture_iso.gd -- <pasta_de_saida>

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
	if _frames == 100:
		_salvar("iso_1_inicio.png")
		j.global_position = Vector3(19.5, Terreno.altura_em(19.5, 6.0) + 0.3, 6.0)   # a noroeste da casa em (22, 10)
	if _frames == 170:
		_salvar("iso_2_atras_da_casa.png")
		j.global_position = Vector3(30.0, Terreno.altura_em(30.0, 37.0) + 0.3, 37.0)   # junto ao canto sudeste
	if _frames == 240:
		_salvar("iso_3_muro.png")
		quit(0)
	return false
