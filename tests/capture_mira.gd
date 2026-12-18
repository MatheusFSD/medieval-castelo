extends SceneTree
## Folha de contato do movimento com a mira no mouse: o olhar fixo (a linha amarela) e o corpo andando
## para 8 lados. Serve para ver se as pernas vão para um lado e o peito continua no outro.
## godot --path . --script res://tests/capture_mira.gd -- <pasta_de_saida> [correr]

const QUADRO := Vector2i(320, 300)
const MIRA := Vector3(1, 0, 1)            # para baixo na tela: ele de frente para a câmera
const ESPERA := 34                        # passos de física até a pose de cada direção assentar

var _main: Node
var _passo := 0
var _caso := 0
var _folha: Image
var _saida := "user://"
var _partida := Vector3.ZERO


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_saida = args[0]
	if "correr" in args:
		Input.action_press("correr")
	DirAccess.make_dir_recursive_absolute(_saida)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	root.size = Vector2i(1280, 720)
	_folha = Image.create(QUADRO.x * 4, QUADRO.y * 4, false, Image.FORMAT_RGB8)


func _physics_process(_delta: float) -> bool:
	_passo += 1
	var j = _main.jogador
	if _passo == 5:
		_main._iniciar_partida()
		for i in 4:
			_main.hud.confirmar()
	if _passo == 80:
		for e in get_nodes_in_group("famintos"):
			e.queue_free()
		_main.hud.visible = false
		j.zoom = 0.2
		_partida = j.global_position
	if _passo < 120:
		return false
	j.resistencia = 100.0
	# Duas rodadas: de frente para a câmera e de costas para ela.
	var mira := MIRA if _caso < 8 else -MIRA
	j.mira_roteirizada = j.global_position + mira * 3.0
	var tela := Vector2.from_angle(TAU * (_caso % 8) / 8.0)
	for par in [["andar_dir", tela.x], ["andar_esq", -tela.x], ["andar_tras", tela.y], ["andar_frente", -tela.y]]:
		if par[1] > 0.01:
			Input.action_press(par[0], par[1])
		else:
			Input.action_release(par[0])
	if (_passo - 120) % ESPERA == ESPERA - 1:
		_fotografar(j, tela, mira)
		_caso += 1
		j.global_position = _partida
		j.camera.global_position = j._alvo_camera()
		if _caso == 16:
			_folha.save_png(_saida.path_join("mira_folha.png"))
			print("CAPTURA mira_folha.png")
			quit()
	return false


func _fotografar(j, tela: Vector2, mira: Vector3) -> void:
	j.camera.global_position = j._alvo_camera()
	RenderingServer.force_draw()
	var foto := root.get_texture().get_image()
	foto.convert(Image.FORMAT_RGB8)
	var centro := Vector2(foto.get_size()) * 0.5
	var lado := foto.get_height()
	var corte := foto.get_region(Rect2i(int(centro.x - lado * 0.53), 0, int(lado * 1.06), lado))
	corte.resize(QUADRO.x, QUADRO.y, Image.INTERPOLATE_LANCZOS)
	# Vermelho: para onde anda. Amarelo: para onde olha.
	var meio := Vector2(QUADRO) * 0.5 + Vector2(0, 70)
	for i in range(50, 120):
		var p := meio + tela * i
		corte.fill_rect(Rect2i(int(p.x) - 2, int(p.y) - 2, 4, 4).intersection(Rect2i(Vector2i.ZERO, QUADRO)), Color.RED)
	for i in range(30, 70):
		var p := meio + Vector2(0, signf(mira.x)) * i
		corte.fill_rect(Rect2i(int(p.x) - 2, int(p.y) - 2, 4, 4).intersection(Rect2i(Vector2i.ZERO, QUADRO)), Color.YELLOW)
	_folha.blit_rect(corte, Rect2i(Vector2i.ZERO, QUADRO), Vector2i(_caso % 4, _caso / 4) * QUADRO)
	print(_caso, " ", j.anim.current_animation, " torcao %.2f" % j._torcao)
