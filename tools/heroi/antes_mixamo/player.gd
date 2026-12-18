class_name Jogador
extends CharacterBody3D
## Cavaleiro-escudeiro Aldric. Espada na mão direita, escudo na esquerda.
## Golpes: LMB (combo de 3), Q (golpe pesado), E (empurrão de escudo),
## Espaço (rolamento), segurar botão direito (bloqueio).

signal morreu
signal sofreu_dano(quantidade: float)

const CLIPS := "combate/"
const MODELO := "res://assets/characters/hero.glb"
const ESPADA := "res://assets/weapons/espada.glb"
const ESCUDO := "res://assets/weapons/escudo.glb"
const COMBATE := "res://assets/animations/combate_clips.res"
## Ajuste se o modelo aparecer virado de costas (0 ou PI).
const OFFSET_MODELO := 0.0

const VIDA_MAX := 100.0
const RESISTENCIA_MAX := 100.0
const VEL_ANDAR := 2.6
const VEL_CORRER := 5.4
const VEL_BLOQUEIO := 1.4
const GRAVIDADE := 24.0

var vida := VIDA_MAX
var resistencia := RESISTENCIA_MAX
var estado := "livre"            # livre | ataque | pesado | empurrao | rolar | atordoado | morto
var bloqueando := false
var direcao_olhar := 0.0          # yaw do personagem (sem OFFSET_MODELO)
var tempo_estado := 0.0
var duracao_estado := 0.0
var tempo_desde_dano := 99.0
var _combo := 0
var _tempo_fim_combo := 0.0
var _buffer_golpe := false
var _ja_acertou := {}
var _cooldown_empurrao := 0.0
var _invulneravel := 0.0
var _passo := 0.0
var _vel_rolar := Vector3.ZERO

## Cores do camponês (pele, cabelo, roupa...). Vazio = sorteia ao montar o modelo. Para um herdeiro,
## preencha antes de entrar na cena: jogador.aparencia = Aparencia.herdar(anterior)
var aparencia: Dictionary = {}
## Armadura vestida: item de Armadura.ITENS -> malhas penduradas no esqueleto. Começa vazia: o
## camponês entra no castelo só com a roupa do corpo e vai vestindo o que acha (PecaArmadura).
var armadura: Dictionary = {}
var _material_armadura: ShaderMaterial

var pivo: Node3D
var camera: Camera3D
var modelo: Node3D
var anim: AnimationPlayer
var espada_no: Node3D
var escudo_no: Node3D
var _sons: Dictionary = {}
var _audio: AudioStreamPlayer3D

const COMBO := ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C"]


func _ready() -> void:
	add_to_group("jogador")
	collision_layer = 2          # camada 2: jogador
	collision_mask = 1 | 4       # colide com o mundo (1) e com os famintos (4): ninguém entra em ninguém
	_montar_colisao()
	_montar_camera()
	direcao_olhar = PI
	floor_snap_length = 0.5       # cola no chão ao descer as encostas do relevo
	_montar_modelo()
	_carregar_sons()


func _montar_colisao() -> void:
	var col := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.35
	capsula.height = 1.8
	col.shape = capsula
	col.position = Vector3(0, 0.9, 0)
	add_child(col)


## Câmera isométrica: projeção ortográfica, giro de 45° e inclinação de 35,264°
## (a isométrica verdadeira: os três eixos do mundo se encurtam por igual na tela).
## Fica a sudeste do personagem, então "para cima" na tela aponta para noroeste.
const CAMERA_YAW := deg_to_rad(45.0)
const CAMERA_INCLINACAO := deg_to_rad(35.264)
const CAMERA_TAMANHO := 15.0       # altura visível do mundo, em metros (ortográfica)
const CAMERA_DISTANCIA := 40.0     # só afasta a câmera para não cortar nada; não muda o tamanho
var zoom := 1.0
var _zoom_atual := 1.0
var _oclusores: Dictionary = {}        # raiz do objeto -> transparência atual (0 a 1)
var _oclusores_alvo: Dictionary = {}   # raízes que estão na frente do personagem agora


