extends SceneTree
## PRINTS do castelo no Godot, na altura dos olhos do jogo: câmera 4 m atrás e 2,4 m acima do jogador,
## olhando para a frente, em pontos da rota. Tirar sempre que ajustar o castelo.
##   godot --path . --script res://tests/capture_cidadela.gd [-- <pasta>]
## Saída: capturas/cidadela/ (pasta separada, com .gdignore: o Godot não importa os PNG).

## p = onde o jogador fica (x, z; y = o piso ali), olha = para onde ele olha (x, z)
const PONTOS := [
	{"n": "01_nascimento", "p": Vector2(0, 229), "olha": Vector2(0, 150)},
	{"n": "02_meio_da_ponte", "p": Vector2(0, 200), "olha": Vector2(0, 150)},
	{"n": "03_boca_da_barbaca", "p": Vector2(0, 176), "olha": Vector2(0, 120)},
	{"n": "04_barbaca", "p": Vector2(0, 163), "olha": Vector2(0, 120)},
	{"n": "05_patio_entrada", "p": Vector2(0, 148), "olha": Vector2(0, 100)},
	{"n": "06_patio_para_vila", "p": Vector2(-14, 138), "olha": Vector2(-60, 138)},
	{"n": "07_escada_mercado", "p": Vector2(0, 126), "olha": Vector2(0, 80)},
	{"n": "08_mercado", "p": Vector2(0, 92), "olha": Vector2(0, 40)},
	{"n": "09_vila", "p": Vector2(-60, 140), "olha": Vector2(-100, 140)},
	{"n": "10_escadaria", "p": Vector2(0, 50), "olha": Vector2(0, 0)},
	{"n": "11_patio_armas", "p": Vector2(0, -16), "olha": Vector2(0, -50)},
	{"n": "12_salao", "p": Vector2(-16, -56), "olha": Vector2(-16, -90)},
	{"n": "13_biblioteca", "p": Vector2(2, -128), "olha": Vector2(2, -150)},
	{"n": "14_adarve", "p": Vector2(90, 60), "olha": Vector2(90, 0)},
	{"n": "15_trono", "p": Vector2(-60, -206), "olha": Vector2(-76, -230)},
	{"n": "16_menagem", "p": Vector2(28, -246), "olha": Vector2(-20, 200)},
]
const ESPERA := 12

var _cena: Node
var _cam: Camera3D
var _jog: Node3D
var _i := -1
var _f := 0
var _saida := "res://capturas/cidadela"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_saida = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_saida))
	var ign := ProjectSettings.globalize_path(_saida).path_join(".gdignore")
	if not FileAccess.file_exists(ign):
		FileAccess.open(ign, FileAccess.WRITE).store_string("")
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)
	get_root().size = Vector2i(1280, 720)


func _process(_d: float) -> bool:
	_f += 1
	if _i < 0:
		if _f < 30:
			return false
		_cam = Camera3D.new()
		_cam.fov = 70.0
		_cam.far = 6000.0
		_cena.add_child(_cam)
		_jog = get_first_node_in_group("jogador") as Node3D
		_i = 0
		_posicionar()
		return false
	if _f < ESPERA:
		return false
	var arq := ProjectSettings.globalize_path(_saida).path_join(String(PONTOS[_i].n) + ".png")
	root.get_texture().get_image().save_png(arq)
	_i += 1
	if _i >= PONTOS.size():
		print("prints em ", ProjectSettings.globalize_path(_saida))
		quit(0)
		return true
	_posicionar()
	return false


func _posicionar() -> void:
	_f = 0
	var pt: Dictionary = PONTOS[_i]
	var p: Vector2 = pt.p
	var y := _piso(p)
	var dir := (Vector2(pt.olha) - p).normalized()
	var d3 := Vector3(dir.x, 0, dir.y)
	var pe := Vector3(p.x, y, p.y)
	if _jog != null:
		_jog.global_position = pe + Vector3(0, 0.1, 0)
		if _jog is CharacterBody3D:
			(_jog as CharacterBody3D).velocity = Vector3.ZERO
		_jog.process_mode = Node.PROCESS_MODE_DISABLED
	_cam.look_at_from_position(pe - d3 * 4.0 + Vector3(0, 2.4, 0), pe + d3 * 6.0 + Vector3(0, 1.2, 0), Vector3.UP)
	_cam.make_current()


func _piso(p: Vector2) -> float:
	var s := Setor.em(CasteloMapa.setores(), p.x, p.y)
	if s != null:
		return s.altura_em(p.x, p.y)
	return TerrenoCastelo.altura_em(p.x, p.y)
