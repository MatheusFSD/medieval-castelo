extends Node3D
## Cena principal: monta a praça de Vaelmoor, o jogador, os famintos, o HUD e o
## shader de tilt-shift. Controla o fluxo: título -> praça -> portão -> fim.

const INTRO := [
	"Vaelmoor, inverno. Faz três meses que o trigo apodreceu nos celeiros e os corvos deixaram de sobrevoar a cidade.",
	"Aldric, escudeiro sem senhor, foi o último a atravessar o Portão do Norte antes que o bispo mandasse fechá-lo.",
	"Lá fora ficaram os que ainda respiravam. Aqui dentro, a fome fez o resto: os mortos levantaram de bocas abertas, procurando o que ainda sobra de carne.",
	"Você tem a espada que foi do seu pai, um escudo de carvalho com a pintura apagada e uma ração de pão duro.",
	"Atravesse a praça. Mantenha a fome longe. E descubra por que o sino da capela ainda toca sozinho.",
]
const CHEGADA := [
	"A praça está em silêncio. Os famintos vagam entre as casas, sem pressa, como quem espera.",
	"Derrube todos eles. Só então o portão do norte vai ceder.",
]
const FINAL := [
	"O portão range atrás de você e a cidade se fecha em silêncio.",
	"Do alto da torre, o sino toca uma vez. Depois outra, e outra. Não é um chamado de socorro. É a fome avisando que há mais em Vaelmoor esperando.",
]

const SHADER := "res://shaders/tilt_shift.gdshader"

var jogador: Jogador
var hud: HUD
var overlay: ColorRect
var praca: Dictionary
var _comidas: Array = []           # marcadores de ração ainda não coletados
var _marcadores: Array = []
var _portao_aberto := false
var _em_jogo := false
var _tempo := 0.0
# Medição de carregamento e custo por frame (ver tools/medir_web.js). Ligada em builds web e com --medida.
var _medir := OS.has_feature("web") or OS.get_cmdline_user_args().has("--medida")
var _quadros := 0
var _marcas: Dictionary = {}        # etapa -> ms gastos na montagem da cena
var _marca_ms := 0
var _atividade: Atividade           # põe os famintos distantes para dormir
var _corpos_aquecidos_ms := 0
var _relogio_lod := 0.0             # nível de detalhe da grama: poucas vezes por segundo, não a cada frame
var _centro_lod := Vector3(INF, 0, INF)


func _ready() -> void:
	# Esta cena NÃO é PROCESS_MODE_ALWAYS: os filhos herdam o modo do pai, e marcar a raiz como
	# ALWAYS fazia jogador, famintos e partículas ignorarem a pausa. Só o HUD e o nó Pausa
	# rodam durante a pausa.
	var t_ini := Time.get_ticks_msec()     # ms desde o início do motor
	_marca_ms = t_ini
	var pausa := Pausa.new()
	pausa.alternar.connect(_alternar_pausa)
	add_child(pausa)
	Jogo.reiniciar()
	_criar_ambiente()
	_marcar("ambiente e luzes")
	praca = LevelBuilder.construir(self)
	var t_nivel := Time.get_ticks_msec()
	_marcar("praça (casas, muros, terreno)")
	add_child(Gore.new())        # membros arrancados, gotas e manchas de sangue
	_criar_marcadores_comida()
	_marcar("comida")
	_criar_famintos()
	_marcar("6 famintos (modelo)")
	_atividade = Atividade.new()
	add_child(_atividade)
	_criar_jogador()
	_marcar("jogador (modelo, espada, escudo, animação)")
	_criar_interface()
	_marcar("interface e shader tilt-shift")
	hud.modo = "titulo"
	hud.titulo = "CINZA E AÇO"
	hud.subtitulo = "Vaelmoor  ·  o inverno da fome"
	hud.narrar(INTRO)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	jogador.set_physics_process(false)
	if _medir:
		_relatar_carregamento(t_ini, t_nivel)
	_aquecer_corpos.call_deferred()


## Divide os corpos dos famintos (para o desmembramento) com o título na tela, uma malha por frame,
## em vez de durante o carregamento: o jogo aparece antes e o primeiro abate não trava.
func _aquecer_corpos() -> void:
	var gasto := 0      # só o tempo dividindo os corpos, sem contar a espera pelos frames
	for e in get_tree().get_nodes_in_group("famintos").slice(0, 1):      # a malha é a mesma para todos
		await get_tree().process_frame
		if not is_instance_valid(e):
			break
		var f := e as Faminto
		if f.corpo != null:
			var t0 := Time.get_ticks_msec()
			f.corpo.warm_up()
			gasto += Time.get_ticks_msec() - t0
	_corpos_aquecidos_ms = gasto
	if _medir:
		print("[medida] corpos dos famintos divididos depois do carregamento, com o título na tela = %d ms (em %d frames)" % [
			_corpos_aquecidos_ms, get_tree().get_nodes_in_group("famintos").size()])


