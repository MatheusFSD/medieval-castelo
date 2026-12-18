extends SceneTree
## Captura imagens das pedras procedurais (requer janela, não headless):
##   godot --path . --script res://tests/capture_pedras.gd -- <pasta_de_saida>
##
## Palco simples: chão escuro, sol com sombra + ambiente, câmera ortográfica isométrica como a do
## jogo (yaw 45°, inclinação 35,264°) e uma cápsula de 1,8 m x 0,4 m de raio como régua.
##  a_grade.png ............ os 4 tipos x 6 seeds, na escala real
##  a_<tipo>.png ........... cada tipo x 6 seeds, de perto
##  b_<tipo>_<parametro>.png  a mesma seed variando um parâmetro de cada vez
##  c_bases.png ............ câmera baixa e lateral: as bases têm que tocar o chão
##  d_biblioteca.png ....... os assets gravados em assets/proc/pedras (o que o jogo usa)

const LARGURA := 1600
const ALTURA := 900
const YAW := deg_to_rad(45.0)
const INCLINACAO := deg_to_rad(35.264)

var _saida := ""
var _filtro := ""                         # 2º argumento: só gera as imagens cujo nome contém este texto
var _vp: SubViewport
var _mundo: Node3D
var _camera: Camera3D
var _material: Material


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://pedras"
	_filtro = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(_saida)
	_material = BibliotecaProc.material("pedra")
	_montar_palco()
	_rodar()


func _montar_palco() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(LARGURA, ALTURA)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.045, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.36, 0.3)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var mundo := WorldEnvironment.new()
	mundo.environment = env
	_vp.add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-52, 35, 0)
	sol.light_color = Color(1.0, 0.93, 0.82)
	sol.light_energy = 0.8
	sol.shadow_enabled = true
	_vp.add_child(sol)
	var chao := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(80, 80)
	chao.mesh = plano
	var mat_chao := StandardMaterial3D.new()
	mat_chao.albedo_color = Color(0.2, 0.185, 0.15)
	mat_chao.roughness = 1.0
	chao.material_override = mat_chao
	_vp.add_child(chao)
	_mundo = Node3D.new()
	_vp.add_child(_mundo)
	_camera = Camera3D.new()
	_camera.near = 0.1
	_camera.far = 150.0
	_vp.add_child(_camera)


func _salvar(nome: String) -> void:
	for _k in 4:                              # sombras e MSAA precisam de alguns quadros
		await process_frame
	_vp.get_texture().get_image().save_png(_saida.path_join(nome))
	print("CAPTURA ", nome)


func _limpar() -> void:
	for f in _mundo.get_children():
		f.free()


func _peca(p: Dictionary, pos: Vector3) -> void:
	var r := GeradorPedra.gerar_completo(p)
	var mi := MeshInstance3D.new()
	mi.mesh = r.malha
	mi.material_override = _material
	mi.position = pos
	_mundo.add_child(mi)


func _capsula(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.height = 1.8
	c.radius = 0.4
	mi.mesh = c
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.2, 0.18)
	mi.material_override = m
	mi.position = pos + Vector3(0, 0.9, 0)
	_mundo.add_child(mi)


## Grade na tela: colunas para a direita, linhas para baixo. `linhas` é uma lista de listas de parâmetros.
func _grade(nome: String, linhas: Array, dx: float, dz: float, capsula: bool) -> void:
	if _filtro != "" and not nome.contains(_filtro):
		return
	_limpar()
	var base := Basis(Vector3.UP, YAW)
	var direita := base.x
	var para_camera := base.z
	var colunas := 0
	var alto := 0.0
	var primeira := -1 if capsula else 0
	for r in linhas.size():
		colunas = maxi(colunas, linhas[r].size())
		for c in linhas[r].size():
			var pos: Vector3 = direita * (c * dx) + para_camera * (r * dz)
			_peca(linhas[r][c], pos)
			alto = maxf(alto, float(linhas[r][c].get("altura", 0.5)))
		if capsula and r == 0:
			_capsula(direita * (-dx) + para_camera * 0.0)
	alto = maxf(alto, 1.8 if capsula else 0.0)
	var centro: Vector3 = direita * ((colunas - 1 + primeira) * dx * 0.5) + para_camera * ((linhas.size() - 1) * dz * 0.5)
	centro.y = alto * 0.3
	var largura_mundo := (colunas - primeira) * dx
	var altura_tela := alto * cos(INCLINACAO) + linhas.size() * dz * sin(INCLINACAO)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = maxf(largura_mundo * float(ALTURA) / LARGURA, altura_tela) * 1.12
	_camera.rotation = Vector3(-INCLINACAO, YAW, 0)
	_camera.global_position = centro + _camera.global_transform.basis.z * 40.0
	await _salvar(nome)


## Cópias de uma predefinição com uma seed por coluna.
func _seeds(preset: String, qtd: int, primeira := 1) -> Array:
	var l := []
	for s in qtd:
		var p: Dictionary = GeradorPedra.predefinicoes()[preset].duplicate()
		p["seed"] = primeira + s
		l.append(p)
	return l


## Mesma seed, um parâmetro variando.
func _variacao(preset: String, seed_: int, parametro: String, valores: Array) -> Array:
	var l := []
	for v in valores:
		var p: Dictionary = GeradorPedra.predefinicoes()[preset].duplicate()
		p["seed"] = seed_
		p[parametro] = v
		l.append(p)
	return l