func _montar_camera() -> void:
	# O pivô guarda só o giro da câmera: o movimento em WASD é relativo à tela.
	pivo = Node3D.new()
	pivo.name = "PivoCamera"
	pivo.rotation.y = CAMERA_YAW
	add_child(pivo)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAMERA_TAMANHO
	camera.near = 0.1
	camera.far = 120.0
	camera.current = true
	camera.top_level = true    # não herda a posição do corpo: segue com suavização
	add_child(camera)
	camera.rotation = Vector3(-CAMERA_INCLINACAO, CAMERA_YAW, 0)
	camera.global_position = _alvo_camera()


func _alvo_camera() -> Vector3:
	var ponto := global_position + Vector3(0, 1.0, 0)
	return ponto + camera.global_transform.basis.z * CAMERA_DISTANCIA


func _process(delta: float) -> void:
	if camera:
		camera.global_position = camera.global_position.lerp(_alvo_camera(), clamp(delta * 6.0, 0.0, 1.0))
		_zoom_atual = lerpf(_zoom_atual, zoom, clamp(delta * 8.0, 0.0, 1.0))
		# O soco de zoom dos golpes (Jogo.zoom_impacto) entra por cima do zoom da roda do mouse.
		camera.size = CAMERA_TAMANHO * _zoom_atual * (1.0 - Jogo.zoom_impacto)
	_esmaecer_oclusores(delta)
	if anim and _esqueleto:
		_desfazer_torcao()
		anim.advance(delta)
		_torcao = lerpf(_torcao, _torcao_alvo, 1.0 - exp(-TORCAO_VELOCIDADE * delta))
		if absf(_torcao) > 0.001:
			_aplicar_torcao(_torcao)


## Paredes e casas entre a câmera e o personagem: três raios (centro, esquerda, direita)
## do personagem até a câmera. O que for atingido fica translúcido, para ele nunca sumir atrás.
func _detectar_oclusores() -> void:
	_oclusores_alvo.clear()
	if camera == null:
		return
	var espaco := get_world_3d().direct_space_state
	var base := camera.global_transform.basis
	var centro := global_position + Vector3(0, 1.0, 0)
	for deslocamento in [Vector3.ZERO, base.x * 0.55, -base.x * 0.55]:
		var alvo: Vector3 = centro + deslocamento
		var origem: Vector3 = alvo + base.z * 30.0
		var excluir: Array[RID] = [get_rid()]
		for i in 4:
			var consulta := PhysicsRayQueryParameters3D.create(origem, alvo, 1, excluir)
			var resultado := espaco.intersect_ray(consulta)
			if resultado.is_empty():
				break
			excluir.append(resultado.rid)
			var corpo := resultado.collider as Node3D
			if corpo == null or corpo.name == "Chao":
				continue
			# Peças do cenário que foram fundidas numa malha só (LevelBuilder.Grupo) apontam para ela.
			if corpo.has_meta("visual"):
				_oclusores_alvo[corpo.get_meta("visual")] = true
				continue
			var pai := corpo.get_parent()
			_oclusores_alvo[pai if pai != null and pai.name == "Casa" else corpo] = true


func _esmaecer_oclusores(delta: float) -> void:
	for raiz in _oclusores_alvo:
		if not _oclusores.has(raiz):
			_oclusores[raiz] = 0.0
	for raiz in _oclusores.keys():
		if not is_instance_valid(raiz):
			_oclusores.erase(raiz)
			continue
		var alvo := 0.82 if _oclusores_alvo.has(raiz) else 0.0
		var valor := move_toward(_oclusores[raiz], alvo, delta * 4.0)
		_oclusores[raiz] = valor
		if raiz is MeshInstance3D:
			_aplicar_fade(raiz as MeshInstance3D, valor)
		for malha in (raiz as Node).find_children("*", "MeshInstance3D", true, false):
			_aplicar_fade(malha as MeshInstance3D, valor)
		if valor <= 0.0 and alvo <= 0.0:
			_oclusores.erase(raiz)