func _criar_ambiente() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.045, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.36, 0.3)
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_light_color = Color(0.2, 0.17, 0.15)
	env.fog_density = 0.003
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var mundo := WorldEnvironment.new()
	mundo.environment = env
	add_child(mundo)

	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-52, 35, 0)
	sol.light_color = Color(1.0, 0.93, 0.82)
	sol.light_energy = 0.8
	sol.shadow_enabled = true
	# Uma só cascata ortogonal (o padrão são 4): a câmera é ortográfica e só mostra ~30 m. O alcance
	# cobre a distância da câmera ao personagem (40 m) mais a profundidade visível.
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sol.directional_shadow_max_distance = 62.0
	add_child(sol)


func _criar_marcadores_comida() -> void:
	if not Jogo.FOME_ATIVA:
		return      # sem fome não há por que espalhar rações pela praça
	for pos in praca["pontos_comida"]:
		var raiz := Node3D.new()
		raiz.position = Vector3(pos.x, pos.y + Terreno.altura_em(pos.x, pos.z), pos.z)   # sobre o relevo
		add_child(raiz)
		var pao := MeshInstance3D.new()
		var caixa := BoxMesh.new()
		caixa.size = Vector3(0.45, 0.18, 0.3)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.62, 0.42, 0.2)
		mat.roughness = 0.9
		caixa.material = mat
		pao.mesh = caixa
		raiz.add_child(pao)
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.8, 0.5)
		luz.light_energy = 0.4
		luz.omni_range = 2.5
		luz.position = Vector3(0, 0.6, 0)
		raiz.add_child(luz)
		_comidas.append(raiz)


func _criar_famintos() -> void:
	var pontos: Array = praca["pontos_famintos"]
	for i in pontos.size():
		var e := Faminto.new()
		e.configurar(pontos[i], i + 1)
		e.position = Vector3(pontos[i].x, Terreno.altura_em(pontos[i].x, pontos[i].z) + 0.05, pontos[i].z)
		add_child(e)


func _criar_jogador() -> void:
	jogador = Jogador.new()
	jogador.name = "Aldric"
	var inicio: Vector3 = praca["inicio"]
	jogador.position = Vector3(inicio.x, Terreno.altura_em(inicio.x, inicio.z) + 0.05, inicio.z)
	add_child(jogador)
	jogador.morreu.connect(_ao_morrer)
	# Olha para o norte, na direção do portão.




func _criar_interface() -> void:
	var camada_efeito := CanvasLayer.new()
	camada_efeito.layer = 1
	add_child(camada_efeito)
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.color = Color(1, 1, 1, 1)
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	overlay.material = mat
	camada_efeito.add_child(overlay)

	var camada_hud := CanvasLayer.new()
	camada_hud.layer = 2
	add_child(camada_hud)
	hud = HUD.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	camada_hud.add_child(hud)
	hud.texto_concluido.connect(_ao_concluir_texto)


func _ao_concluir_texto() -> void:
	# Ao terminar um texto, a próxima confirmação avança (título -> partida, fim -> reinício).
	pass


func _marcar(etapa: String) -> void:
	var agora := Time.get_ticks_msec()
	_marcas[etapa] = agora - _marca_ms
	_marca_ms = agora


## Imprime no console (no navegador: console do DevTools) quanto levou para montar a cena.
func _relatar_carregamento(t_ini: int, t_nivel: int) -> void:
	var agora := Time.get_ticks_msec()
	var t: Terreno = praca["terreno"]
	print("[medida] motor_e_pck_ate_a_cena_ms=%d  montar_cena_ms=%d  (praca=%d, terreno=%d)" % [
		t_ini, agora - t_ini, t_nivel - t_ini, t.tempo_construcao_ms])
	for etapa in _marcas:
		print("[medida]   cena etapa %s = %d ms" % [etapa, _marcas[etapa]])
	for nome in t.fases:
		print("[medida]   terreno fase %s = %d ms" % [nome, t.fases[nome]])


