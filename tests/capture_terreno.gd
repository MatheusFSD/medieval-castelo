extends SceneTree
## Captura o terreno (poça de lama, grama, vista geral) e mede o custo da grama em chamadas de desenho.
## godot --path . --script res://tests/capture_terreno.gd -- <pasta_de_saida>

var _frames := 0
var _main: Node
var _saida := ""
var _t: Terreno
var _p_lama := Vector3.ZERO
var _p_grama := Vector3.ZERO
var _p_colina := Vector3.ZERO
var _camera: Camera3D
var _prim_com := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://"
	DirAccess.make_dir_recursive_absolute(_saida)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	get_root().size = Vector2i(1280, 720)


func _salvar(nome: String) -> void:
	root.get_texture().get_image().save_png(_saida.path_join(nome))
	print("CAPTURA ", nome)


func _chamadas() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _primitivas() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


## Procura o ponto jogável com mais lama e o com mais grama densa à volta.
func _escolher_pontos() -> void:
	var melhor_l := -1.0
	var melhor_g := -1.0
	var melhor_c := -1.0
	for x in range(-34, 35, 2):
		for z in range(-34, 35, 2):
			if LevelBuilder.ocupado(x, z, 2.5):
				continue
			var l := 0.0
			var g := 0.0
			for dx in range(-4, 5, 2):
				for dz in range(-4, 5, 2):
					l += _t.lama_em(x + dx, z + dz)
					g += _t.grama_em(x + dx, z + dz)
			if l > melhor_l and _t.em_lama(x, z):
				melhor_l = l
				_p_lama = Vector3(x, Terreno.altura_em(x, z) + 0.3, z)
			if Terreno.altura_em(x, z) > melhor_c:
				melhor_c = Terreno.altura_em(x, z)
				_p_colina = Vector3(x, melhor_c, z)
			if g > melhor_g and not _t.em_lama(x, z):
				melhor_g = g
				_p_grama = Vector3(x, Terreno.altura_em(x, z) + 0.3, z)


func _process(_delta: float) -> bool:
	_frames += 1
	var j = _main.jogador
	if _frames == 20:
		_t = _main.praca["terreno"]
		_main._iniciar_partida()
		for i in 4:
			_main.hud.confirmar()
		_main.hud.modo = "jogo"
		j.set_physics_process(false)
		for e in get_nodes_in_group("famintos"):
			e.set_physics_process(false)
		_escolher_pontos()
		print("lama em ", _p_lama, "  grama em ", _p_grama)
		j.global_position = _p_lama
		j.zoom = 0.62
	if _frames == 70:
		_salvar("terreno_1_lama.png")
		j.global_position = _p_grama
	if _frames == 120:
		_salvar("terreno_2_grama.png")
		j.global_position = Vector3(0, Terreno.altura_em(0.0, 10.0) + 0.3, 10)
		j.zoom = 1.5
	if _frames == 170:
		_salvar("terreno_3_geral.png")
	if _frames == 180:
		_prim_com = _primitivas()
		print("MEDIDA com grama:  chamadas=", _chamadas(), " primitivas=", _prim_com)
		_t.grama.visible = false
	if _frames == 190:
		var prim_sem := _primitivas()
		print("MEDIDA sem grama:  chamadas=", _chamadas(), " primitivas=", prim_sem)
		_t.grama.visible = true
		# Só uma janela de verdade (renderizador real) prova isto; --headless não. Se a grama não
		# desenha nada, ligar/desligar não muda a contagem: foi assim que o bug dos tufos na origem apareceu.
		var ok_desenha := _prim_com > prim_sem
		# O renderizador guarda a cor em meia precisão (erro até ~0,001); a matriz volta exata.
		var lido := PackedFloat32Array()
		for bloco in _t.grama.get_children():
			lido.append_array(((bloco as MultiMeshInstance3D).multimesh as MultiMesh).buffer)
		var ok_dados := lido.size() == _t._buffer_grama.size() and lido.size() > 0
		var maior := 0.0
		for i in mini(lido.size(), _t._buffer_grama.size()):
			maior = maxf(maior, absf(lido[i] - _t._buffer_grama[i]))
		ok_dados = ok_dados and maior < 0.002
		print(("OK    " if ok_desenha else "FALHA ") + "a grama é desenhada (+%d triângulos com ela ligada)" % (_prim_com - prim_sem))
		print(("OK    " if ok_dados else "FALHA ") + "o renderizador guardou os mesmos dados dos tufos")
		if not (ok_desenha and ok_dados):
			quit(1)
		# Fotos rasantes (perspectiva) para ver a geometria do relevo: poça no fundo do buraco e colina
		_camera = Camera3D.new()
		_camera.fov = 55
		_main.add_child(_camera)
		_camera.current = true
		_apontar(_p_lama + Vector3(5.5, 0.0, 5.5), _p_lama)
	if _frames == 230:
		_salvar("terreno_4_buraco_rasante.png")
		_apontar(_p_colina + Vector3(6.0, 0.0, 6.0), _p_colina)
	if _frames == 270:
		_salvar("terreno_5_colina_rasante.png")
		quit(0)
	return false


func _apontar(de: Vector3, para: Vector3) -> void:
	var olho := Vector3(de.x, Terreno.altura_em(de.x, de.z) + 1.3, de.z)
	_camera.global_position = olho
	_camera.look_at(Vector3(para.x, Terreno.altura_em(para.x, para.z), para.z))
