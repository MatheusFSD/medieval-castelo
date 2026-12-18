class_name Jogador
extends CharacterBody3D
## Cavaleiro-escudeiro Aldric. Espada na mão direita, escudo na esquerda.
## Movimento de "Fall Guys Round 6" (e de Hotline Miami): WASD leva o corpo para qualquer lado e o mouse
## diz para onde ele olha, sempre. Dá para recuar de frente para o inimigo ou correr em volta dele.
## Golpes: LMB (combo de 3), Q (golpe pesado), E (empurrão de escudo),
## Espaço (rolamento), segurar botão direito (bloqueio).

signal morreu
signal sofreu_dano(quantidade: float)

const ESPADA := "res://assets/weapons/espada.glb"
const ESCUDO := "res://assets/weapons/escudo.glb"
## Ajuste se o modelo aparecer virado de costas (0 ou PI).
const OFFSET_MODELO := 0.0

const VIDA_MAX := 100.0
const RESISTENCIA_MAX := 100.0
const VEL_ANDAR := 3.8
const VEL_CORRER := 5.4
const VEL_BLOQUEIO := 1.4
const ACELERACAO := 60.0         # m/s²: alta de propósito, o corpo responde na hora ao teclado
const FREIO_GOLPE := 22.0        # m/s²: o embalo que sobra de um golpe ou empurrão morre mais devagar
const GIRO := 28.0               # 1/s: quão rápido ele se vira para o cursor (90% do giro em 0,08 s)
const CUSTO_CORRER := 18.0       # resistência por segundo
const FOLEGO_VOLTA := 30.0       # zerou a resistência correndo: só anda até recuperar este tanto
const GRAVIDADE := 24.0

var vida := VIDA_MAX
var resistencia := RESISTENCIA_MAX
var estado := "livre"            # livre | ataque | pesado | empurrao | rolar | atordoado | morto
var bloqueando := false
var correndo := false
var _exausto := false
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

## Golpes: clipe e janela de acerto (fração da duração do clipe), medida pela ponta da lâmina: é o
## trecho em que ela cruza a frente do corpo. A duração de cada um é a do clipe; para mudar o ritmo ou
## o recorte, mexa em CLIPES de tools/importar_mixamo.gd e rode a ferramenta.
const COMBO := [
	{"clipe": "Golpe_A", "inicio": 0.27, "fim": 0.55},      # da direita para a esquerda
	{"clipe": "Golpe_B", "inicio": 0.27, "fim": 0.55},      # volta da esquerda, subindo
	{"clipe": "Golpe_C", "inicio": 0.35, "fim": 0.68},      # corte largo, entrando no alvo
]
const PESADO := {"clipe": "Golpe_Pesado", "inicio": 0.51, "fim": 0.61}   # gira, salta e crava no chão

## O clipe de cada direção, em relação ao olhar. "costas" igual a "frente" toca ao contrário; sem os
## lados, a cintura torce até a direção do movimento.
const PASSOS_CORRER := {"frente": "Correr", "costas": "Correr_Costas", "esq": "Correr_Esq", "dir": "Correr_Dir"}
const PASSOS_ANDAR := {"frente": "Andar", "costas": "Andar"}
const PASSOS_GUARDA := {"frente": "Guarda_Frente", "costas": "Guarda_Frente", "esq": "Guarda_Esq", "dir": "Guarda_Dir"}
const VEL_PASSO_CORRIDO := 2.2        # m/s: daqui para cima o passo é o da corrida, no ritmo do corpo

## Parado há um tempo, ele olha em volta, se alonga ou treina um golpe (sorteado), e volta à guarda baixa.
const PARADO_VARIACOES := ["Parado_Olha", "Parado_Alonga", "Parado_Treina"]
const PARADO_ESPERA_MIN := 6.0
const PARADO_ESPERA_MAX := 14.0
## As pernas acompanham a velocidade do corpo até este tanto; acima disso o passo viraria correria.
const RITMO_MAX := 1.7
const TEMPO_IMPACTO_ESCUDO := 0.4     # quanto dura o tranco no escudo ao segurar um golpe


