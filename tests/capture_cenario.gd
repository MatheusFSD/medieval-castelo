extends SceneTree
## Capturas do cenário procedural DENTRO DO JOGO (requer janela, não headless):
##   godot --path . --script res://tests/capture_cenario.gd -- <pasta_de_saida>
## Monta a praça de verdade (luz, névoa e câmera isométrica do jogo) e fotografa os pontos onde
## estão as peças novas, com Aldric no quadro para dar a escala. É assim que se julga se um asset
## combina com a praça: a folha de contato (capture_assets.gd) mostra a peça, esta mostra o jogo.

const PONTOS := [
	["01_inicio", Vector3(0, 0, 28)],
	["02_forca", Vector3(-7.5, 0, 24)],
	["03_cemiterio", Vector3(-29, 0, 20)],
	["04_bosque_sudeste", Vector3(27, 0, 30)],
	["05_casa_oeste", Vector3(-22, 0, 4)],
	["06_poco_leste", Vector3(29, 0, 5)],
	["07_meio", Vector3(0, 0, -6)],
	["08_casas_norte", Vector3(-11, 0, -28)],
	["09_portao", Vector3(0, 0, -34)],
	["10_bairro", Vector3(0, 0, -44)],
]

var _frames := 0
var _main: Node
var _saida := ""
var _i := 0
var _camera: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://cenario"
	DirAccess.make_dir_recursive_absolute(_saida)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	get_root().size = Vector2i(1280, 720)


## Câmera igual à do jogo (ortográfica, giro de 45°, inclinação de 35,264°), olhando para `alvo`.
func _olhar(alvo: Vector3, tamanho: float) -> void:
	if _camera == null:
		_camera = Camera3D.new()
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
		_camera.far = 300.0
		_main.add_child(_camera)
	_camera.size = tamanho
	_camera.position = alvo + _camera.basis.z * 80.0
	_camera.current = true


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 20:
		_main._iniciar_partida()
		for k in 6:
			_main.hud.confirmar()
	if _frames < 40:
		return false
	if (_frames - 40) % 12 != 0:
		return false
	if _i >= PONTOS.size():
		root.get_texture().get_image().save_png(_saida.path_join(PONTOS[_i - 1][0] + ".png"))
		print("CAPTURA ", PONTOS[_i - 1][0])
		quit(0)
		return true
	var nome: String = PONTOS[_i][0]
	var alvo: Vector3 = PONTOS[_i][1]
	# Aldric vai junto: a escala das peças só se julga ao lado dele
	var j = _main.jogador
	j.global_position = Vector3(alvo.x, Terreno.altura_em(alvo.x, alvo.z) + 0.05, alvo.z + 3.0)
	_olhar(Vector3(alvo.x, Terreno.altura_em(alvo.x, alvo.z) + 1.0, alvo.z), 26.0)
	if _frames > 40 and _i > 0:
		root.get_texture().get_image().save_png(_saida.path_join(PONTOS[_i - 1][0] + ".png"))
		print("CAPTURA ", PONTOS[_i - 1][0])
	_i += 1
	return false