func _baixa(nome: String, itens: Array) -> void:
	if _filtro != "" and not nome.contains(_filtro):
		return
	_limpar()
	var x := 0.0
	for p in itens:
		x += float(p.largura) * 0.7
		_peca(p, Vector3(x, 0, 0))
		x += float(p.largura) * 0.7 + 0.25
	_capsula(Vector3(-0.9, 0, 0))
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = 22.0
	var distancia := (x * 0.5 + 1.0) / (tan(deg_to_rad(_camera.fov * 0.5)) * float(LARGURA) / ALTURA)
	_camera.global_position = Vector3(x * 0.5, 0.22, distancia)
	_camera.look_at(Vector3(x * 0.5, 0.3, 0.0))
	await _salvar(nome)


## Os assets gravados em assets/proc/pedras (a biblioteca que o jogo usa), uma fileira por tipo.
func _biblioteca(nome: String) -> void:
	if _filtro != "" and not nome.contains(_filtro):
		return
	var nomes := BibliotecaProc.listar("pedras")
	if nomes.is_empty():
		return
	_limpar()
	var base := Basis(Vector3.UP, YAW)
	var linhas := {}
	for n in nomes:
		var tipo := n.get_slice("_", 0)
		linhas[tipo] = linhas.get(tipo, 0) + 1
	var fila := {}
	var colunas := 0
	for n in nomes:
		var tipo := n.get_slice("_", 0)
		var linha := linhas.keys().find(tipo)
		var coluna: int = fila.get(tipo, 0)
		fila[tipo] = coluna + 1
		colunas = maxi(colunas, coluna + 1)
		var mi := BibliotecaProc.instanciar(BibliotecaProc.carregar("pedras", n))
		mi.position = base.x * (coluna * 3.2) + base.z * (linha * 3.4)
		_mundo.add_child(mi)
	_capsula(base.x * -3.2)
	var centro: Vector3 = base.x * ((colunas - 2) * 1.6) + base.z * ((linhas.size() - 1) * 1.7)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = maxf((colunas + 1) * 3.2 * float(ALTURA) / LARGURA, 1.8 * cos(INCLINACAO) + linhas.size() * 3.4 * sin(INCLINACAO)) * 1.1
	_camera.rotation = Vector3(-INCLINACAO, YAW, 0)
	_camera.global_position = centro + _camera.global_transform.basis.z * 40.0
	await _salvar(nome)


func _rodar() -> void:
	await process_frame      # os nós do palco só entram na árvore depois do _initialize
	var tipos := {"pedra_pequena": 0.75, "rocha_grande": 2.5, "entulho": 3.0, "fragmento_construcao": 1.1}
	var linhas := []
	for t in tipos:
		linhas.append(_seeds(t, 6))
	await _grade("a_grade.png", linhas, 3.4, 3.6, true)
	for t in tipos:
		await _grade("a_%s.png" % t, [_seeds(t, 6)], tipos[t], tipos[t], false)
	var pe := "pedra_pequena"
	var ro := "rocha_grande"
	var fr := "fragmento_construcao"
	var faixas := [
		["b_rocha_irregularidade.png", ro, 5, "irregularidade", [0.0, 0.2, 0.4, 0.6, 0.8, 1.0], 2.5],
		["b_rocha_desgaste.png", ro, 5, "desgaste", [0.0, 0.2, 0.4, 0.6, 0.8, 1.0], 2.5],
		["b_rocha_complexidade.png", ro, 5, "complexidade", [0, 1, 2], 2.8],
		["b_rocha_detalhes.png", ro, 5, "detalhes", [3, 5, 8, 12, 18, 24], 2.5],
		["b_rocha_paleta.png", ro, 5, "paleta", ["granito", "ardosia", "musgo", "arenito_sujo"], 2.6],
		["b_pedra_irregularidade.png", pe, 4, "irregularidade", [0.0, 0.2, 0.4, 0.6, 0.8, 1.0], 0.7],
		["b_pedra_desgaste.png", pe, 4, "desgaste", [0.0, 0.2, 0.4, 0.6, 0.8, 1.0], 0.7],
		["b_pedra_complexidade.png", pe, 4, "complexidade", [0, 1, 2], 0.8],
		["b_fragmento_desgaste.png", fr, 3, "desgaste", [0.0, 0.25, 0.5, 0.75, 1.0], 1.2],
		["b_fragmento_complexidade.png", fr, 3, "complexidade", [0, 1, 2], 1.2],
		["b_fragmento_detalhes.png", fr, 3, "detalhes", [1, 2, 3, 4], 1.2],
		["b_fragmento_paleta.png", fr, 3, "paleta", ["granito", "ardosia", "musgo", "arenito_sujo"], 1.2],
		["b_entulho_detalhes.png", "entulho", 3, "detalhes", [4, 8, 12, 18, 24], 3.0],
	]
	for f in faixas:
		await _grade(f[0], [_variacao(f[1], f[2], f[3], f[4])], f[5], f[5], f[5] > 2.0)
	var baixos := []
	for t in tipos:
		baixos.append_array(_seeds(t, 1, 3))
	baixos.append_array(_seeds("rocha_grande", 1, 5))
	await _baixa("c_bases.png", baixos)
	await _biblioteca("d_biblioteca.png")
	quit(0)
