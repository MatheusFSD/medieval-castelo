extends SceneTree
## Capturas do blockout do castelo (requer janela):
##   godot --path . --script res://tests/capture_castelo.gd -- <pasta_de_saida>
## Salva a planta inteira vista de cima e uma foto de cada setor na câmera do jogo.

var _frames := 0
var _cena: Node
var _saida := ""
var _i := -1
var _cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://castelo"
	DirAccess.make_dir_recursive_absolute(_saida)
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)
	get_root().size = Vector2i(1280, 720)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 20 or (_frames - 20) % 8 != 0:
		return false
	var setores: Array = _cena.setores
	if _i >= 0:
		var nome: String = "planta" if _i == 0 else "%02d_%s" % [_i, setores[_i - 1].nome]
		root.get_texture().get_image().save_png(_saida.path_join(nome + ".png"))
		print("CAPTURA ", nome)
	_i += 1
	if _i > setores.size():
		quit(0)
		return true
	if _cam == null:
		_cam = Camera3D.new()
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
		_cam.far = 900.0
		_cena.add_child(_cam)
	_cena.modo_planta(_i == 0)
	if _i == 0:
		_cam.size = 270.0
		_cam.position = _cena._centro_do_mapa() + _cam.basis.z * 320.0
	elif _i <= setores.size():
		var s = setores[_i - 1]
		_cam.size = 18.0     # perto do enquadramento do jogo (CAMERA_TAMANHO = 15): julgar de longe esconde defeito de textura
		var alvo := Vector3(s.x, s.altura_em(s.x, s.z) + 1.0, s.z)
		_cam.position = alvo + _cam.basis.z * 70.0
		_cena.jogador.position = Vector3(s.x, s.altura_em(s.x, s.z) + 0.3, s.z + 2.0)
		_cena.jogador.velocity = Vector3.ZERO
		_cena._trocar_setor(s)
		_cena.aplicar_ambiente_agora()
	_cam.current = true
	return false
