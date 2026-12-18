extends SceneTree
## Captura imagens reais da tela (requer janela, não headless).
## godot --path . --script res://tests/capture_visual.gd -- <pasta_de_saida>
## Tomadas: título, praça de cima, golpe, bloqueio e dois closes da empunhadura.

var _frames := 0
var _main: Node
var _saida := ""
var _close: Camera3D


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


## Câmera de close a ~1,8 m na frente/lado do personagem, mirando o peito.
func _close_em(j: Node3D, lado: float) -> void:
	if _close == null:
		_close = Camera3D.new()
		_close.fov = 40
		_main.add_child(_close)
	var frente := Vector3(sin(j.direcao_olhar), 0, cos(j.direcao_olhar))
	var direita := frente.cross(Vector3.UP)
	_close.global_position = j.global_position + frente * 1.8 + direita * lado + Vector3(0, 1.3, 0)
	_close.look_at(j.global_position + Vector3(0, 1.0, 0))
	_close.current = true


func _process(_delta: float) -> bool:
	_frames += 1
	var j = _main.jogador
	if _frames == 30:
		_salvar("01_titulo.png")
		_main._iniciar_partida()
		_main.hud.confirmar()
		_main.hud.confirmar()
		_main.hud.confirmar()
		_main.hud.confirmar()
	if _frames == 90:
		_salvar("02_praca.png")
	if _frames == 100:
		j._virar_para(PI, 1.0)
		j._golpe_do_combo()
	if _frames == 112:
		_salvar("03_golpe.png")
	if _frames == 140:
		j.set_physics_process(false)
		j._tocar("Guarda", 0.0)
	if _frames == 160:
		_salvar("04_bloqueio.png")
		_close_em(j, 0.7)
	if _frames == 175:
		_salvar("05_close_escudo.png")
		j._tocar("Parado", 0.0)
		_close_em(j, -0.9)
	if _frames == 200:
		_salvar("06_close_espada.png")
		quit(0)
	return false