## GeometryInstance3D.transparency não é desenhado no renderizador Compatibility, então o
## esmaecimento usa uma cópia do material com alfa (uma por malha, feita só na primeira vez).
func _aplicar_fade(malha: MeshInstance3D, valor: float) -> void:
	if malha.mesh == null:
		return
	var superficies := malha.mesh.get_surface_count()
	# O que a peça usava ANTES do esmaecimento. Devolver `null` só servia na praça, onde o material
	# mora na malha; os assets do castelo o põem na superfície (BibliotecaProc.instanciar), e
	# limpar a superfície os deixava sem material nenhum para sempre — a árvore em que Aldric
	# encostava uma vez ficava branca.
	if not malha.has_meta("materiais_base"):
		var base_s: Array = []
		for s in superficies:
			base_s.append(malha.get_surface_override_material(s))
		malha.set_meta("materiais_base", base_s)
	if valor <= 0.001:
		var originais: Array = malha.get_meta("materiais_base")
		for s in superficies:
			malha.set_surface_override_material(s, originais[s])
		return
	# Uma cópia com alfa por superfície (a malha fundida de uma casa tem granito, madeira e telha).
	var copias: Array = []
	if malha.has_meta("materiais_fade"):
		copias = malha.get_meta("materiais_fade")
	if copias.is_empty():
		for s in superficies:
			var base := malha.get_active_material(s) as StandardMaterial3D
			var copia: StandardMaterial3D = null
			if base != null:
				copia = base.duplicate() as StandardMaterial3D
				copia.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			copias.append(copia)
		malha.set_meta("materiais_fade", copias)
	for s in superficies:
		var copia := copias[s] as StandardMaterial3D
		if copia == null:
			continue
		var cor := copia.albedo_color
		cor.a = 1.0 - valor
		copia.albedo_color = cor
		malha.set_surface_override_material(s, copia)


## Yaw (mesma convenção de direcao_olhar) do personagem até o ponto do chão sob o cursor.
func _yaw_mira() -> float:
	var viewport := get_viewport()
	if viewport == null or camera == null:
		return direcao_olhar
	var mouse := viewport.get_mouse_position()
	var origem := camera.project_ray_origin(mouse)
	var normal := camera.project_ray_normal(mouse)
	var plano := Plane(Vector3.UP, global_position.y + 1.0)
	var ponto = plano.intersects_ray(origem, normal)
	if ponto == null:
		return direcao_olhar
	var para: Vector3 = ponto - global_position
	para.y = 0
	if para.length() < 0.2:
		return direcao_olhar
	return atan2(para.x, para.z)


func _montar_modelo() -> void:
	modelo = load(MODELO).instantiate()
	modelo.name = "Modelo"
	modelo.rotation.y = direcao_olhar + OFFSET_MODELO
	add_child(modelo)
	if aparencia.is_empty():
		aparencia = Aparencia.sortear()
	Aparencia.aplicar(modelo, aparencia)
	var players := modelo.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("hero.glb sem AnimationPlayer")
		return
	anim = players[0]
	var biblioteca := load(COMBATE) as AnimationLibrary
	_montar_escudo_andar(biblioteca)
	if anim.has_animation_library("combate"):
		anim.remove_animation_library("combate")
	anim.add_animation_library("combate", biblioteca)
	# A animação é avançada à mão em _process: a torção da cintura precisa ser aplicada
	# depois dela, e o AnimationPlayer automático rodaria depois do nosso código.
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	var esqueleto := modelo.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_esqueleto = esqueleto
	_prender_no_osso(esqueleto, ["hand_r"], ESPADA, "EspadaOsso", EMPUNHADURA_ESPADA)
	_prender_no_osso(esqueleto, ["hand_l"], ESCUDO, "EscudoOsso", EMPUNHADURA_ESCUDO)


# --- Pernas independentes do tronco (andar com o escudo erguido) ---------------------------
## Torção máxima da cintura (rad) e velocidade de suavização. A coluna gira de volta na mesma
## quantidade, dividida entre as três vértebras, para peito, escudo e espada ficarem na mira.
const TORCAO_MAX := 1.6
const TORCAO_VELOCIDADE := 14.0
const PARTILHA_COLUNA := {"spine_01": 0.3, "spine_02": 0.35, "spine_03": 0.35}
var _esqueleto: Skeleton3D
var _torcao := 0.0
var _torcao_alvo := 0.0
var _torcao_aplicada: Dictionary = {}   # osso -> Quaternion aplicado neste frame
var _andando_atras := false


