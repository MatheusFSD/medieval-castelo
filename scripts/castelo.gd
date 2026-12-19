extends Node3D
## BLOCKOUT do castelo do rei tirano: monta CasteloMapa em caixas cinzas e deixa Aldric andar o
## mapa inteiro, do fosso ao trono. É a CENA PRINCIPAL: é ela que abre no F5 e no
## Jogar.cmd. A praça antiga (scenes/main.tscn) ficou só para os testes que ainda a carregam.
##
##   godot --path . res://scenes/castelo.tscn
##
## Teclas:  F1 alterna a câmera de cima (o castelo inteiro de uma vez)
##          F2 mostra só o setor atual e os vizinhos (o que o jogador vê de verdade)
##          F3 teleporta para o próximo setor da lista (para conferir o fim sem andar até lá)
##
## O nome do setor aparece no canto e a luz ambiente muda ao entrar em cada sala: é assim que se
## julga se cada compartimento tem clima próprio antes de existir arte.

const SHADER := "res://shaders/tilt_shift.gdshader"

var jogador: Jogador
var setores: Array = []
var _atual: Setor
var _env: Environment
var _rotulo: Label
var _dica: Label
var _camera_alta: Camera3D
var _de_cima := false
var _so_perto := false
var _destino := 0
var _ambiente_alvo := Color(0.42, 0.36, 0.3)
var _energia_alvo := 0.75
var _sol: DirectionalLight3D
var _sol_alvo := 0.9
var _hud: HUD
var _atividade: Atividade
var _setor_do_chao: Setor       # o último em que caiu sangue: quase sempre a próxima gota cai no mesmo
var _fundo_alvo := Color(0.30, 0.33, 0.37)
var _nevoa_alvo := 0.002
## Céu aberto e interior: sol forte e pouca névoa lá fora, sol fraco e ar pesado lá dentro.
const SOL_FORA := 0.95
const SOL_DENTRO := 0.32
const FUNDO_FORA := Color(0.30, 0.33, 0.37)
const FUNDO_DENTRO := Color(0.035, 0.033, 0.031)
const NEVOA_FORA := 0.0015
const NEVOA_DENTRO := 0.006


## Raio (m) da janela que se abre nas paredes em volta de Aldric (só na câmera isométrica).
const REVELAR_RAIO := 3.6

## ARQUITETURA NOVA (scripts/arquitetura/, tools/arquitetura/): salas com teto, abóbadas, portais,
## telhados e materiais PBR. false = o castelo antigo exatamente como era (blockout de 5 m).
const ARQUITETURA := true
## Câmera atrás do ombro, com o mouse. false = a isométrica de sempre.
const TERCEIRA_PESSOA := true
## Céu encoberto em terceira pessoa: tons do horizonte e do alto.
const CEU_ALTO := Color(0.24, 0.27, 0.32)
const CEU_HORIZONTE := Color(0.47, 0.49, 0.52)
const NEVOA_COR_3P := Color(0.33, 0.35, 0.38)
## CIDADELA (CasteloMapa.CIDADELA): a névoa F(d) = 1 - exp(-densidade·d) tem que deixar ler a
## arquitetura de longe. Com 0,0007: a 150 m some 10%, a 500 m 30%, a 2 km 75% — os quatro planos
## de profundidade continuam separados em vez de virar uma parede cinza.
const NEVOA_CIDADELA := 0.0007
const NEVOA_AEREA := 0.55          # o céu tinge o longe (perspectiva aérea)
const CAMERA_LONGE := 6000.0       # o plano de corte da câmera: a montanha inteira e o horizonte
## Atalhos da cidadela: começam fechados a cada corrida. true = todos abertos (teste, captura).
const ATALHOS_ABERTOS := false
## MODO EXPLORAÇÃO (validação do mapa): só o protagonista no mapa. Não cria famintos, chefes nem as
## peças de armadura de teste, e abre todos os portões de atalho. Nada disso foi apagado: com false
## volta tudo. É static var (e não const) para um teste poder religar o combate:
##     load("res://scripts/castelo.gd").modo_exploracao = false
static var modo_exploracao := true

## TESTE do sistema de armadura: a armadura completa espalhada na ponte, na frente de onde o jogador
## nasce, de baixo para cima (grevas primeiro, elmo por último). Desligue quando as peças tiverem
## lugar de verdade no castelo.
const ARMADURA_DE_TESTE := true
const ARMADURA_NA_PONTE := [
	["grevas", Vector3(-2.0, 0, -3.0)], ["coxotes", Vector3(2.0, 0, -5.0)],
	["peitoral", Vector3(-2.0, 0, -7.0)], ["bracadeiras", Vector3(2.0, 0, -9.0)],
	["ombreiras", Vector3(-2.0, 0, -11.0)], ["elmo", Vector3(2.0, 0, -13.0)],
]