func _ready() -> void:
	add_to_group("jogador")
	collision_layer = 2          # camada 2: jogador
	collision_mask = 1 | 4       # colide com o mundo (1) e com os famintos (4): ninguém entra em ninguém
	_montar_colisao()
	_montar_camera()
	direcao_olhar = PI
	if terceira_pessoa:
		alinhar_camera_ao_corpo()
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
## A câmera se adianta para onde o mouse aponta: quem mira longe enxerga mais longe naquela direção.
const CAMERA_ADIANTA := 0.3        # fração do caminho até o cursor
const CAMERA_ADIANTA_PERTO := 0.04 # com a roda do mouse bem de perto, ele fica no meio da tela
const CAMERA_ADIANTA_MAX := 4.5    # m
## Roda do mouse: 1 = enquadramento normal. No mínimo ele ocupa quase a tela toda (2,4 m visíveis).
## Cada clique multiplica, em vez de somar: de perto o passo fica fino e de longe continua rápido.
const ZOOM_MIN := 0.16
const ZOOM_MAX := 1.5
const ZOOM_PASSO := 1.15
var zoom := 1.0
var _zoom_atual := 1.0
var _oclusores: Dictionary = {}        # raiz do objeto -> transparência atual (0 a 1)
var _oclusores_alvo: Dictionary = {}   # raízes que estão na frente do personagem agora


## TERCEIRA PESSOA (o castelo liga; a arena e os testes continuam isométricos). Câmera atrás do
## ombro direito num braço com mola (SpringArm3D): encosta na parede em vez de atravessá-la. O mouse
## gira a câmera e o corpo encara para onde ela olha — a mesma regra de "o mouse diz para onde ele
## olha" da isométrica, então as pernas direcionais, o bloqueio e os golpes funcionam igual.
var terceira_pessoa := false
const TP_DISTANCIA := 4.0          # m do ombro à câmera
const TP_DIST_MIN := 1.4
const TP_DIST_MAX := 7.5
const TP_OMBRO := 0.6              # m para a direita: o personagem não tapa o centro da tela
const TP_ALTURA := 1.6             # altura do pivô (ombro)
const TP_FOV := 64.0
const TP_SENSIBILIDADE := 0.0024   # radianos por pixel de mouse
const TP_INCLINA_MIN := -65.0      # graus (olhando para baixo)
const TP_INCLINA_MAX := 38.0       # graus (olhando para cima: abóbadas e torres)
const TP_ALCANCE_MIRA := 14.0      # m: o ponto "sob o cursor" passa a ser este tanto à frente da câmera
var _tp_giro := 0.0
var _tp_inclina := deg_to_rad(-12.0)
var _tp_dist := TP_DISTANCIA
var _tp_no_inclina: Node3D
var braco: SpringArm3D


func _montar_camera_tp() -> void:
	pivo = Node3D.new()
	pivo.name = "PivoCamera"
	pivo.position = Vector3(0, TP_ALTURA, 0)
	add_child(pivo)
	_tp_no_inclina = Node3D.new()
	pivo.add_child(_tp_no_inclina)
	braco = SpringArm3D.new()
	braco.name = "Braco"
	braco.spring_length = TP_DISTANCIA
	braco.collision_mask = 1          # só o mundo: faminto na frente não empurra a câmera
	braco.margin = 0.15
	var esfera := SphereShape3D.new()
	esfera.radius = 0.22
	braco.shape = esfera
	braco.position = Vector3(TP_OMBRO, 0, 0)
	braco.add_excluded_object(get_rid())
	_tp_no_inclina.add_child(braco)
	camera = Camera3D.new()
	camera.fov = TP_FOV
	camera.near = 0.05
	camera.far = 420.0
	camera.current = true
	braco.add_child(camera)


## Giro da câmera que olha na mesma direção do corpo (direcao_olhar).
func alinhar_camera_ao_corpo() -> void:
	_tp_giro = direcao_olhar + PI


func _atualizar_camera_tp(delta: float) -> void:
	pivo.rotation.y = _tp_giro
	_tp_no_inclina.rotation.x = _tp_inclina
	braco.spring_length = lerpf(braco.spring_length, _tp_dist, clampf(delta * 8.0, 0.0, 1.0))
	camera.fov = TP_FOV * (1.0 - Jogo.zoom_impacto * 0.6)
	var tremor := Jogo.tremor * Jogo.TREMOR_ESCALA * 0.5
	camera.h_offset = randf_range(-1.0, 1.0) * tremor
	camera.v_offset = randf_range(-1.0, 1.0) * tremor