static func _osso_inferior(nome: String) -> bool:
	return nome == "pelvis" or nome == "root" or nome.begins_with("thigh") or nome.begins_with("calf") \
		or nome.begins_with("foot") or nome.begins_with("ball")


## "Escudo_Andar": pernas e quadril do Walk_Loop + todo o resto do corpo da guarda
## (Idle_Shield_Loop). O ciclo da guarda (2,5 s) é comprimido ao do passo (1,33 s) para que
## o laço não dê salto. Gerada uma vez e guardada na biblioteca compartilhada.
static func _montar_escudo_andar(biblioteca: AnimationLibrary) -> void:
	if biblioteca.has_animation("Escudo_Andar"):
		return
	var andar := biblioteca.get_animation("Walk_Loop")
	var guarda := biblioteca.get_animation("Idle_Shield_Loop")
	var combinada := andar.duplicate(true) as Animation
	for i in range(combinada.get_track_count() - 1, -1, -1):
		if not _osso_inferior(String(combinada.track_get_path(i)).get_slice(":", 1)):
			combinada.remove_track(i)
	var escala := andar.length / guarda.length
	for i in guarda.get_track_count():
		if _osso_inferior(String(guarda.track_get_path(i)).get_slice(":", 1)):
			continue
		var nova := combinada.get_track_count()
		guarda.copy_track(i, combinada)
		for k in combinada.track_get_key_count(nova):
			combinada.track_set_key_time(nova, k, combinada.track_get_key_time(nova, k) * escala)
	combinada.length = andar.length
	combinada.loop_mode = Animation.LOOP_LINEAR
	biblioteca.add_animation("Escudo_Andar", combinada)


func _girar_osso(nome: String, cima: Vector3, angulo: float) -> void:
	var osso := _esqueleto.find_bone(nome)
	if osso < 0:
		return
	var pai := _esqueleto.get_bone_parent(osso)
	var eixo := cima if pai < 0 else (_esqueleto.get_bone_global_pose(pai).basis.inverse() * cima).normalized()
	var giro := Quaternion(eixo, angulo)
	_esqueleto.set_bone_pose_rotation(osso, giro * _esqueleto.get_bone_pose_rotation(osso))
	_torcao_aplicada[osso] = giro


func _aplicar_torcao(angulo: float) -> void:
	var cima := (_esqueleto.global_basis.inverse() * Vector3.UP).normalized()
	_girar_osso("pelvis", cima, angulo)
	for osso in PARTILHA_COLUNA:
		_girar_osso(osso, cima, -angulo * PARTILHA_COLUNA[osso])


func _desfazer_torcao() -> void:
	for osso in _torcao_aplicada:
		var giro: Quaternion = _torcao_aplicada[osso]
		_esqueleto.set_bone_pose_rotation(osso, giro.inverse() * _esqueleto.get_bone_pose_rotation(osso))
	_torcao_aplicada.clear()


## Empunhaduras no espaço do osso da mão (medido com tools/inspect_hand.gd):
## +Y = direção dos dedos, +Z = do mindinho para o indicador,
## palma em -X na mão direita e em +X na esquerda.
##
## Espada (no GLB: lâmina em -Z, largura em X, espessura em Y, origem no meio do cabo):
## o cabo atravessa a palma, a lâmina sai pelo lado do indicador (+Z) e o fio
## aponta para os nós dos dedos (+Y).
const EMPUNHADURA_ESPADA := Transform3D(
	Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)),
	Vector3(-0.025, 0.085, -0.05))
## Escudo preso por correias no antebraço (no GLB: face em +Z, tábua com 4 cm de espessura):
## a face aponta para o dorso da mão esquerda (-X), o centro fica no meio do antebraço
## (-Y, rumo ao cotovelo) e a tábua encosta no braço. De braço solto o escudo pende ao lado
## do corpo; na pose de guarda (Idle_Shield_Loop) ele cobre a frente.
const EMPUNHADURA_ESCUDO := Transform3D(
	Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)),
	Vector3(-0.09, -0.12, 0.0))


