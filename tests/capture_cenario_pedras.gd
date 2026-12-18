extends SceneTree
## Captura o jogo de verdade (com janela) em pontos onde há pedras, na câmera do jogo, mais uma vista
## de cima da praça com as pedras. O personagem serve de régua (1,8 m).
##   godot --path . --script res://tests/capture_cenario_pedras.gd -- <pasta_de_saida>

# {nome, onde o jogador fica (x, z), zoom da câmera (1 = o do jogo)}
const TOMADAS := [
	{"nome": "m1_cobertura_centro", "x": -1.5, "z": -9.0, "zoom": 1.0},
	{"nome": "m2_canto_noroeste", "x": -31.0, "z": -33.0, "zoom": 0.7},
	{"nome": "m3_muro_leste", "x": 33.0, "z": -12.5, "zoom": 0.7},
	{"nome": "m4_casas_entulho", "x": 14.0, "z": -17.5, "zoom": 0.7},
	{"nome": "m5_cobertura_leste", "x": 13.5, "z": 13.5, "zoom": 1.0},
	{"nome": "m6_canto_sudeste", "x": 33.0, "z": 32.0, "zoom": 0.7},
	{"nome": "m7_inicio", "x": 0.0, "z": 28.0, "zoom": 1.0},
	{"nome": "m8_muro_oeste", "x": -33.0, "z": 15.0, "zoom": 0.7},
]

var _frames := 0
var _main: Node
var _saida := ""
var _tomada := 0
var _aerea: Camera3D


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
		_main.hud.modo = "jogo"
		j.set_physics_process(false)             # o jogador fica onde o pomos; os famintos também
		for e in get_nodes_in_group("famintos"):
			e.set_physics_process(false)
	# Uma tomada a cada 50 quadros: 25 para a câmera chegar, a captura, e vai para a próxima
	if _frames >= 30 and (_frames - 30) % 50 == 0 and _tomada < TOMADAS.size():
		var t: Dictionary = TOMADAS[_tomada]
		j.global_position = Vector3(t.x, Terreno.altura_em(t.x, t.z) + 0.3, t.z)
		j.zoom = t.zoom
	if _frames >= 30 and (_frames - 30) % 50 == 40 and _tomada < TOMADAS.size():
		_salvar(TOMADAS[_tomada].nome + ".png")
		_tomada += 1
	if _tomada == TOMADAS.size() and _aerea == null:
		_aerea = Camera3D.new()
		_aerea.projection = Camera3D.PROJECTION_ORTHOGONAL
		_aerea.size = 84.0
		_aerea.far = 300.0
		_main.add_child(_aerea)
		_aerea.global_position = Vector3(0, 120, 0)
		_aerea.rotation_degrees = Vector3(-90, 0, 0)
		_aerea.current = true
		_frames = 1000
	if _aerea != null and _frames == 1015:
		_salvar("m0_vista_de_cima.png")
		quit(0)
	return false
