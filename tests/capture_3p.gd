extends SceneTree
## Fotos à ALTURA DOS OLHOS (câmera em perspectiva) da arquitetura nova, e a conta do que se
## desenha em cada uma: triângulos, chamadas de desenho e memória.
##   godot --path . --script res://tests/capture_3p.gd -- <pasta> [prefixo_do_nome]
## "0_jogo" é a câmera do próprio jogador (terceira pessoa) no ponto de partida.

## p = onde fica o olho (x, z; y = metros acima do piso ali), alvo = para onde olha (y idem)
const TOMADAS := [
	{"n": "0_jogo", "jogo": true},
	{"n": "a_ponte", "p": Vector3(4, 1.7, 128), "alvo": Vector3(0, 6, 95)},
	{"n": "b_barbaca_dentro", "p": Vector3(2, 1.7, 97), "alvo": Vector3(0, 3, 84)},
	{"n": "c_patio_entrada", "p": Vector3(-6, 1.7, 80), "alvo": Vector3(10, 4, 58)},
	{"n": "d_patio_volta", "p": Vector3(8, 1.7, 58), "alvo": Vector3(0, 6, 90)},
	{"n": "e_mercado", "p": Vector3(0, 1.7, 36), "alvo": Vector3(-10, 4, 0)},
	{"n": "f_capela", "p": Vector3(-50, 1.7, 0), "alvo": Vector3(-74, 7, 0)},
	{"n": "g_patio_armas", "p": Vector3(0, 1.7, -28), "alvo": Vector3(0, 6, -64)},
	{"n": "h_salao", "p": Vector3(0, 1.7, -67), "alvo": Vector3(-6, 3, -100)},
	{"n": "i_biblioteca", "p": Vector3(-34, 1.7, -84), "alvo": Vector3(-60, 4, -84)},
	{"n": "j_celas", "p": Vector3(-94, 1.7, -8), "alvo": Vector3(-130, 2, -8)},
	{"n": "k_adarve", "p": Vector3(88, 1.7, 20), "alvo": Vector3(88, 2, -40)},
	{"n": "l_antecamara", "p": Vector3(-24, 1.7, -178), "alvo": Vector3(-24, 5, -206)},
	{"n": "m_trono", "p": Vector3(-24, 1.7, -211), "alvo": Vector3(-24, 6, -254)},
	{"n": "n_aereo", "p": Vector3(70, 60, 170), "alvo": Vector3(-10, 0, -40), "absoluto": true},
]

var _frames := 0
var _cena: Node
var _saida := ""
var _prefixo := ""
var _i := -1
var _cam: Camera3D
var _maior_tris := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://tp"
	_prefixo = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(_saida)
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)
	get_root().size = Vector2i(1280, 720)


func _altura(x: float, z: float) -> float:
	var s := Setor.em(_cena.setores, x, z, 999.0)
	return s.altura_em(x, z) if s != null else 0.0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 30 or (_frames - 30) % 10 != 0:
		return false
	if _i >= 0:
		var nome: String = TOMADAS[_i].n
		root.get_texture().get_image().save_png(_saida.path_join(_prefixo + nome + ".png"))
		var vp := root.get_viewport_rid()
		var tris := RenderingServer.viewport_get_render_info(vp,
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var chamadas := RenderingServer.viewport_get_render_info(vp,
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		_maior_tris = maxi(_maior_tris, tris)
		print("CAPTURA %-18s tris %7d  chamadas %4d" % [nome, tris, chamadas])
	_i += 1
	if _i >= TOMADAS.size():
		print("MAIOR %d tris | memória estática %.0f MB | vídeo %.0f MB | FPS %d" % [_maior_tris,
				OS.get_static_memory_usage() / 1048576.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
				Engine.get_frames_per_second()])
		quit(0)
		return true
	var t: Dictionary = TOMADAS[_i]
	if t.get("jogo", false):
		return false
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 64.0
		_cam.far = 420.0
		_cena.add_child(_cam)
	var p: Vector3 = t.p
	var a: Vector3 = t.alvo
	if not t.get("absoluto", false):
		p.y += _altura(p.x, p.z)
		a.y += _altura(a.x, a.z)
	_cam.position = p
	_cam.look_at_from_position(p, a)
	# Aldric vai junto: a luz e a névoa do setor seguem o setor onde ele está.
	_cena.jogador.position = Vector3(p.x, _altura(p.x, p.z) + 0.2, p.z) + (a - p).normalized().slide(Vector3.UP) * -1.5
	_cena.jogador.velocity = Vector3.ZERO
	_cam.current = true
	if _cena.has_method("aplicar_ambiente_agora"):
		_cena.call_deferred("aplicar_ambiente_agora")
	return false