func _prender_no_osso(esqueleto: Skeleton3D, candidatos: Array, arquivo: String, nome: String, empunhadura: Transform3D) -> Node3D:
	var osso := ""
	for c in candidatos:
		if esqueleto.find_bone(c) >= 0:
			osso = c
			break
	if osso == "":
		push_warning("Osso de mão não encontrado para " + nome)
		return null
	var apoio := BoneAttachment3D.new()
	apoio.name = nome
	apoio.bone_name = osso
	esqueleto.add_child(apoio)
	var item: Node3D = load(arquivo).instantiate()
	item.transform = empunhadura
	apoio.add_child(item)
	if nome == "EspadaOsso":
		espada_no = apoio
	else:
		escudo_no = apoio
	return apoio


## Veste um item de armadura (peça achada no chão). Devolve false se já veste um igual.
func vestir(item: String) -> bool:
	if armadura.has(item) or _esqueleto == null or not Armadura.ITENS.has(item):
		return false
	if _material_armadura == null:
		_material_armadura = Armadura.criar_material()
	armadura[item] = Armadura.vestir(_esqueleto, item, _material_armadura)
	tocar_som("metal_hit", -4)
	return true


func tirar(item: String) -> void:
	if armadura.has(item):
		Armadura.tirar(armadura[item])
		armadura.erase(item)


## Fração do dano que a armadura vestida segura (0 a Armadura.DEFESA_MAX).
func defesa_armadura() -> float:
	return Armadura.defesa(armadura.keys())


func _carregar_sons() -> void:
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 6.0
	add_child(_audio)
	for nome in ["sword_cut", "metal_hit", "flesh", "soft_hit", "wood_hit", "step_a", "step_b", "death", "whoosh", "wall_hit"]:
		_sons[nome] = load("res://assets/audio/%s.ogg" % nome)


func tocar_som(nome: String, volume_db := 0.0) -> void:
	if _sons.has(nome):
		_audio.stream = _sons[nome]
		_audio.volume_db = volume_db
		_audio.play()


func _unhandled_input(evento: InputEvent) -> void:
	# Roda do mouse aproxima/afasta a câmera de cima.
	if evento is InputEventMouseButton and evento.pressed:
		if evento.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clamp(zoom - 0.08, 0.6, 1.5)
		elif evento.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clamp(zoom + 0.08, 0.6, 1.5)


func _physics_process(delta: float) -> void:
	tempo_desde_dano += delta
	_cooldown_empurrao = max(0.0, _cooldown_empurrao - delta)
	_invulneravel = max(0.0, _invulneravel - delta)
	tempo_estado += delta
	_detectar_oclusores()
	if estado == "morto":
		velocity.x = move_toward(velocity.x, 0, 20 * delta)
		velocity.z = move_toward(velocity.z, 0, 20 * delta)
		_gravidade(delta)
		move_and_slide()
		return

	bloqueando = Input.is_action_pressed("bloquear") and estado in ["livre", "atordoado"]
	var entrada := Input.get_vector("andar_esq", "andar_dir", "andar_frente", "andar_tras")
	var dir := Vector3(entrada.x, 0, entrada.y).rotated(Vector3.UP, pivo.rotation.y)

	match estado:
		"livre":
			_estado_livre(delta, dir)
		"ataque", "pesado":
			_estado_golpe(delta)
		"empurrao":
			_estado_empurrao(delta)
		"rolar":
			_estado_rolar(delta)
		"atordoado":
			velocity.x = move_toward(velocity.x, 0, 14 * delta)
			velocity.z = move_toward(velocity.z, 0, 14 * delta)
			if tempo_estado >= duracao_estado:
				_mudar("livre")

	_gravidade(delta)
	move_and_slide()
	_regenerar(delta)
	_atualizar_fome(delta)
	_atualizar_animacao_base()


