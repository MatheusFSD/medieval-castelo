extends SceneTree
## Folha de contato do camponês recolorível (requer janela, não headless):
##   godot --path . --script res://tests/capture_aparencia.gd -- <pasta_de_saida> [seed]
## Linha de cima: 6 camponeses sorteados. Linha de baixo: uma família, o primeiro e 5 herdeiros em
## sequência (Aparencia.herdar). Salva aparencia_iso.png (câmera do jogo) e aparencia_perto.png.

const LARGURA := 1600
const ALTURA := 900
const PASSO := 1.1

var _vp: SubViewport
var _camera: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var saida: String = args[0] if args.size() > 0 else "user://aparencia"
	var semente := int(args[1]) if args.size() > 1 else 7
	DirAccess.make_dir_recursive_absolute(saida)
	_montar_palco()
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var fila_sorteada := []
	for i in 6:
		fila_sorteada.append(Aparencia.sortear(rng))
	var familia := [Aparencia.sortear(rng)]
	for i in 5:
		familia.append(Aparencia.herdar(familia[-1], rng))
	for i in 6:
		_colocar(fila_sorteada[i], Vector3((i - 2.5) * PASSO, 0, -0.9))
		_colocar(familia[i], Vector3((i - 2.5) * PASSO, 0, 0.9))
	_rodar(saida)


func _montar_palco() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(LARGURA, ALTURA)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.085, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.36, 0.3)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(-25.0), 0)
	sol.light_color = Color(1.0, 0.93, 0.82)
	sol.light_energy = 0.8
	sol.shadow_enabled = true
	_vp.add_child(sol)
	var chao := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(40, 40)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.18, 0.16)
	plano.material = mat
	chao.mesh = plano
	_vp.add_child(chao)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.far = 400.0
	_vp.add_child(_camera)
	_camera.current = true


func _colocar(ap: Dictionary, pos: Vector3) -> void:
	var modelo: Node3D = CorpoHeroi.criar()
	modelo.position = pos
	_vp.add_child(modelo)
	Aparencia.aplicar(modelo, ap)
	var anim := CorpoHeroi.animador(modelo)
	anim.play("espada/Parado")


func _rodar(saida: String) -> void:
	# câmera do jogo: isométrica, de cima
	_camera.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(0.0), 0)
	_camera.size = 5.2
	_camera.position = Vector3(0, 0.9, 0) + _camera.basis.z * 60.0
	for k in 8:
		await process_frame
	_vp.get_texture().get_image().save_png(saida.path_join("aparencia_iso.png"))
	print("CAPTURA aparencia_iso.png")
	# perto, quase na altura dos olhos, para ver rosto, decote e cinto
	_camera.rotation = Vector3(deg_to_rad(-8.0), 0, 0)
	_camera.size = 3.4
	_camera.position = Vector3(0, 1.0, 0) + _camera.basis.z * 60.0
	for k in 4:
		await process_frame
	_vp.get_texture().get_image().save_png(saida.path_join("aparencia_perto.png"))
	print("CAPTURA aparencia_perto.png")
	# rostos da família (linha da frente), dois por vez, quase na altura dos olhos
	# câmera na horizontal: a fila de trás fica escondida atrás da da frente
	_camera.rotation = Vector3.ZERO
	_camera.size = 0.8
	for par in 3:
		var x := (par * 2 - 2.5 + 0.5) * PASSO
		_camera.position = Vector3(x, 1.5, 0) + _camera.basis.z * 60.0
		for k in 3:
			await process_frame
		_vp.get_texture().get_image().save_png(saida.path_join("aparencia_rostos_%d.png" % par))
	print("CAPTURA aparencia_rostos_0..2.png")
	quit(0)
