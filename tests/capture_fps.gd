extends SceneTree
## Mede o custo REAL da cena do castelo (requer janela): quadros por segundo com a câmera parada
## em lugares diferentes, e o mesmo com o terreno escondido, para saber de quem é a conta.
##   godot --path . --script res://tests/capture_fps.gd

const PONTOS := [
	{"n": "ponte (terreno à vista)", "p": Vector3(0, 0, 124)},
	{"n": "campo (só terreno)", "p": Vector3(0, -2, 150)},
	{"n": "mercado (só castelo)", "p": Vector3(0, 0, 16)},
	{"n": "salao (dentro)", "p": Vector3(0, 0, -84)},
]
const QUADROS := 50

var _cena: Node
var _cam: Camera3D
var _i := -1
var _f := 0
var _t0 := 0
var _sem_terreno := false


func _initialize() -> void:
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)
	get_root().size = Vector2i(1280, 720)


func _process(_d: float) -> bool:
	_f += 1
	if _i < 0:
		if _f < 20:
			return false
		_cam = Camera3D.new()
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
		_cam.size = 15.0
		_cam.far = 900.0
		_cena.add_child(_cam)
		_cam.current = true
		_i = 0
		_posicionar()
		return false
	if _f - _t0 < QUADROS:
		return false
	var ms := float(Time.get_ticks_msec() - _t0_ms) / float(QUADROS)
	print("%-26s %s  %5.2f ms/quadro  (%.0f fps)"
		% [PONTOS[_i].n, "sem terreno" if _sem_terreno else "   completo", ms, 1000.0 / ms])
	if not _sem_terreno:
		_sem_terreno = true
	else:
		_sem_terreno = false
		_i += 1
	if _i >= PONTOS.size():
		quit(0)
		return true
	_posicionar()
	return false


var _t0_ms := 0

func _posicionar() -> void:
	var p: Vector3 = PONTOS[_i].p
	_cam.position = p + _cam.basis.z * 90.0
	_cena.jogador.position = p + Vector3(0, 0.3, 0)
	_cena.jogador.velocity = Vector3.ZERO
	var terreno: Node3D = _cena.get_node_or_null("TerrenoExterno")
	if terreno != null:
		terreno.visible = not _sem_terreno
	_t0 = _f
	_t0_ms = Time.get_ticks_msec()
