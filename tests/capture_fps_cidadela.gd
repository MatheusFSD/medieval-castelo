extends SceneTree
## Custo REAL da cidadela (requer janela, GL Compatibility): câmera em terceira pessoa (4 m atrás e
## 2,2 m acima do jogador) em pontos da rota, vsync desligado. Mede ms/quadro, triângulos, chamadas de
## desenho e memória — com o terreno e sem ele, para saber de quem é a conta.
##   godot --path . --script res://tests/capture_fps_cidadela.gd

## p = onde o jogador fica (x, z; y = piso ali), olha = para onde a câmera aponta (x, z)
const PONTOS := [
	{"n": "ponte", "p": Vector2(0, 250), "olha": Vector2(0, 150)},
	{"n": "patio_entrada", "p": Vector2(0, 178), "olha": Vector2(0, 100)},
	{"n": "vila", "p": Vector2(-30, 165), "olha": Vector2(-80, 150)},
	{"n": "mercado", "p": Vector2(4, 118), "olha": Vector2(0, 40)},
	{"n": "patio_armas", "p": Vector2(-8, 4), "olha": Vector2(-8, -60)},
	{"n": "salao", "p": Vector2(-9, -35), "olha": Vector2(-9, -70)},
	{"n": "celas", "p": Vector2(30, -63), "olha": Vector2(70, -63)},
	{"n": "adarve_leste_sul", "p": Vector2(98, 150), "olha": Vector2(98, 40)},
	{"n": "pomar", "p": Vector2(37, -178), "olha": Vector2(60, -260)},
	{"n": "trono", "p": Vector2(-2, -265), "olha": Vector2(-2, -228)},
	{"n": "terraco_menagem", "p": Vector2(30, -310), "olha": Vector2(60, 100)},
]
const QUADROS := 90
const AQUECE := 20

var _cena: Node
var _cam: Camera3D
var _i := -1
var _f := 0
var _t0 := 0
var _t0_us := 0
var _sem_terreno := false
var _linhas := []


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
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
		_cam.current = true
		_i = 0
		_posicionar()
		return false
	if _f - _t0 == AQUECE:
		_t0_us = Time.get_ticks_usec()
	if _f - _t0 < AQUECE + QUADROS:
		return false
	var ms := float(Time.get_ticks_usec() - _t0_us) / 1000.0 / float(QUADROS)
	var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var cham := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var linha := "%-18s %s  %6.2f ms  (%4.0f fps)  %7d tris  %4d chamadas" % [PONTOS[_i].n,
		"sem terreno" if _sem_terreno else "   completo", ms, 1000.0 / ms, tris, cham]
	print(linha)
	_linhas.append({"n": PONTOS[_i].n, "terreno": not _sem_terreno, "ms": ms, "tris": tris, "chamadas": cham})
	if not _sem_terreno:
		_sem_terreno = true
	else:
		_sem_terreno = false
		_i += 1
	if _i >= PONTOS.size():
		_fim()
		return true
	_posicionar()
	return false


func _fim() -> void:
	var com := _linhas.filter(func(l): return l.terreno)
	var pior: Dictionary = com[0]
	var soma := 0.0
	for l in com:
		soma += l.ms
		if l.ms > pior.ms:
			pior = l
	print("MEDIA %.2f ms (%.0f fps) | PIOR %s %.2f ms (%.0f fps) | memória estática %.0f MB | vídeo %.0f MB | %s"
		% [soma / com.size(), 1000.0 / (soma / com.size()), pior.n, pior.ms, 1000.0 / pior.ms,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		RenderingServer.get_video_adapter_name()])
	quit(0)


func _posicionar() -> void:
	var p: Vector2 = PONTOS[_i].p
	var o: Vector2 = PONTOS[_i].olha
	var y := _chao(p)
	var dir := Vector3(o.x - p.x, 0, o.y - p.y).normalized()
	_cena.jogador.position = Vector3(p.x, y + 0.2, p.y)
	_cena.jogador.velocity = Vector3.ZERO
	var olho := Vector3(p.x, y + 2.2, p.y) - dir * 4.0
	_cam.look_at_from_position(olho, olho + dir * 10.0 + Vector3(0, -1.2, 0))
	var terreno: Node3D = _cena.find_child("TerrenoCidadela", true, false) if CasteloMapa.CIDADELA \
		else _cena.get_node_or_null("TerrenoExterno")
	if terreno != null:
		terreno.visible = not _sem_terreno
	if _cena.has_method("aplicar_ambiente_agora"):
		_cena.call_deferred("aplicar_ambiente_agora")
	_t0 = _f


func _chao(p: Vector2) -> float:
	var s: Setor = Setor.em(_cena.setores, p.x, p.y)
	return s.altura_em(p.x, p.y) if s != null else TerrenoCastelo.altura_em(p.x, p.y)