func _ready() -> void:
	Jogo.reiniciar()
	_registrar_globais()
	setores = CasteloMapa.setores()
	if ARQUITETURA:
		ArquiteturaCastelo.ativar(setores)
	else:
		ArquiteturaCastelo.desativar()
	_criar_ambiente()
	# Na cidadela, a fundação de cada setor desce até a terra de verdade (não até y = -1,6)
	CasteloBlockout.base_saia = TerrenoCidadela.base_saia if CasteloMapa.CIDADELA else Callable()
	var por_nome := CasteloBlockout.construir(self, setores)
	if ARQUITETURA:
		ArquiteturaCastelo.construir(self, setores)
	# A terra vem ANTES do cenário: é ela que diz em que altura a árvore de fora pousa.
	TerrenoCastelo.construir(self, setores)
	CenarioCastelo.construir(self, por_nome)
	if CasteloMapa.CIDADELA:
		PortaoAtalho.criar_todos(self, ATALHOS_ABERTOS or modo_exploracao)
	_criar_gore()
	_criar_jogador()
	if not modo_exploracao:
		FamintosCastelo.construir(self, setores)
	_atividade = Atividade.new()
	add_child(_atividade)
	var pausa := Pausa.new()
	pausa.alternar.connect(_alternar_pausa)
	add_child(pausa)
	_criar_interface()
	_criar_camera_alta()
	_trocar_setor(Setor.em(setores, jogador.position.x, jogador.position.z, jogador.position.y))
	_atividade.atualizar()      # quem nasce fora da tela já começa dormindo
	# Divide o corpo (para o desmembramento) uma vez só, na carga: a malha é a mesma para todos.
	var um := get_tree().get_first_node_in_group("famintos") as Faminto
	if um != null:
		um.corpo.warm_up()


func _criar_gore() -> void:
	var gore := Gore.new()
	gore.altura_do_chao = _altura_do_chao
	gore.normal_do_chao = func(p: Vector3) -> Vector3:
		var h := _altura_do_chao(p)
		return Vector3(h - _altura_do_chao(p + Vector3(0.2, 0, 0)), 0.2, h - _altura_do_chao(p + Vector3(0, 0, 0.2))).normalized()
	var canto := Vector3(INF, INF, INF)
	var outro := -canto
	for s: Setor in setores:
		canto = canto.min(Vector3(s.x0(), s.faixa_y().x - 5.0, s.z0()))
		outro = outro.max(Vector3(s.x1(), s.faixa_y().y + 10.0, s.z1()))
	gore.area = AABB(canto, outro - canto)
	add_child(gore)


## O chão em que o sangue cai: o piso do setor (o mais alto abaixo do ponto) ou a terra de fora.
func _altura_do_chao(p: Vector3) -> float:
	if _setor_do_chao == null or not _setor_do_chao.contem(p.x, p.z) or _setor_do_chao.altura_em(p.x, p.z) > p.y + 1.0:
		_setor_do_chao = Setor.em(setores, p.x, p.z, p.y)
	if _setor_do_chao == null:
		return TerrenoCastelo.altura_em(p.x, p.z)
	if _setor_do_chao.logico:
		# escada helicoidal: o piso não é um plano; pergunta para a colisão
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 30.0)
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		return (r.position as Vector3).y if not r.is_empty() else _setor_do_chao.piso
	return _setor_do_chao.altura_em(p.x, p.z)


## O shader das paredes lê estas duas globais. Registradas em código: não mexe no project.godot.
func _registrar_globais() -> void:
	for nome in ["jogador_mundo", "revelar_raio"]:
		if RenderingServer.global_shader_parameter_get(nome) == null:
			RenderingServer.global_shader_parameter_add(nome,
				RenderingServer.GLOBAL_VAR_TYPE_VEC3 if nome == "jogador_mundo" else RenderingServer.GLOBAL_VAR_TYPE_FLOAT,
				Vector3.ZERO if nome == "jogador_mundo" else 0.0)
	RenderingServer.global_shader_parameter_set("revelar_raio", 0.0 if TERCEIRA_PESSOA else REVELAR_RAIO)


