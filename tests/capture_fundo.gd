extends SceneTree
## ONDE O FUNDO DA TELA APARECE (requer janela). Pinta o fundo de magenta, anda por cada setor na
## câmera do jogo e conta os pixels magenta: é buraco no cenário ou a névoa da beirada do terreno.
##   godot --path . --script res://tests/capture_fundo.gd -- [pasta para salvar as piores fotos]
## Cada setor é visto do centro e dos quatro cantos, com o zoom normal e com o mais afastado.

const ZOOMS := [15.0, 22.5]      # CAMERA_TAMANHO e CAMERA_TAMANHO * ZOOM_MAX (player.gd)
const LIMIAR := 0.5              # quanto o pixel tem que puxar para o magenta para contar

var _cena: Node
var _cam: Camera3D
var _f := 0
var _i := -1
var _vistas := []
var _pior := {}
var _pasta := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_pasta = args[0] if args.size() > 0 else ""
	if _pasta != "":
		DirAccess.make_dir_recursive_absolute(_pasta)
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)
	get_root().size = Vector2i(640, 360)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 5:
		for n in _cena.get_children():
			if n is CanvasLayer:
				n.visible = false
		_cena.set_process(false)
		_cena.jogador.process_mode = Node.PROCESS_MODE_DISABLED
		_cena._env.fog_enabled = false
		_cena._env.background_color = Color(1, 0, 1)
		_cam = Camera3D.new()
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
		_cam.far = 400.0
		_cena.add_child(_cam)
		_cam.current = true
		for s: Setor in _cena.setores:
			for k in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var x: float = s.x + k.x * (s.largura * 0.5 - 1.5)
				var z: float = s.z + k.y * (s.profundidade * 0.5 - 1.5)
				for zoom in ZOOMS:
					_vistas.append([s.nome, Vector3(x, s.altura_em(x, z) + 1.0, z), zoom])
	if _f < 10 or _f % 3 != 0:
		return false
	if _i >= 0:
		_contar()
	_i += 1
	if _i >= _vistas.size():
		var nomes := _pior.keys()
		nomes.sort_custom(func(a, b): return _pior[a][0] > _pior[b][0])
		for n in nomes:
			print("FUNDO %5.1f%%  %-16s de (%.0f, %.0f) zoom %.1f" % [_pior[n][0], n, _pior[n][1].x, _pior[n][1].z, _pior[n][2]])
		quit()
		return true
	_cam.size = _vistas[_i][2]
	_cam.position = (_vistas[_i][1] as Vector3) + _cam.basis.z * 150.0
	RenderingServer.global_shader_parameter_set("jogador_mundo", (_vistas[_i][1] as Vector3) - Vector3(0, 1, 0))
	return false


func _contar() -> void:
	var im := root.get_texture().get_image()
	var n := 0
	for y in range(0, im.get_height(), 4):
		for x in range(0, im.get_width(), 4):
			var c := im.get_pixel(x, y)
			if minf(c.r, c.b) - c.g > LIMIAR:
				n += 1
	var pc := 100.0 * n * 16.0 / (im.get_width() * im.get_height())
	var nome: String = _vistas[_i][0]
	if not _pior.has(nome) or pc > _pior[nome][0]:
		_pior[nome] = [pc, _vistas[_i][1], _vistas[_i][2]]
		if _pasta != "" and pc > 0.3:
			im.save_png(_pasta.path_join(nome + ".png"))
