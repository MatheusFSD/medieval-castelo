extends SceneTree
## Fotos da ENTRADA (terreno de fora, fosso, ponte), que não cabem na captura por setor porque o
## campo não é setor nenhum. Descartável quando o terreno estiver aprovado.
##   godot --path . --script res://tests/capture_entrada.gd -- <pasta>

const TOMADAS := [
	{"n": "a_campo_e_ponte", "p": Vector3(0, 0, 140), "s": 70.0},
	{"n": "c_boca_da_ponte", "p": Vector3(0, -1, 137), "s": 22.0},
	{"n": "f_adarve_por_fora", "p": Vector3(96, 2, -20), "s": 46.0},
	{"n": "g_torre_por_fora", "p": Vector3(-30, 6, -150), "s": 90.0},
	{"n": "e_largo", "p": Vector3(-6, -2, 112), "s": 120.0},
]

var _frames := 0
var _cena: Node
var _saida := ""
var _i := -1
var _cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://entrada"
	DirAccess.make_dir_recursive_absolute(_saida)
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)
	get_root().size = Vector2i(1280, 720)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 20 or (_frames - 20) % 8 != 0:
		return false
	if _i >= 0:
		var nome: String = TOMADAS[_i].n
		root.get_texture().get_image().save_png(_saida.path_join(nome + ".png"))
		print("CAPTURA ", nome)
	_i += 1
	if _i >= TOMADAS.size():
		quit(0)
		return true
	if _cam == null:
		_cam = Camera3D.new()
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
		_cam.far = 900.0
		_cena.add_child(_cam)
	var t: Dictionary = TOMADAS[_i]
	_cam.size = float(t.s)
	_cam.position = (t.p as Vector3) + _cam.basis.z * 120.0
	_cena.jogador.position = (t.p as Vector3) + Vector3(0, 1.0, 0)
	_cena.jogador.velocity = Vector3.ZERO
	_cam.current = true
	return false