func _montar_camera() -> void:
	if terceira_pessoa:
		_montar_camera_tp()
		return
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
	if terceira_pessoa:
		return camera.global_position   # a câmera do ombro já anda presa ao corpo
	var ponto := global_position + Vector3(0, 1.0, 0)
	return ponto + camera.global_transform.basis.z * CAMERA_DISTANCIA


func _adianto_camera() -> Vector3:
	var ponto = ponto_do_cursor()
	if ponto == null or estado == "morto":
		return Vector3.ZERO
	var para: Vector3 = ponto - global_position
	para.y = 0.0
	var fracao := lerpf(CAMERA_ADIANTA_PERTO, CAMERA_ADIANTA, smoothstep(ZOOM_MIN, 0.7, _zoom_atual))
	return (para * fracao).limit_length(CAMERA_ADIANTA_MAX)


func _process(delta: float) -> void:
	Jogo.vida_jogador = vida              # espelhos que o HUD lê, em qualquer cena
	Jogo.resistencia_jogador = resistencia
	if camera and terceira_pessoa:
		_atualizar_camera_tp(delta)
	elif camera:
		camera.global_position = camera.global_position.lerp(_alvo_camera() + _adianto_camera(), clamp(delta * 6.0, 0.0, 1.0))
		_zoom_atual = lerpf(_zoom_atual, zoom, clamp(delta * 8.0, 0.0, 1.0))
		# O soco de zoom dos golpes (Jogo.zoom_impacto) entra por cima do zoom da roda do mouse.
		camera.size = CAMERA_TAMANHO * _zoom_atual * (1.0 - Jogo.zoom_impacto)
		# Tremor só nos impactos (golpes, mortes, portão): desloca o enquadramento, em metros. Com 15 m de
		# altura visível, 0,1 m são ~5 px. Intensidade em Jogo.TREMOR_ESCALA.
		var tremor := Jogo.tremor * Jogo.TREMOR_ESCALA
		camera.h_offset = randf_range(-1.0, 1.0) * tremor
		camera.v_offset = randf_range(-1.0, 1.0) * tremor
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
	if camera == null or terceira_pessoa:
		return       # em terceira pessoa o braço com mola já não deixa parede entre câmera e corpo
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


## Testes e capturas: ponto do mundo no lugar do mouse (Vector3), para não depender de onde ele está.
var mira_roteirizada = null


## Ponto do mundo sob o cursor, na altura do peito: apontar para o corpo de alguém mira nele. null se a
## câmera não alcança esse plano.
func ponto_do_cursor() -> Variant:
	if mira_roteirizada != null:
		return mira_roteirizada
	if terceira_pessoa and camera != null:
		# a "mira" é para onde a câmera olha, no plano: o corpo vira para lá
		var frente := -camera.global_transform.basis.z
		frente.y = 0.0
		if frente.length() < 0.01:
			return null
		return global_position + frente.normalized() * TP_ALCANCE_MIRA + Vector3(0, 1.0, 0)
	var viewport := get_viewport()
	if viewport == null or camera == null:
		return null
	var mouse := viewport.get_mouse_position()
	# O tremor da tela mexe nos offsets da câmera; com eles na conta, o corpo tremeria junto.
	var tremor := Vector2(camera.h_offset, camera.v_offset)
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	var origem := camera.project_ray_origin(mouse)
	var normal := camera.project_ray_normal(mouse)
	camera.h_offset = tremor.x
	camera.v_offset = tremor.y
	return Plane(Vector3.UP, global_position.y + 1.0).intersects_ray(origem, normal)


## Yaw (mesma convenção de direcao_olhar) do personagem até o cursor.
func _yaw_mira() -> float:
	var ponto = ponto_do_cursor()
	if ponto == null:
		return direcao_olhar
	var para: Vector3 = ponto - global_position
	para.y = 0
	if para.length() < 0.2:
		return direcao_olhar
	return atan2(para.x, para.z)


func _encarar_cursor(delta: float) -> void:
	var yaw := _yaw_mira()
	if absf(angle_difference(direcao_olhar, yaw)) > 0.15:
		_tempo_parado = 0.0      # quem está mirando não se alonga
		_girando = 0.3
	_virar_para(yaw, 1.0 - exp(-GIRO * delta))