func _criar_ambiente() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = FUNDO_FORA
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = _ambiente_alvo
	_env.ambient_light_energy = _energia_alvo
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.20, 0.21, 0.22)
	_env.fog_density = NEVOA_FORA
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if TERCEIRA_PESSOA:
		# Em terceira pessoa se olha para cima: precisa haver céu. Encoberto, baixo e frio.
		var ceu_mat := ProceduralSkyMaterial.new()
		ceu_mat.sky_top_color = CEU_ALTO
		ceu_mat.sky_horizon_color = CEU_HORIZONTE
		ceu_mat.ground_horizon_color = CEU_HORIZONTE
		ceu_mat.ground_bottom_color = Color(0.10, 0.10, 0.11)
		ceu_mat.sky_curve = 0.12
		ceu_mat.sun_angle_max = 40.0
		var ceu := Sky.new()
		ceu.sky_material = ceu_mat
		_env.sky = ceu
		_env.background_mode = Environment.BG_SKY
		_env.fog_light_color = NEVOA_COR_3P
		_env.fog_sky_affect = 0.25
		if CasteloMapa.CIDADELA:
			_env.fog_density = NEVOA_CIDADELA
			_env.fog_aerial_perspective = NEVOA_AEREA
	var mundo := WorldEnvironment.new()
	mundo.environment = _env
	add_child(mundo)
	_sol = DirectionalLight3D.new()
	_sol.rotation_degrees = Vector3(-52, 35, 0)
	_sol.light_color = Color(1.0, 0.95, 0.86)
	_sol.light_energy = SOL_FORA
	_sol.shadow_enabled = true
	_sol.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sol.directional_shadow_max_distance = 62.0
	add_child(_sol)


func _criar_jogador() -> void:
	jogador = Jogador.new()
	jogador.name = "Aldric"
	jogador.terceira_pessoa = TERCEIRA_PESSOA
	jogador.position = CasteloMapa.inicio() + Vector3(0, 0.2, 0)
	add_child(jogador)
	if CasteloMapa.CIDADELA and jogador.camera != null:
		jogador.camera.far = CAMERA_LONGE
	jogador.morreu.connect(_ao_morrer)
	if ARMADURA_DE_TESTE and not modo_exploracao:
		for par in ARMADURA_NA_PONTE:
			var peca := PecaArmadura.criar(par[0])
			peca.position = CasteloMapa.inicio() + (par[1] as Vector3)
			add_child(peca)


func _criar_interface() -> void:
	var efeito := CanvasLayer.new()
	efeito.layer = 1
	add_child(efeito)
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.color = Color(1, 1, 1, 1)
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	overlay.material = mat
	efeito.add_child(overlay)

	var camada := CanvasLayer.new()
	camada.layer = 2
	add_child(camada)
	_hud = HUD.new()
	_hud.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.titulo_morte = "CAÍ NO CASTELO"
	camada.add_child(_hud)
	# Os rótulos do blockout ficam logo abaixo das barras de vida e stamina.
	_rotulo = Label.new()
	_rotulo.position = Vector2(24, 92)
	_rotulo.add_theme_font_size_override("font_size", 28)
	camada.add_child(_rotulo)
	_dica = Label.new()
	_dica.position = Vector2(24, 128)
	_dica.add_theme_color_override("font_color", Color(0.75, 0.7, 0.6))
	_dica.text = "F1 câmera de cima   ·   F2 só o setor atual   ·   F3 próximo setor"
	camada.add_child(_dica)


func _ao_morrer() -> void:
	_hud.modo = "morte"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _alternar_pausa() -> void:
	if _hud.modo == "jogo" or _hud.modo == "pausa":
		get_tree().paused = not get_tree().paused
		_hud.modo = "pausa" if get_tree().paused else "jogo"
		if TERCEIRA_PESSOA:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if get_tree().paused else Input.MOUSE_MODE_CAPTURED


## Câmera ortográfica bem alta: o castelo inteiro de uma vez, para ler a planta.
func _criar_camera_alta() -> void:
	_camera_alta = Camera3D.new()
	_camera_alta.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera_alta.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
	_camera_alta.far = 2400.0 if CasteloMapa.CIDADELA else 900.0
	_camera_alta.size = 720.0 if CasteloMapa.CIDADELA else 260.0
	var centro := _centro_do_mapa()
	_camera_alta.position = centro + _camera_alta.basis.z * 300.0
	add_child(_camera_alta)


func _centro_do_mapa() -> Vector3:
	var caixa := AABB(Vector3(setores[0].x, 0, setores[0].z), Vector3.ZERO)
	for s in setores:
		caixa = caixa.expand(Vector3(s.x0(), 0, s.z0()))
		caixa = caixa.expand(Vector3(s.x1(), 0, s.z1()))
	return caixa.get_center()


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey) or not evento.pressed or evento.echo:
		return
	match (evento as InputEventKey).keycode:
		KEY_F1:
			_de_cima = not _de_cima
			modo_planta(_de_cima)
			if _de_cima:
				_camera_alta.current = true
			else:
				jogador.camera.current = true
		KEY_F2:
			_so_perto = not _so_perto
			_atualizar_visibilidade()
		KEY_F3:
			_destino = (_destino + 1) % setores.size()
			var s: Setor = setores[_destino]
			jogador.position = Vector3(s.x, s.altura_em(s.x, s.z) + 0.3, s.z)
			jogador.velocity = Vector3.ZERO


