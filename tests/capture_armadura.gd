extends SceneTree
## Folha de contato da armadura (requer janela, não headless):
##   godot --path . --script res://tests/capture_armadura.gd -- <pasta_de_saida>
## Linha de trás: o mesmo camponês vestindo aos poucos (nada, pernas, + tronco e braços, completa,
## completa na guarda). Linha da frente: armadura completa congelada em poses de movimento e ataque.
## Ao lado, as seis peças como ficam caídas no chão. Salva armadura_iso.png, armadura_perto.png e
## armadura_costas.png.

const LARGURA := 1600
const ALTURA := 900
const PASSO := 1.2
const VESTINDO := [[], ["grevas", "coxotes"], ["grevas", "coxotes", "peitoral", "bracadeiras"],
	["elmo", "peitoral", "ombreiras", "bracadeiras", "coxotes", "grevas"],
	["elmo", "peitoral", "ombreiras", "bracadeiras", "coxotes", "grevas"]]
const POSES_TRAS := [["Parado", 0.0], ["Parado", 0.0], ["Parado", 0.0], ["Parado", 0.0],
	["Guarda", 0.6]]
const POSES_FRENTE := [["Andar", 0.3], ["Correr", 0.2], ["Golpe_C", 0.35],
	["Golpe_Pesado", 1.0], ["Roll", 0.45]]

var _vp: SubViewport
var _camera: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var saida: String = args[0] if args.size() > 0 else "user://armadura"
	DirAccess.make_dir_recursive_absolute(saida)
	_montar_palco()
	var ap := Aparencia.sortear(_rng(5))
	var material := Armadura.criar_material()
	for i in 5:
		_colocar(ap, VESTINDO[i], material, POSES_TRAS[i], Vector3((i - 2) * PASSO, 0, -1.0))
		_colocar(ap, VESTINDO[3], material, POSES_FRENTE[i], Vector3((i - 2) * PASSO, 0, 1.0))
	var PecaScript = load("res://scripts/peca_armadura.gd")
	for i in Armadura.ORDEM.size():
		var p = PecaScript.criar(Armadura.ORDEM[i])
		p.position = Vector3(3.8 + (i % 2) * 1.1, 0, -1.6 + (i / 2) * 1.3)
		_vp.add_child(p)
	_rodar(saida)


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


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


func _colocar(ap: Dictionary, itens: Array, material: Material, pose: Array, pos: Vector3) -> void:
	var modelo: Node3D = CorpoHeroi.criar()
	modelo.position = pos
	_vp.add_child(modelo)
	Aparencia.aplicar(modelo, ap)
	var esq := modelo.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for item in itens:
		Armadura.vestir(esq, item, material)
	var anim := CorpoHeroi.animador(modelo)
	anim.play(CorpoHeroi.caminho(anim, pose[0]))
	anim.seek(pose[1], true)
	anim.pause()


func _foto(nome: String, frames := 4) -> void:
	for k in frames:
		await process_frame
	_vp.get_texture().get_image().save_png(nome)
	print("CAPTURA ", nome.get_file())


func _rodar(saida: String) -> void:
	_camera.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(20.0), 0)
	_camera.size = 5.6
	_camera.position = Vector3(0.8, 0.9, 0) + _camera.basis.z * 60.0
	await _foto(saida.path_join("armadura_iso.png"), 8)
	_camera.rotation = Vector3(deg_to_rad(-8.0), 0, 0)
	_camera.size = 3.6
	_camera.position = Vector3(0.3, 1.0, 0) + _camera.basis.z * 60.0
	await _foto(saida.path_join("armadura_perto.png"))
	_camera.rotation = Vector3(deg_to_rad(-12.0), PI, 0)
	_camera.size = 3.6
	_camera.position = Vector3(0.3, 1.0, 0) + _camera.basis.z * 60.0
	await _foto(saida.path_join("armadura_costas.png"))
	quit(0)