func _process(delta: float) -> void:
	_tempo += delta
	if _medir:
		_quadros += 1
		if _quadros == 90:
			var chamadas := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			var primitivas := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			var t: Terreno = praca["terreno"]
			print("[medida] por_frame chamadas_de_desenho=%d triangulos=%d famintos_dormindo=%d tufos_desenhados=%d de %d" % [
				chamadas, primitivas, _atividade.dormindo_agora, t.tufos_visiveis(), t.tufos])
			print("[medida] fim")
	if Input.is_action_just_pressed("confirmar"):
		_ao_confirmar()

	if _em_jogo and not get_tree().paused:
		_atualizar_jogo(delta)
	_atualizar_luzes()
	_atualizar_detalhe(delta)


func _ao_confirmar() -> void:
	match hud.modo:
		"titulo":
			if hud.esta_narrando():
				hud.confirmar()
			else:
				_iniciar_partida()
		"jogo":
			if hud.esta_narrando():
				hud.confirmar()
		"morte", "fim":
			if hud.esta_narrando():
				hud.confirmar()
			else:
				get_tree().reload_current_scene()
		"pausa":
			pass


func _iniciar_partida() -> void:
	hud.modo = "jogo"
	_em_jogo = true
	jogador.set_physics_process(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.narrar(CHEGADA)
	hud.aviso("Derrube os famintos para abrir o portão do norte", 5.0)


func _alternar_pausa() -> void:
	if hud.modo == "jogo":
		hud.modo = "pausa"
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif hud.modo == "pausa":
		hud.modo = "jogo"
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _atualizar_jogo(delta: float) -> void:
	var vivos := get_tree().get_nodes_in_group("famintos")
	Jogo.famintos_restantes = vivos.size()

	# Coleta de rações ao passar por cima (só com a fome ligada)
	for i in range(_comidas.size() - 1, -1, -1):
		var marcador: Node3D = _comidas[i]
		if jogador.global_position.distance_to(marcador.global_position) < 1.4:
			Jogo.racoes += 1
			hud.aviso("Você encontra uma ração de pão duro.", 2.5)
			marcador.queue_free()
			_comidas.remove_at(i)

	if Jogo.FOME_ATIVA and Input.is_action_just_pressed("comer"):
		if Jogo.racoes > 0 and Jogo.fome < Jogo.FOME_MAX:
			Jogo.racoes -= 1
			Jogo.fome = min(Jogo.FOME_MAX, Jogo.fome + Jogo.FOME_POR_RACAO)
			hud.aviso("Você mastiga o pão duro. A fome recua um pouco.", 2.5)
		elif Jogo.racoes <= 0:
			hud.aviso("Você não tem rações.", 1.8)
		else:
			hud.aviso("Você não está com fome.", 1.8)

	if vivos.is_empty() and not _portao_aberto:
		_abrir_portao()

	if _portao_aberto and jogador.global_position.distance_to(praca["saida"]) < 3.0:
		_terminar_capitulo()


func _abrir_portao() -> void:
	_portao_aberto = true
	var portao: Node3D = praca["portao"]
	for c in portao.find_children("*", "CollisionShape3D", false, false):
		(c as CollisionShape3D).disabled = true
	var tween := create_tween()
	tween.tween_property(portao, "position:y", portao.position.y + 4.6, 1.8).set_trans(Tween.TRANS_SINE)
	hud.aviso("O portão do norte range e começa a se abrir", 4.0)
	Jogo.abalar(0.8)


func _terminar_capitulo() -> void:
	_em_jogo = false
	hud.modo = "fim"
	hud.titulo = "FIM DO CAPÍTULO I"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	jogador.set_physics_process(false)
	hud.narrar(FINAL)


func _ao_morrer() -> void:
	_em_jogo = false
	hud.modo = "morte"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _atualizar_luzes() -> void:
	# As luzes vêm prontas do LevelBuilder: procurar "LuzBraseiro" na árvore inteira (400+ nós) a cada
	# frame era trabalho de graça, e no navegador o GDScript é lento.
	for l: OmniLight3D in praca["braseiros"]:
		l.light_energy = 1.4 + sin(_tempo * 9.0 + l.position.x) * 0.25 + randf_range(-0.12, 0.12)


## Nível de detalhe da grama pela distância ao jogador. Só refaz as contas se ele andou mais de
## 2 m desde a última vez, e no máximo 4 vezes por segundo.
func _atualizar_detalhe(delta: float) -> void:
	_relogio_lod += delta
	if _relogio_lod < 0.25 or jogador == null:
		return
	_relogio_lod = 0.0
	var pos := jogador.global_position
	if pos.distance_to(_centro_lod) < 2.0:
		return
	_centro_lod = pos
	(praca["terreno"] as Terreno).atualizar_lod(pos)