func _montar_modelo() -> void:
	modelo = CorpoHeroi.criar()
	modelo.name = "Modelo"
	modelo.rotation.y = direcao_olhar + OFFSET_MODELO
	add_child(modelo)
	if aparencia.is_empty():
		aparencia = Aparencia.sortear()
	Aparencia.aplicar(modelo, aparencia)
	anim = CorpoHeroi.animador(modelo)
	# A animação é avançada à mão em _process: a torção da cintura precisa ser aplicada
	# depois dela, e o AnimationPlayer automático rodaria depois do nosso código.
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	_esqueleto = CorpoHeroi.esqueleto(modelo)
	_prender_no_osso(_esqueleto, [CorpoHeroi.MAO_DIREITA], ESPADA, "EspadaOsso", EMPUNHADURA_ESPADA)
	_prender_no_osso(_esqueleto, [CorpoHeroi.ANTEBRACO_ESQUERDO], ESCUDO, "EscudoOsso", EMPUNHADURA_ESCUDO)


# --- Pernas independentes do tronco (andar com o escudo erguido) ---------------------------
## Torção máxima da cintura (rad) e velocidade de suavização. A coluna gira de volta na mesma
## quantidade, dividida entre as três vértebras, para peito, escudo e espada ficarem na mira.
const TORCAO_MAX := 1.6
const TORCAO_VELOCIDADE := 14.0
var _esqueleto: Skeleton3D
var _torcao := 0.0
var _torcao_alvo := 0.0
var _torcao_aplicada: Dictionary = {}   # osso -> Quaternion aplicado neste frame
var _lado_passo := "frente"             # chave de PASSOS_*
var _girando := 0.0                     # s desde que o cursor o fez girar de verdade, em contagem regressiva
var _embalo := Vector3.ZERO             # velocidade que ele trazia ao começar o golpe; vai sendo freada
var _freando := false                   # acabou um golpe ou empurrão e o corpo ainda desliza
var _tempo_parado := 0.0
var _espera_variacao := PARADO_ESPERA_MIN
var _tempo_impacto := 0.0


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
	_girar_osso(CorpoHeroi.QUADRIL, cima, angulo)
	for osso in CorpoHeroi.COLUNA:
		_girar_osso(osso, cima, -angulo * CorpoHeroi.COLUNA[osso])


func _desfazer_torcao() -> void:
	for osso in _torcao_aplicada:
		var giro: Quaternion = _torcao_aplicada[osso]
		_esqueleto.set_bone_pose_rotation(osso, giro.inverse() * _esqueleto.get_bone_pose_rotation(osso))
	_torcao_aplicada.clear()


## Empunhaduras no espaço do osso da mão Mixamo (a conta sai de tools/converter_clipes.gd):
## +Y = direção dos dedos, +X = do mindinho para o indicador,
## palma em +Z na mão direita e em -Z na esquerda.
##
## Espada (no GLB: lâmina em -Z, largura em X, espessura em Y, origem no meio do cabo):
## o cabo atravessa a palma, a lâmina sai pelo lado do indicador (+X) e o fio
## aponta para os nós dos dedos (+Y).
const EMPUNHADURA_ESPADA := Transform3D(
	Basis(Vector3(0, 1, 0), Vector3(0.087, 0, -0.9962), Vector3(-0.9962, 0, -0.087)),
	Vector3(-0.052, 0.085, 0.0206))