## Na vista de cima a névoa e a luz da sala atrapalham: a planta precisa ser lida, não ambientada.
func modo_planta(ligado: bool) -> void:
	_env.fog_enabled = not ligado
	if ligado:
		_env.background_color = Color(0.05, 0.05, 0.05)
		_sol.light_energy = 0.9
		_env.ambient_light_color = Color(0.7, 0.68, 0.66)
		_env.ambient_light_energy = 1.1


func _process(delta: float) -> void:
	# Os PÉS de Aldric: o shader sobe para o peito sozinho e usa o nível dos pés para não abrir
	# buraco no chão à frente dele.
	RenderingServer.global_shader_parameter_set("jogador_mundo", jogador.global_position)
	Jogo.famintos_restantes = get_tree().get_node_count_in_group("famintos")
	if _hud.modo == "morte" and Input.is_action_just_pressed("confirmar"):
		get_tree().reload_current_scene()
		return
	if _de_cima:
		return
	var s := Setor.em(setores, jogador.position.x, jogador.position.z, jogador.position.y)
	if s != null and s != _atual:
		_trocar_setor(s)
	# A luz da sala entra suave: trocar de uma vez pisca a tela inteira.
	_env.ambient_light_color = _env.ambient_light_color.lerp(_ambiente_alvo, minf(delta * 2.5, 1.0))
	_env.ambient_light_energy = lerpf(_env.ambient_light_energy, _energia_alvo, minf(delta * 2.5, 1.0))
	var k := minf(delta * 2.5, 1.0)
	_sol.light_energy = lerpf(_sol.light_energy, _sol_alvo, k)
	_env.background_color = _env.background_color.lerp(_fundo_alvo, k)
	_env.fog_density = lerpf(_env.fog_density, _nevoa_alvo, k)


## Põe a luz do setor na tela sem transição (capturas e o primeiro quadro).
func aplicar_ambiente_agora() -> void:
	_env.ambient_light_color = _ambiente_alvo
	_env.ambient_light_energy = _energia_alvo
	_env.background_color = _fundo_alvo
	_env.fog_density = _nevoa_alvo
	_sol.light_energy = _sol_alvo


func _trocar_setor(s: Setor) -> void:
	if s == null:
		return
	_atual = s
	_ambiente_alvo = s.ambiente
	_energia_alvo = s.energia
	_sol_alvo = SOL_FORA if s.aberto else SOL_DENTRO
	# Um pátio no meio do castelo é a céu aberto e MESMO ASSIM não tem horizonte: o que há além da
	# muralha dele é outra muralha. Por isso o fundo não é só fora/dentro — ele escurece com o
	# quanto o lugar está enterrado, e no miolo do castelo chega ao mesmo breu das salas fechadas.
	# É o que faz a descida parecer uma descida e não uma sequência de quintais.
	var fundo := TerrenoCastelo.enterro(s)
	_fundo_alvo = FUNDO_FORA.lerp(FUNDO_DENTRO, fundo) if s.aberto else FUNDO_DENTRO
	_nevoa_alvo = lerpf(NEVOA_FORA, NEVOA_DENTRO, fundo) if s.aberto else NEVOA_DENTRO
	if CasteloMapa.CIDADELA and not s.sub:
		_nevoa_alvo = NEVOA_CIDADELA if s.aberto else lerpf(NEVOA_CIDADELA, NEVOA_DENTRO, 0.4)
	_rotulo.text = s.rotulo + ("    (" + s.nota + ")" if s.nota != "" else "")
	if _so_perto:
		_atualizar_visibilidade()


## Com F2 ligado, só o setor atual e os que encostam nele ficam visíveis: é o que o motor desenharia
## no jogo de verdade. Sem isso, o castelo inteiro aparece (bom para ler a planta, não para medir).
func _atualizar_visibilidade() -> void:
	for s in setores:
		s.raiz.visible = not _so_perto or _atual == null or _vizinho(s, _atual)


static func _vizinho(a: Setor, b: Setor) -> bool:
	if a == b:
		return true
	return a.x0() <= b.x1() + 2.0 and a.x1() >= b.x0() - 2.0 and a.z0() <= b.z1() + 2.0 and a.z1() >= b.z0() - 2.0