func _gravidade(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVIDADE * delta
	else:
		velocity.y = 0.0


func _mudar(novo: String, duracao := 0.0) -> void:
	estado = novo
	tempo_estado = 0.0
	duracao_estado = duracao
	if novo == "ataque" or novo == "pesado" or novo == "empurrao":
		_ja_acertou.clear()


func _estado_livre(delta: float, dir: Vector3) -> void:
	var alvo := Vector3.ZERO
	var vel := VEL_ANDAR
	var correr := Input.is_action_pressed("correr") and resistencia > 0.0 and not bloqueando
	if bloqueando:
		vel = VEL_BLOQUEIO
	elif correr and dir.length() > 0.1:
		vel = VEL_CORRER
		resistencia = max(0.0, resistencia - 18.0 * delta)
	alvo = dir * vel
	velocity.x = move_toward(velocity.x, alvo.x, 22.0 * delta)
	velocity.z = move_toward(velocity.z, alvo.z, 22.0 * delta)

	# Orientação: bloqueando, encara o cursor; andando, olha para onde vai.
	if bloqueando:
		_virar_para(_yaw_mira(), delta * 14.0)
	elif dir.length() > 0.1:
		_virar_para(atan2(dir.x, dir.z), delta * 12.0)

	# Golpes e empurrão saem na direção do cursor.
	if Input.is_action_just_pressed("golpe"):
		_virar_para(_yaw_mira(), 1.0)
		# Dentro da janela do combo, avança para o próximo golpe; fora dela, recomeça.
		_combo = (_combo + 1) % COMBO.size() if _tempo_fim_combo > 0.0 else 0
		_iniciar_golpe(COMBO[_combo], 0.22, 0.6, 0.36, false)
		return
	if Input.is_action_just_pressed("golpe_pesado") and resistencia >= 30.0:
		_virar_para(_yaw_mira(), 1.0)
		resistencia -= 30.0
		_iniciar_golpe("Sword_Heavy_Combo", 0.42, 0.7, 0.45, true)
		return
	if Input.is_action_just_pressed("empurrao") and _cooldown_empurrao <= 0.0 and resistencia >= 20.0:
		_virar_para(_yaw_mira(), 1.0)
		resistencia -= 20.0
		_cooldown_empurrao = 0.9
		_mudar("empurrao", 0.5)
		tocar_som("whoosh", -4)
		return
	if Input.is_action_just_pressed("rolar") and resistencia >= 22.0 and not bloqueando:
		resistencia -= 22.0
		var sentido := dir if dir.length() > 0.1 else -_direcao_frente()
		_vel_rolar = sentido.normalized() * 7.2
		_invulneravel = 0.5
		_mudar("rolar", 0.6)
		_virar_para(atan2(sentido.x, sentido.z), 1.0)
		return
	# Rolamento de volta com o botão de bloqueio ativo não é permitido.
	tempo_fim_combo_tick(delta)


func tempo_fim_combo_tick(delta: float) -> void:
	_tempo_fim_combo = max(0.0, _tempo_fim_combo - delta)


func _iniciar_golpe(clip: String, inicio: float, fim: float, _pico: float, pesado: bool) -> void:
	_mudar("pesado" if pesado else "ataque", 0.0)
	_tocar(clip, 0.08)
	var comprimento := anim.get_animation(CLIPS + clip).length if anim.has_animation(CLIPS + clip) else 1.0
	duracao_estado = comprimento
	_janela_inicio = inicio * comprimento
	_janela_fim = fim * comprimento
	_janela_pesado = pesado
	_tempo_fim_combo = comprimento + 0.5
	resistencia = max(0.0, resistencia - (0.0 if pesado else 8.0))
	tocar_som("whoosh", -6)


var _janela_inicio := 0.2
var _janela_fim := 0.5
var _janela_pesado := false


func _estado_golpe(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 12 * delta)
	velocity.z = move_toward(velocity.z, 0, 12 * delta)
	if tempo_estado >= _janela_inicio and tempo_estado <= _janela_fim:
		_golpear(_janela_pesado)
	if Input.is_action_just_pressed("golpe"):
		_buffer_golpe = true
	if tempo_estado >= duracao_estado * 0.85:
		if _buffer_golpe and estado == "ataque" and _combo < COMBO.size() - 1:
			_buffer_golpe = false
			_combo += 1
			_iniciar_golpe(COMBO[_combo], 0.22, 0.6, 0.36, false)
		else:
			_buffer_golpe = false
			_mudar("livre")
	elif tempo_estado >= duracao_estado:
		_mudar("livre")


func _golpear(pesado: bool) -> void:
	var alcance := 2.4 if pesado else 2.1
	var arco := cos(deg_to_rad(70.0 if pesado else 85.0))
	var frente := _direcao_frente()
	for alvo in get_tree().get_nodes_in_group("famintos"):
		if not is_instance_valid(alvo) or alvo.morto or _ja_acertou.has(alvo):
			continue
		var para: Vector3 = alvo.global_position - global_position
		para.y = 0
		var d := para.length()
		if d > alcance or d < 0.01:
			continue
		if frente.dot(para.normalized()) < arco:
			continue
		_ja_acertou[alvo] = true
		var dano := Jogo.DANO_GOLPE_PESADO if pesado else Jogo.DANO_GOLPE
		alvo.receber_golpe(dano, global_position, pesado, para.normalized())
		var ponto: Vector3 = alvo.global_position + Vector3(0, 1.1, 0) - para.normalized() * 0.3
		Jogo.sangue(ponto, -frente + Vector3(0, 0.3, 0), 22 if pesado else 14)
		tocar_som("flesh" if randf() < 0.6 else "metal_hit", -2)
		Jogo.hitstop(0.12 if pesado else 0.07)
		Jogo.abalar(0.6 if pesado else 0.3)
		Jogo.dar_zoom(Jogo.ZOOM_GOLPE_PESADO if pesado else Jogo.ZOOM_GOLPE)


func _estado_empurrao(delta: float) -> void:
	var frente := _direcao_frente()
	velocity.x = move_toward(velocity.x, frente.x * 4.8, 40 * delta)
	velocity.z = move_toward(velocity.z, frente.z * 4.8, 40 * delta)
	if tempo_estado < 0.12:
		_tocar("Shield_Dash", 0.05)
	elif tempo_estado < 0.25:
		_tocar("Shield_OneShot", 0.05)
	for alvo in get_tree().get_nodes_in_group("famintos"):
		if not is_instance_valid(alvo) or alvo.morto or _ja_acertou.has(alvo):
			continue
		var para: Vector3 = alvo.global_position - global_position
		para.y = 0
		if para.length() < 1.9 and frente.dot(para.normalized()) > 0.4:
			_ja_acertou[alvo] = true
			alvo.receber_golpe(6.0, global_position, true, para.normalized(), 1.2)
			Jogo.hitstop(0.08)
			Jogo.abalar(0.4)
			Jogo.dar_zoom(Jogo.ZOOM_GOLPE)
			tocar_som("wood_hit", -3)
	if tempo_estado >= duracao_estado:
		_mudar("livre")


func _estado_rolar(delta: float) -> void:
	velocity.x = _vel_rolar.x
	velocity.z = _vel_rolar.z
	if tempo_estado >= duracao_estado:
		_mudar("livre")


func _direcao_frente() -> Vector3:
	return Vector3(sin(direcao_olhar), 0, cos(direcao_olhar))


func _virar_para(yaw: float, velocidade: float) -> void:
	direcao_olhar = lerp_angle(direcao_olhar, yaw, clamp(velocidade, 0.0, 1.0))
	if modelo:
		modelo.rotation.y = direcao_olhar + OFFSET_MODELO


## Recebe dano de um faminto (ou armadilha). Bloqueio: o escudo absorve a maior parte,
## mas gasta resistência. Resistência zerada quebra a guarda e atordoa.
func receber_dano(dano: float, origem: Vector3, atordoar := 0.35) -> void:
	if estado == "morto" or _invulneravel > 0.0:
		return
	dano *= 1.0 - defesa_armadura()
	var frente := _direcao_frente()
	var de_frente := (origem - global_position)
	de_frente.y = 0
	var bloqueado := bloqueando and de_frente.length() > 0.01 and frente.dot(de_frente.normalized()) > 0.25
	tempo_desde_dano = 0.0
	if bloqueado:
		var passa := dano * Jogo.RESISTENCIA_BLOQUEIO
		resistencia -= dano * Jogo.CUSTO_BLOQUEIO
		vida -= passa
		Jogo.sangue(global_position + Vector3(0, 1.2, 0) + frente * 0.4, frente, 6)
		tocar_som("metal_hit", 0)
		Jogo.abalar(0.25)
		if resistencia <= 0.0:
			resistencia = 0.0
			_mudar("atordoado", 1.1)
			tocar_som("wall_hit", 0)
	else:
		vida -= dano
		Jogo.sangue(global_position + Vector3(0, 1.2, 0), -frente, 16)
		tocar_som("flesh", 2)
		Jogo.abalar(0.6)
		Jogo.hitstop(0.09)
		if estado != "empurrao" and estado != "rolar":
			_mudar("atordoado", atordoar)
			_tocar("Hit_Chest", 0.05)
	sofreu_dano.emit(dano)
	if vida <= 0.0:
		vida = 0.0
		_morrer()


func _morrer() -> void:
	if estado == "morto":
		return
	_mudar("morto")
	_tocar("Death01", 0.1)
	tocar_som("death", 0)
	morreu.emit()


func _regenerar(delta: float) -> void:
	var recuperacao := 6.0 if bloqueando else 15.0
	if Input.is_action_pressed("correr") and velocity.length() > 3.0:
		recuperacao = 0.0
	resistencia = min(RESISTENCIA_MAX, resistencia + recuperacao * delta)
	# Cura lenta só quando bem alimentado e sem apanhar há um tempo.
	if (not Jogo.FOME_ATIVA or Jogo.fome > 55.0) and tempo_desde_dano > 5.0 and vida < VIDA_MAX and estado != "morto":
		vida = min(VIDA_MAX, vida + 1.2 * delta)


func _atualizar_fome(delta: float) -> void:
	if not Jogo.FOME_ATIVA:
		return
	Jogo.fome = max(0.0, Jogo.fome - Jogo.FOME_QUEDA_POR_SEG * delta)
	if Jogo.fome <= 0.0 and estado != "morto":
		vida -= Jogo.DANO_POR_FOME_ZERADA * delta
		if vida <= 0.0:
			vida = 0.0
			_morrer()


## Animação de base: parado/andando/correndo, escudo erguido ao bloquear.
func _atualizar_animacao_base() -> void:
	if anim == null or estado == "morto":
		return
	var planar := Vector2(velocity.x, velocity.z).length()
	_torcao_alvo = 0.0
	match estado:
		"livre":
			if bloqueando and planar > 0.15:
				# Escudo erguido e andando: o tronco continua na mira e as pernas andam na direção
				# do movimento (de lado ou de costas), como ao mirar no hard boyled.
				var diferenca := angle_difference(direcao_olhar, atan2(velocity.x, velocity.z))
				_andando_atras = cos(diferenca) < (-0.15 if _andando_atras else -0.35)
				if _andando_atras:
					diferenca = wrapf(diferenca - PI, -PI, PI)
				_torcao_alvo = clampf(diferenca, -TORCAO_MAX, TORCAO_MAX)
				_tocar("Escudo_Andar", 0.15)
				anim.speed_scale = clampf(planar / 1.4, 0.5, 1.5) * (-1.0 if _andando_atras else 1.0)
				_tocar_passos(0.7)
			elif bloqueando:
				_andando_atras = false
				_tocar("Idle_Shield_Loop", 0.12)
			elif planar < 0.15:
				_tocar("Idle_Loop", 0.2)
			elif planar < 3.5:
				_tocar("Walk_Loop", 0.2)
				_tocar_passos(0.52)
			else:
				_tocar("Sprint_Loop" if planar > 4.6 else "Jog_Fwd_Loop", 0.18)
				_tocar_passos(0.36)
		"atordoado":
			_tocar("Hit_Head", 0.05)


func _tocar_passos(intervalo: float) -> void:
	_passo += get_physics_process_delta_time()
	if _passo >= intervalo:
		_passo = 0.0
		tocar_som("step_a" if randf() < 0.5 else "step_b", -12)


func _tocar(clip: String, mistura: float) -> void:
	var caminho := CLIPS + clip
	if not anim.has_animation(caminho):
		return
	if anim.current_animation != caminho:
		anim.play(caminho, mistura)
		anim.speed_scale = 1.0


## Centro usado pelo HUD e pela IA para mirar.
func ponto_mira() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)