## Escudo de cavaleiro, afivelado no ANTEBRAÇO e não na mão: assim o pulso dobra sem empurrar o
## cotovelo através da tábua. No GLB a face é +Z, o topo +Y, a mão fica em -X e o cotovelo em +X, com a
## origem onde o antebraço cruza por trás. Na pose de guarda o antebraço está na horizontal, então a
## ponta aponta para o chão. Valores tirados dessa pose, com o escudo reto e a mão na pega.
const EMPUNHADURA_ESCUDO := Transform3D(
	Basis(Vector3(0.0493, -0.9985, 0.0223), Vector3(0.9920, 0.0463, -0.1173), Vector3(0.1161, 0.0279, 0.9928)),
	Vector3(0.0164, 0.1672, 0.0920))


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
	if terceira_pessoa:
		if evento is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var r := (evento as InputEventMouseMotion).relative
			_tp_giro -= r.x * TP_SENSIBILIDADE
			_tp_inclina = clampf(_tp_inclina - r.y * TP_SENSIBILIDADE,
				deg_to_rad(TP_INCLINA_MIN), deg_to_rad(TP_INCLINA_MAX))
		elif evento is InputEventMouseButton and evento.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif evento.button_index == MOUSE_BUTTON_WHEEL_UP:
				_tp_dist = clampf(_tp_dist / ZOOM_PASSO, TP_DIST_MIN, TP_DIST_MAX)
			elif evento.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_tp_dist = clampf(_tp_dist * ZOOM_PASSO, TP_DIST_MIN, TP_DIST_MAX)
		return
	# Roda do mouse aproxima/afasta a câmera de cima.
	if evento is InputEventMouseButton and evento.pressed:
		if evento.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom / ZOOM_PASSO, ZOOM_MIN, ZOOM_MAX)
		elif evento.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom * ZOOM_PASSO, ZOOM_MIN, ZOOM_MAX)


func _physics_process(delta: float) -> void:
	tempo_desde_dano += delta
	_cooldown_empurrao = max(0.0, _cooldown_empurrao - delta)
	_invulneravel = max(0.0, _invulneravel - delta)
	_tempo_impacto = maxf(0.0, _tempo_impacto - delta)
	_girando = maxf(0.0, _girando - delta)
	correndo = false
	tempo_estado += delta
	_detectar_oclusores()
	if estado == "morto":
		_mover_com_clipe(20.0, delta)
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
	_freando = novo == "livre" and estado in ["ataque", "pesado", "empurrao"]
	estado = novo
	tempo_estado = 0.0
	duracao_estado = duracao
	if novo == "ataque" or novo == "pesado" or novo == "empurrao":
		_ja_acertou.clear()


func _estado_livre(delta: float, dir: Vector3) -> void:
	var alvo := Vector3.ZERO
	var vel := VEL_ANDAR
	if dir.length() > 0.1:
		_freando = false
	if resistencia >= FOLEGO_VOLTA:
		_exausto = false
	correndo = Input.is_action_pressed("correr") and dir.length() > 0.1 and not bloqueando and not _exausto
	if bloqueando:
		vel = VEL_BLOQUEIO
	elif correndo:
		vel = VEL_CORRER
		resistencia = maxf(0.0, resistencia - CUSTO_CORRER * delta)
		_exausto = resistencia <= 0.0
	alvo = dir * vel
	var plano := Vector2(velocity.x, velocity.z).move_toward(Vector2(alvo.x, alvo.z), (FREIO_GOLPE if _freando else ACELERACAO) * delta)
	velocity.x = plano.x
	velocity.z = plano.y

	_encarar_cursor(delta)

	# Golpes e empurrão saem na direção do cursor.
	if Input.is_action_just_pressed("golpe"):
		_virar_para(_yaw_mira(), 1.0)
		# Dentro da janela do combo, avança para o próximo golpe; fora dela, recomeça.
		_combo = (_combo + 1) % COMBO.size() if _tempo_fim_combo > 0.0 else 0
		_golpe_do_combo()
		return
	if Input.is_action_just_pressed("golpe_pesado") and resistencia >= 30.0:
		_virar_para(_yaw_mira(), 1.0)
		resistencia -= 30.0
		_iniciar_golpe(PESADO.clipe, PESADO.inicio, PESADO.fim, 0.0, true)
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


func _golpe_do_combo() -> void:
	var golpe: Dictionary = COMBO[_combo]
	_iniciar_golpe(golpe.clipe, golpe.inicio, golpe.fim, 0.0, false)


func _iniciar_golpe(clip: String, inicio: float, fim: float, _pico: float, pesado: bool) -> void:
	if estado != "ataque" and estado != "pesado":
		_embalo = Vector3(velocity.x, 0, velocity.z)
	_mudar("pesado" if pesado else "ataque", 0.0)
	_tocar(clip, 0.08)
	var caminho := CorpoHeroi.caminho(anim, clip)
	var comprimento := anim.get_animation(caminho).length if anim.has_animation(caminho) else 1.0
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


