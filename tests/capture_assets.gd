extends SceneTree
## Folha de contato de QUALQUER gerador procedural (requer janela, não headless):
##   godot --path . --script res://tests/capture_assets.gd -- <pasta_de_saida> <gerador> [seeds] [filtro]
## <gerador>: pedra, arvore, casa, muralha ou objeto (res://scripts/proc/gerador_<gerador>.gd).
## Salva <gerador>_<n>.png: cada linha é uma predefinição, cada coluna uma seed (4 linhas por imagem),
## na câmera isométrica do jogo, com uma cápsula de 1,8 m como régua. `filtro` limita às
## predefinições cujo nome contém o texto. Também imprime triângulos e medidas de cada predefinição.

const LARGURA := 1600
const ALTURA := 900
const LINHAS_POR_FOLHA := 4

var _vp: SubViewport
var _mundo: Node3D
var _camera: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var saida: String = args[0] if args.size() > 0 else "user://assets"
	var nome: String = args[1] if args.size() > 1 else "pedra"
	var seeds := int(args[2]) if args.size() > 2 else 5
	var filtro: String = args[3] if args.size() > 3 else ""
	DirAccess.make_dir_recursive_absolute(saida)
	_montar_palco()
	_rodar(saida, nome, seeds, filtro)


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
	# Mesma luz da praça (scripts/main.gd): o que se vê aqui é o que aparece no jogo.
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
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
	_camera.far = 400.0
	_vp.add_child(_camera)
	_camera.current = true


## Triângulos de TODAS as superfícies (uma casa tem pedra, madeira, telha...).
func _triangulos(malha: ArrayMesh) -> int:
	var total := 0
	for s in malha.get_surface_count():
		var a := malha.surface_get_arrays(s)
		var ind = a[Mesh.ARRAY_INDEX]
		total += (ind.size() if ind != null and ind.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return total


func _rodar(saida: String, nome: String, seeds: int, filtro: String) -> void:
	var gerador = load("res://scripts/proc/gerador_%s.gd" % nome)
	var pre: Dictionary = gerador.predefinicoes()
	var nomes := []
	for n in pre:
		if filtro == "" or String(n).contains(filtro):
			nomes.append(n)
	var folha := 0
	for inicio in range(0, nomes.size(), LINHAS_POR_FOLHA):
		if _mundo != null:
			_mundo.queue_free()
		_mundo = Node3D.new()
		_vp.add_child(_mundo)
		var grupo: Array = nomes.slice(inicio, inicio + LINHAS_POR_FOLHA)
		# Passo da grade = maior peça da folha (largura/profundidade) + folga
		var pecas := []
		var passo := 1.0
		for n in grupo:
			var linha := []
			for s in seeds:
				var p: Dictionary = (pre[n] as Dictionary).duplicate(true)
				p["seed"] = int(p.get("seed", 1)) + s * 7919
				var r: Dictionary = gerador.gerar_completo(p)
				var caixa: AABB = (r.malha as ArrayMesh).get_aabb()
				passo = maxf(passo, maxf(caixa.size.x, caixa.size.z) * 1.25 + 0.6)
				linha.append(r.malha)
				if s == 0:
					print("%-28s %5d tris  %.2f x %.2f x %.2f m  y_min %.3f  colisor %s" % [n, _triangulos(r.malha),
						caixa.size.x, caixa.size.y, caixa.size.z, caixa.position.y, "sim" if r.get("colisor") != null else "nao"])
			pecas.append(linha)
		# Linhas ao longo da diagonal da tela: colunas em (1,0,-1)/√2 (direita), linhas em (1,0,1)/√2 (para baixo)
		var dir_col := Vector3(1, 0, -1).normalized()
		var dir_lin := Vector3(1, 0, 1).normalized()
		var altura_max := 0.0
		for l in pecas.size():
			for c in seeds:
				var mi := MeshInstance3D.new()
				mi.mesh = pecas[l][c]
				BibliotecaProc.aplicar_materiais(mi)
				mi.position = dir_col * (c - (seeds - 1) * 0.5) * passo + dir_lin * (l - (pecas.size() - 1) * 0.5) * passo * 1.25
				_mundo.add_child(mi)
				altura_max = maxf(altura_max, (pecas[l][c] as ArrayMesh).get_aabb().end.y)
		var chao := MeshInstance3D.new()
		var plano := PlaneMesh.new()
		plano.size = Vector2(400, 400)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 0.18, 0.16)
		plano.material = mat
		chao.mesh = plano
		_mundo.add_child(chao)
		var regua := MeshInstance3D.new()
		var capsula := CapsuleMesh.new()
		capsula.radius = 0.4
		capsula.height = 1.8
		var mat_r := StandardMaterial3D.new()
		mat_r.albedo_color = Color(0.75, 0.2, 0.15)
		capsula.material = mat_r
		regua.mesh = capsula
		regua.position = dir_col * (-(seeds - 1) * 0.5 - 0.75) * passo + Vector3(0, 0.9, 0)
		_mundo.add_child(regua)
		var largura_mundo := (seeds + 1.2) * passo
		var altura_mundo := (pecas.size() + 0.6) * passo * 1.25 * 0.58 + altura_max
		_camera.size = maxf(largura_mundo * ALTURA / LARGURA, altura_mundo)
		_camera.position = Vector3(0, altura_max * 0.35, 0) + _camera.basis.z * 150.0
		for k in 4:
			await process_frame
		var arq := saida.path_join("%s_%d.png" % [nome, folha])
		_vp.get_texture().get_image().save_png(arq)
		print("CAPTURA ", arq, "  linhas: ", grupo)
		folha += 1
	quit(0)