## O passo que o golpe (ou a queda) dá no próprio clipe anda com o corpo de verdade, com colisão: o pé
## não patina e ele não atravessa parede nem faminto. O caminho vem no metadado "avanco" do clipe
## (tools/importar_mixamo.gd: x = esquerda, y = frente, uma posição a cada 1/30 s).
func _mover_com_clipe(freio: float, delta: float) -> void:
	_embalo = _embalo.move_toward(Vector3.ZERO, freio * delta)
	var passo := Vector3.ZERO
	if anim and anim.has_animation(anim.assigned_animation):
		var avanco: PackedVector2Array = anim.get_animation(anim.assigned_animation).get_meta("avanco", PackedVector2Array())
		var i := int(tempo_estado * 30.0)
		if i + 1 < avanco.size():
			var d := (avanco[i + 1] - avanco[i]) * 30.0
			passo = Vector3(d.x, 0, d.y).rotated(Vector3.UP, direcao_olhar)
	velocity.x = _embalo.x + passo.x
	velocity.z = _embalo.z + passo.z


func _estado_golpe(delta: float) -> void:
	_mover_com_clipe(12.0, delta)
	# Na preparação ele ainda acompanha o cursor (cada golpe do combo pode ir para um lado); quando a
	# lâmina começa a cortar, a direção está decidida.
	if tempo_estado < _janela_inicio:
		_encarar_cursor(delta)
	if tempo_estado >= _janela_inicio and tempo_estado <= _janela_fim:
		_golpear(_janela_pesado)
	if Input.is_action_just_pressed("golpe"):
		_buffer_golpe = true
	if tempo_estado >= duracao_estado * 0.85:
		if _buffer_golpe and estado == "ataque" and _combo < COMBO.size() - 1:
			_buffer_golpe = false
			_combo += 1
			_golpe_do_combo()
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
		Jogo.sangue(ponto, para, 16 if pesado else 9, pesado)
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
	_tocar("Roll", 0.05)
	# O clipe dura bem mais que o rolamento do jogo: acelera para caber nele.
	anim.speed_scale = anim.current_animation_length / duracao_estado if anim.is_playing() else 1.0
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
		Jogo.sangue(global_position + Vector3(0, 1.2, 0) + frente * 0.4, -de_frente, 3)
		tocar_som("metal_hit", 0)
		Jogo.abalar(0.25)
		_tempo_impacto = TEMPO_IMPACTO_ESCUDO
		if resistencia <= 0.0:
			resistencia = 0.0
			_mudar("atordoado", 1.1)
			_tocar("Impacto", 0.05, true)
			tocar_som("wall_hit", 0)
	else:
		vida -= dano
		Jogo.sangue(global_position + Vector3(0, 1.2, 0), -de_frente, 10)
		tocar_som("flesh", 2)
		Jogo.abalar(0.6)
		Jogo.hitstop(0.09)
		if estado != "empurrao" and estado != "rolar":
			_mudar("atordoado", atordoar)
			_tocar("Impacto", 0.05, true)
	sofreu_dano.emit(dano)
	if vida <= 0.0:
		vida = 0.0
		# Cai para longe do golpe: de costas se veio da frente, de bruços se veio de trás.
		var gore := get_tree().get_first_node_in_group("gore") as Gore
		if gore != null:
			gore.sangrar(self, -de_frente)
		_morrer("Morte_Frente" if frente.dot(de_frente) >= 0.0 else "Morte_Costas")


func _morrer(clipe := "Morte_Fome") -> void:
	if estado == "morto":
		return
	_embalo = Vector3(velocity.x, 0, velocity.z)
	_torcao_alvo = 0.0
	_mudar("morto")
	_tocar(clipe, 0.1)
	tocar_som("death", 0)
	morreu.emit()


func _regenerar(delta: float) -> void:
	var recuperacao := 6.0 if bloqueando else 15.0
	if correndo:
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
	if planar < 0.15:
		_freando = false
	# O resto de velocidade de um golpe não é passo: sem isto as pernas correriam por um instante.
	var parado := estado == "livre" and not bloqueando and (planar < 0.15 or _freando)
	if not parado:
		_tempo_parado = 0.0
	if estado != "livre":
		return      # golpe, rolamento, empurrão e tranco tocam o próprio clipe
	if bloqueando and planar > 0.15:
		_animar_passo(planar, PASSOS_GUARDA)
	elif bloqueando:
		_tocar("Guarda_Impacto" if _tempo_impacto > 0.0 else "Guarda", 0.05 if _tempo_impacto > 0.0 else 0.15)
	elif parado:
		_animar_parado()
	else:
		_animar_passo(planar, PASSOS_CORRER if planar > VEL_PASSO_CORRIDO else PASSOS_ANDAR)


## O tronco fica na mira e as pernas andam na direção do movimento, com o clipe mais próximo dela
## (frente, costas ou um dos lados). O que sobra entre o clipe e a direção de verdade, a cintura torce.
func _animar_passo(planar: float, clipes: Dictionary) -> void:
	var diferenca := angle_difference(direcao_olhar, atan2(velocity.x, velocity.z))
	# Só troca de clipe ao passar bem da diagonal, para não ficar piscando entre dois.
	var de_lado := _lado_passo in ["esq", "dir"]
	if clipes.has("esq") and absf(sin(diferenca)) > (0.57 if de_lado else 0.82):
		_lado_passo = "esq" if diferenca > 0.0 else "dir"
		diferenca -= PI * 0.5 * signf(diferenca)
	elif cos(diferenca) < 0.0:
		_lado_passo = "costas"
		diferenca = wrapf(diferenca - PI, -PI, PI)
	else:
		_lado_passo = "frente"
	_torcao_alvo = clampf(diferenca, -TORCAO_MAX, TORCAO_MAX)
	_tocar_passo(clipes[_lado_passo])
	_acertar_passo(planar, _lado_passo == "costas" and clipes.costas == clipes.frente)


## Troca de passada sem tropeçar: o clipe novo entra no mesmo ponto do passo em que o outro estava
## (metadado "fase", de tools/importar_mixamo.gd).
func _tocar_passo(clip: String) -> void:
	var caminho := CorpoHeroi.caminho(anim, clip)
	var antes := anim.assigned_animation
	if antes == caminho and anim.is_playing():
		return
	var ponto := -1.0
	if anim.is_playing() and anim.get_animation(antes).has_meta("fase"):
		var de := anim.get_animation(antes)
		ponto = anim.current_animation_position / de.length - float(de.get_meta("fase"))
	_tocar(clip, 0.15)
	var para := anim.get_animation(caminho)
	if ponto > -1.0 and para.has_meta("fase"):
		anim.seek(fposmod(ponto + float(para.get_meta("fase")), 1.0) * para.length)


func _animar_parado() -> void:
	_tempo_parado += get_physics_process_delta_time()
	if _girando > 0.0:
		_tocar("Parado", 0.2)
		return
	if anim.is_playing() and anim.current_animation.get_slice("/", 1) in PARADO_VARIACOES:
		return
	if _tempo_parado >= _espera_variacao:
		_tempo_parado = 0.0
		_espera_variacao = randf_range(PARADO_ESPERA_MIN, PARADO_ESPERA_MAX)
		_tocar(PARADO_VARIACOES.pick_random(), 0.3)
	else:
		_tocar("Parado", 0.2)


## Ritmo das pernas igual à velocidade do corpo, e o som de um passo a cada meio ciclo.
func _acertar_passo(planar: float, para_tras := false) -> void:
	var clipe := anim.get_animation(anim.assigned_animation)
	var ritmo := clampf(planar / float(clipe.get_meta("velocidade", planar)), 0.5, RITMO_MAX)
	anim.speed_scale = -ritmo if para_tras else ritmo
	_tocar_passos(clipe.length / ritmo * 0.5)


func _tocar_passos(intervalo: float) -> void:
	_passo += get_physics_process_delta_time()
	if _passo >= intervalo:
		_passo = 0.0
		tocar_som("step_a" if randf() < 0.5 else "step_b", -12)


func _tocar(clip: String, mistura: float, reiniciar := false) -> void:
	var caminho := CorpoHeroi.caminho(anim, clip)
	if not anim.has_animation(caminho):
		return
	if anim.current_animation != caminho:
		anim.play(caminho, mistura)
		anim.speed_scale = 1.0
	elif reiniciar:
		anim.seek(0.0)


## Centro usado pelo HUD e pela IA para mirar.
func ponto_mira() -> Vector3:
	return global_position + Vector3(0, 1.0, 0)
