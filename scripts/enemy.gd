class_name Faminto
extends CharacterBody3D
## Faminto: morto-vivo de Vaelmoor, no mesmo corpo do herói com outra pintura (Aparencia.sortear_faminto).
## Vaga, percebe o jogador quando o VÊ de perto (parede tapa) e ataca com um aviso, o braço subindo, que o
## jogador pode aproveitar com escudo ou rolamento. Perdeu de vista: vai até onde o viu por último, e
## assim atravessa portas sem precisar de mapa de navegação.

const VIDA_MAX := 60.0
const VEL_PATRULHA := 1.1
const VEL_PERSEGUIR := 2.7
const VEL_CORREDOR := 4.3        # alguns correm: mais que o passo do jogador (3,8), menos que a corrida (5,4)
const CHANCE_CORREDOR := 0.35
const ALCANCE_PERCEPCAO := 12.0
const ALCANCE_ATAQUE := 1.75
const DISTANCIA_PARADA := 1.35   # os dois corpos têm ~0,73 m de raio somado; sobra folga
const AVISO := 0.55              # tempo do aviso antes do golpe
const RECARGA := 1.5
const IMPACTO_ARRANHAO := 0.60   # s em Zombie_Scratch até a mão chegar à frente: é quando o dano sai
const INTERVALO_VISAO := 0.2     # s entre um raio de visão e outro
const DESISTE := 4.0             # s sem ver o jogador até voltar a vagar
const PAUSA_PATRULHA := [1.5, 5.0]   # s parado entre um passeio e outro: parado quase não custa nada
const RAIO_PATRULHA := 4.5
const VARIA_VELOCIDADE := 0.12   # cada um anda um pouco mais ou menos depressa: o bando não anda em fila
const GRAVIDADE := 24.0

# --- Reação a golpe (game juice) --------------------------------------------------
## Quem leva um golpe e não cai PARA no lugar, pisca em branco e só então é empurrado para trás,
## sem animação de queda. A parada conta em tempo REAL (ignora o hitstop do Engine.time_scale), então
## se soma ao hitstop em vez de ser engolida por ele.
const CONGELA_COMUM := 0.10        # segundos parado no impacto
const CONGELA_PESADO := 0.16
const EMPURRAO_COMUM := 0.45       # quanto escorrega para trás (m)
const EMPURRAO_PESADO := 0.9
const ATRITO_EMPURRAO := 20.0      # m/s²; com as distâncias acima o pico fica em 4,2 e 6,0 m/s
const BRILHO_APAGA := 0.09         # tempo para o branco sumir depois da parada
## Morte: o impulso (m/s) que o golpe dá ao corpo mole. O empurrão de escudo derruba sem cortar.
const IMPULSO_COMUM := 3.0
const IMPULSO_PESADO := 5.0
const IMPULSO_ESCUDO := 4.0
const IMPULSO_SOBE := 0.35         # fração do impulso que vai para cima

var vida := VIDA_MAX
var morto := false
var estado := "patrulha"         # patrulha | perseguir | aviso | atordoado | morto
var _tempo := 0.0
var _duracao := 0.0
var _recarga := 0.0
var _alerta := false
var _alvo_patrulha := Vector3.ZERO
var _casa := Vector3.ZERO
var _yaw := 0.0
var _anim_travada := 0.0          # enquanto > 0, não troca a animação (ex.: arranhão)
const BodyParts = preload("res://scripts/body_parts.gd")
## Chances de gore ao morrer: golpe pesado (meio / cabeça / braço) e golpe comum (cabeça / braço).
const GORE_PESADO := {"half": 0.4, "head": 0.3, "arm": 0.3}
const GORE_COMUM := {"head": 0.3, "arm": 0.35}

var modelo: Node3D
var anim: AnimationPlayer
var corpo = null                  # BodyParts
var ragdoll: Ragdoll              # o corpo mole, depois da morte (fica null em quem foi cortado ao meio)
var _rng := RandomNumberGenerator.new()
var _sons: Dictionary = {}
var _audio: AudioStreamPlayer3D
var _colisao: CollisionShape3D
var _jogador: Node3D              # guardado: procurar no grupo a cada tick de física é desperdício
var dormindo := false             # longe do jogador: sem física, sem IA e sem animação (ver Atividade)
var _congelado := false           # parado no impacto de um golpe
var _congelado_ate := 0           # ms do relógio real (Time.get_ticks_msec)
var _empurrao_pendente := Vector3.ZERO   # velocidade aplicada quando a parada termina
var _clip_reacao := "Hit_Chest"
var brilho := 0.0                 # clarão branco do golpe (0 a 1)
var _material: ShaderMaterial
var _tween_brilho: Tween
var _area := Rect2(-36, -36, 72, 72)   # por onde pode vagar (x, z)
var _ritmo := 1.0
var corredor := false
var _ve := false                  # enxergou o jogador no último raio
var _visto_em := Vector3.ZERO
var _sem_ver := 0.0
var _relogio_visao := 0.0
var _pausa := 0.0
var _travado := 0.0               # s empurrando sem sair do lugar
var _desvio := 0.0                # s que ainda anda de lado para contornar o que o travou
var _lado_desvio := 1.0


## `semente` decide a cara e a roupa; `area` é o retângulo (x, z) de onde a patrulha não sai.
func configurar(casa: Vector3, semente: int, area := Rect2(-36, -36, 72, 72)) -> void:
	_casa = casa
	_area = area
	_alvo_patrulha = casa
	_rng.seed = semente
	_yaw = _rng.randf() * TAU
	_ritmo = 1.0 + _rng.randf_range(-VARIA_VELOCIDADE, VARIA_VELOCIDADE)
	corredor = _rng.randf() < CHANCE_CORREDOR
	_relogio_visao = _rng.randf() * INTERVALO_VISAO      # os raios de cada um caem em quadros diferentes
	modelo = CorpoHeroi.criar_faminto()
	add_child(modelo)
	_material = Aparencia.aplicar(modelo, Aparencia.sortear_faminto(semente))
	modelo.rotation.y = _yaw
	# O corpo fica numa malha só (1 chamada de desenho). A divisão por região (cabeça, braços,
	# pernas, tronco) para o desmembramento só acontece quando o primeiro membro é arrancado.
	var esqueleto := CorpoHeroi.esqueleto(modelo)
	corpo = BodyParts.new()
	corpo.prepare(modelo, esqueleto)
	var cabelo := esqueleto.get_node_or_null(Cabelo.NOME_NO)
	if cabelo != null:
		(cabelo.get_child(0) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anim = CorpoHeroi.animador(modelo)


func _ready() -> void:
	add_to_group("famintos")
	collision_layer = 4          # camada 4: famintos
	collision_mask = 1 | 2 | 4   # mundo, jogador e outros famintos: ninguém entra em ninguém
	floor_snap_length = 0.5      # cola no chão ao descer as encostas do relevo
	_colisao = CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.38
	capsula.height = 1.8
	_colisao.shape = capsula
	_colisao.position = Vector3(0, 0.9, 0)
	add_child(_colisao)
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 5.0
	add_child(_audio)
	for nome in ["flesh", "death", "wall_hit"]:
		_sons[nome] = load("res://assets/audio/%s.ogg" % nome)
	_pausa = _rng.randf_range(0.0, PAUSA_PATRULHA[1])
	_tocar("Zombie_Idle_Loop", 0.1)
	anim.seek(_rng.randf() * anim.current_animation_length)      # ninguém balança no mesmo compasso


func _physics_process(delta: float) -> void:
	if morto:
		velocity.x = move_toward(velocity.x, 0, 10 * delta)
		velocity.z = move_toward(velocity.z, 0, 10 * delta)
		_gravidade(delta)
		move_and_slide()
		# Assentou no chão e parou: não precisa mais de física (o corpo fica onde caiu).
		if is_on_floor() and velocity.length() < 0.05:
			set_physics_process(false)
		return
	# Parado no impacto: sem IA, sem movimento e com a animação congelada. Ao terminar, o empurrão sai.
	if _congelado:
		if Time.get_ticks_msec() < _congelado_ate:
			return
		_descongelar()
	_tempo += delta
	_recarga = max(0.0, _recarga - delta)
	_anim_travada = max(0.0, _anim_travada - delta)
	if not is_instance_valid(_jogador):
		_jogador = get_tree().get_first_node_in_group("jogador") as Node3D
	var jogador := _jogador
	var para := Vector3.ZERO
	var distancia := INF
	if jogador:
		para = jogador.global_position - global_position
		para.y = 0
		distancia = para.length()

	_olhar_em_volta(distancia, delta)

	match estado:
		"patrulha":
			if _alerta:
				_mudar("perseguir")
			elif _pausa > 0.0:
				_pausa -= delta
				velocity.x = move_toward(velocity.x, 0, 12 * delta)
				velocity.z = move_toward(velocity.z, 0, 12 * delta)
				if _pausa <= 0.0:
					_escolher_patrulha()
					_tempo = 0.0
				elif is_on_floor() and velocity.length_squared() < 0.0001:
					_atualizar_animacao()
					return      # parado no chão: não há o que a física resolver
			else:
				_andar(_alvo_patrulha, VEL_PATRULHA * _ritmo, delta)
				if global_position.distance_to(_alvo_patrulha) < 0.8 or _tempo > 6.0 or _travado > 0.5:
					_travado = 0.0
					_pausa = _rng.randf_range(PAUSA_PATRULHA[0], PAUSA_PATRULHA[1])
		"perseguir":
			# Para a ~1,35 m: perto o bastante para atacar, sem empurrar o jogador.
			if distancia > DISTANCIA_PARADA:
				_perseguir(delta)
			else:
				velocity.x = move_toward(velocity.x, 0, 14 * delta)
				velocity.z = move_toward(velocity.z, 0, 14 * delta)
			if _ve:
				_olhar(para, delta)
			if distancia <= ALCANCE_ATAQUE and _ve and _recarga <= 0.0:
				_mudar("aviso", AVISO)
				# O arranhão começa já no aviso, no ritmo certo para a mão chegar quando o dano sai.
				_tocar("Zombie_Scratch", 0.08)
				anim.speed_scale = IMPACTO_ARRANHAO / AVISO
		"aviso":
			velocity.x = move_toward(velocity.x, 0, 14 * delta)
			velocity.z = move_toward(velocity.z, 0, 14 * delta)
			_olhar(para, delta)
			if _tempo >= _duracao:
				_golpear(jogador, para)
				_recarga = RECARGA
				_mudar("perseguir")
		"atordoado":
			# Atrito sobre o vetor inteiro (não eixo a eixo): o empurrão desliza em linha reta e para curto.
			var plano := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, ATRITO_EMPURRAO * delta)
			velocity.x = plano.x
			velocity.z = plano.y
			if _tempo >= _duracao:
				_mudar("perseguir" if _alerta else "patrulha")

	_gravidade(delta)
	var antes := global_position
	move_and_slide()
	# Quer andar e não sai do lugar: há uma quina ou um barril no caminho.
	var quer := Vector2(velocity.x, velocity.z).length()
	var andou := Vector2(global_position.x - antes.x, global_position.z - antes.z).length() / delta
	_travado = _travado + delta if estado != "atordoado" and is_on_wall() and (quer < 0.5 or andou < 0.5) else 0.0
	_atualizar_animacao()


## Vê o jogador? Só lança o raio se ele estiver no alcance, e poucas vezes por segundo.
func _olhar_em_volta(distancia: float, delta: float) -> void:
	_relogio_visao -= delta
	if _relogio_visao <= 0.0:
		_relogio_visao = INTERVALO_VISAO
		var alcance := ALCANCE_PERCEPCAO * (1.6 if _alerta else 1.0)
		_ve = distancia < alcance and not _jogador.get("estado") == "morto" and _caminho_livre()
		if _ve:
			_alerta = true
			_visto_em = _jogador.global_position
	_sem_ver = 0.0 if _ve else _sem_ver + delta
	if _alerta and not _ve and _sem_ver > DESISTE and estado == "perseguir":
		esquecer()


func _caminho_livre() -> bool:
	var raio := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0),
		_jogador.global_position + Vector3(0, 1.3, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(raio).is_empty()


func esquecer() -> void:
	_alerta = false
	_ve = false
	_casa = global_position if _area.has_point(Vector2(global_position.x, global_position.z)) else _casa
	_pausa = _rng.randf_range(PAUSA_PATRULHA[0], PAUSA_PATRULHA[1])
	_mudar("patrulha")


## Vai até o jogador, ou até onde o viu por último. Travou numa quina: anda de lado um instante.
func _perseguir(delta: float) -> void:
	var alvo := _jogador.global_position if _ve else _visto_em
	if not _ve and Vector2(alvo.x - global_position.x, alvo.z - global_position.z).length() < 0.5:
		velocity.x = move_toward(velocity.x, 0, 14 * delta)
		velocity.z = move_toward(velocity.z, 0, 14 * delta)
		return
	if _travado > 0.25 and _desvio <= 0.0:
		_desvio = 0.7
		_travado = 0.0
		_lado_desvio = -_lado_desvio
	if _desvio > 0.0:
		_desvio -= delta
		var rumo := alvo - global_position
		alvo = global_position + rumo.rotated(Vector3.UP, _lado_desvio * 1.2)
	_andar(alvo, (VEL_CORREDOR if corredor else VEL_PERSEGUIR) * _ritmo, delta)


## Pode dormir agora? Quem está caindo continua a física até assentar (senão ficaria congelado no ar),
## e quem está no meio de um golpe termina. Quem persegue só dorme se `desistir` (muito fora da tela).
func pode_dormir(desistir := false) -> bool:
	if morto or dormindo or _congelado or not is_on_floor():
		return false
	return (estado == "patrulha" and not _alerta) or (desistir and estado in ["patrulha", "perseguir"])


## Fora da tela: o nó inteiro desliga. Sem física (o corpo sai do mundo físico), sem IA, sem animação,
## sem som e sem desenho. Fica onde estava.
func dormir() -> void:
	if morto or dormindo:
		return
	if _alerta:
		esquecer()
	dormindo = true
	velocity = Vector3.ZERO
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func acordar() -> void:
	if not dormindo:
		return
	dormindo = false
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


## Acordado mas fora da tela (perseguindo): a IA segue, os ossos não. Ninguém está vendo.
func animar(ligado: bool) -> void:
	var modo := Node.PROCESS_MODE_INHERIT if ligado else Node.PROCESS_MODE_DISABLED
	if anim.process_mode != modo:
		anim.process_mode = modo


func _gravidade(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVIDADE * delta


func _mudar(novo: String, duracao := 0.0) -> void:
	estado = novo
	_tempo = 0.0
	_duracao = duracao


func _andar(alvo: Vector3, vel: float, delta: float) -> void:
	var dir := alvo - global_position
	dir.y = 0
	if dir.length() < 0.05:
		velocity.x = move_toward(velocity.x, 0, 12 * delta)
		velocity.z = move_toward(velocity.z, 0, 12 * delta)
		return
	dir = dir.normalized()
	velocity.x = move_toward(velocity.x, dir.x * vel, 10 * delta)
	velocity.z = move_toward(velocity.z, dir.z * vel, 10 * delta)
	_olhar(dir, delta)


func _olhar(dir: Vector3, delta: float) -> void:
	if dir.length() < 0.01:
		return
	_yaw = lerp_angle(_yaw, atan2(dir.x, dir.z), clamp(delta * 8.0, 0.0, 1.0))
	if modelo:
		modelo.rotation.y = _yaw


func _escolher_patrulha() -> void:
	_alvo_patrulha = _casa + Vector3(_rng.randf_range(-RAIO_PATRULHA, RAIO_PATRULHA), 0, _rng.randf_range(-RAIO_PATRULHA, RAIO_PATRULHA))
	_alvo_patrulha.x = clampf(_alvo_patrulha.x, _area.position.x, _area.end.x)
	_alvo_patrulha.z = clampf(_alvo_patrulha.z, _area.position.y, _area.end.y)


func _golpear(jogador: Node3D, para: Vector3) -> void:
	if jogador == null:
		return
	_anim_travada = 0.5      # a mão termina o arco, acertando ou não
	if para.length() <= ALCANCE_ATAQUE + 0.4:
		jogador.receber_dano(Jogo.DANO_FAMINTO, global_position, 0.4)


## Chamado pelo jogador. Reduz a vida, empurra e pode atordoar.
##
## Golpe que não derruba: o faminto PARA no lugar (animação congelada), pisca em branco e, quando a
## parada termina, é empurrado um pouco para trás com uma reação curta (sem cair).
## Golpe que derruba: pisca e segue direto para a morte, com o deslize longo da queda.
func receber_golpe(dano: float, _origem: Vector3, pesado: bool, direcao: Vector3, atordoar := 0.35) -> void:
	if morto:
		return
	acordar()   # um golpe acorda quem dormia (o corpo precisa de física para ser empurrado e cair)
	vida -= dano
	_alerta = true
	_sem_ver = 0.0
	_visto_em = _origem
	var sentido := Vector3(direcao.x, 0, direcao.z).normalized()
	var letal := vida <= 0.0
	Jogo.dano_causado.emit(self, dano, letal)   # o HUD desenha o número sobre a cabeça
	if letal:
		_piscar(0.06)
		# Empurrão de escudo (dano baixo) derruba, mas não corta: sem membro arrancado e sem poça.
		var cortou := dano >= 20.0
		var gore := get_tree().get_first_node_in_group("gore") as Gore
		if cortou and gore != null:
			gore.sangrar(self, direcao)
		_morrer(_sortear_gore(pesado) if cortou else "", direcao, (IMPULSO_PESADO if pesado else IMPULSO_COMUM) if cortou else IMPULSO_ESCUDO)
		return
	var parada := CONGELA_PESADO if pesado else CONGELA_COMUM
	var distancia := EMPURRAO_PESADO if pesado else EMPURRAO_COMUM
	# v = sqrt(2·a·d): a velocidade que, freada por ATRITO_EMPURRAO, percorre exatamente `distancia`.
	_empurrao_pendente = sentido * sqrt(2.0 * ATRITO_EMPURRAO * distancia)
	_clip_reacao = "Hit_Head" if pesado else "Hit_Chest"
	velocity.x = 0.0
	velocity.z = 0.0
	_mudar("atordoado", atordoar + (0.25 if pesado else 0.0))
	_congelar(parada)
	_piscar(parada)
	_tocar_som("flesh", -2)


## Para o faminto por `duracao` segundos reais: animação em pausa e nenhum movimento.
func _congelar(duracao: float) -> void:
	_congelado = true
	_congelado_ate = Time.get_ticks_msec() + int(duracao * 1000.0)
	if anim:
		anim.speed_scale = 0.0


## Fim da parada: o empurrão sai de uma vez só (o atrito de "atordoado" o consome) e a reação toca.
func _descongelar() -> void:
	if not _congelado:
		return
	_encerrar_congelamento()
	velocity.x = _empurrao_pendente.x
	velocity.z = _empurrao_pendente.z
	_empurrao_pendente = Vector3.ZERO
	if anim:
		var caminho := "combate/" + _clip_reacao
		if anim.has_animation(caminho):
			anim.play(caminho, 0.04)
			anim.seek(0.0)    # golpes em sequência recomeçam a reação do começo (play não reinicia o mesmo clipe)


func _encerrar_congelamento() -> void:
	_congelado = false
	if anim:
		anim.speed_scale = 1.0


## Corpo todo branco por `retencao` segundos reais e depois some rápido. Ignora o hitstop do tempo,
## para o branco aparecer inteiro mesmo com o jogo quase parado.
func _piscar(retencao: float) -> void:
	if _tween_brilho != null and _tween_brilho.is_valid():
		_tween_brilho.kill()
	_definir_brilho(1.0)
	_tween_brilho = create_tween().set_ignore_time_scale(true)
	if retencao > 0.0:
		_tween_brilho.tween_interval(retencao)
	_tween_brilho.tween_method(_definir_brilho, 1.0, 0.0, BRILHO_APAGA)


func _definir_brilho(intensidade: float) -> void:
	brilho = intensidade
	_material.set_shader_parameter("brilho", intensidade)    # os pedaços arrancados usam o mesmo material


func _sortear_gore(pesado: bool) -> String:
	var chances: Dictionary = GORE_PESADO if pesado else GORE_COMUM
	var r := _rng.randf()
	var acumulado := 0.0
	for regiao in chances:
		acumulado += chances[regiao]
		if r < acumulado:
			if regiao == "arm":
				return "arm_l" if _rng.randf() < 0.5 else "arm_r"
			return regiao
	return ""


## Morte: com gore, arranca a região sorteada; o corpo amolece (Ragdoll) e a física o derruba no rumo do
## golpe. Só o corte ao meio ainda usa animação: as pernas ficam em pé um instante e caem (Death01).
func _morrer(regiao := "", direcao := Vector3.FORWARD, impulso := IMPULSO_COMUM) -> void:
	acordar()
	if anim:
		animar(true)   # sai do grupo "famintos": depois daqui a Atividade não religaria mais os ossos
	_encerrar_congelamento()   # um golpe seguido de outro que mata: a animação não pode ficar parada
	_empurrao_pendente = Vector3.ZERO
	morto = true
	remove_from_group("famintos")
	# A colisão com o chão fica ligada (máscara 1): desligar o shape faria o corpo cair para
	# sempre através do chão. Só deixa de ser alvo e de bloquear o caminho de quem passa.
	collision_layer = 0
	collision_mask = 1   # o corpo só precisa do chão; não é empurrado por quem passa
	_tocar_som("death", -3)
	Jogo.abates += 1
	Jogo.abalar(0.5)
	Jogo.dar_zoom(Jogo.ZOOM_ABATE)
	var gore := get_tree().get_first_node_in_group("gore") as Gore
	var meio := false
	if gore and corpo and regiao != "":
		if regiao == "half":
			meio = gore.cortar_ao_meio(corpo, direcao)
		else:
			gore.desmembrar(corpo, regiao, direcao)
		Jogo.abalar(0.8)
		Jogo.dar_zoom(Jogo.ZOOM_ABATE_GORE)
		Jogo.hitstop(0.14, 0.04)
	if not meio and corpo and corpo.skeleton:
		_amolecer(direcao, impulso, 1.55 if regiao == "head" else 1.2)
		return
	# A pose deitada de Death01 afunda ~4 cm na pedra (medido na malha): sobe o modelo.
	if modelo:
		create_tween().tween_property(modelo, "position:y", 0.045, 1.2)
	if meio:
		if anim:
			anim.pause()
		await get_tree().create_timer(0.45).timeout
		if anim:
			anim.play("combate/Death01", 0.1)
	else:
		_tocar("Death01", 0.05)


## A física assume o esqueleto na pose em que ele está; este nó fica parado onde morreu. `altura` = onde o
## golpe pegou: na cabeça arrancada, ou no peito.
func _amolecer(direcao: Vector3, impulso: float, altura: float) -> void:
	var d := Vector3(direcao.x, 0, direcao.z).normalized()
	anim.active = false
	ragdoll = Ragdoll.soltar(corpo.skeleton, velocity, (d + Vector3(0, IMPULSO_SOBE, 0)) * impulso)
	ragdoll.golpe(global_position + Vector3(0, altura, 0) - d * 0.15, d, 1.0)
	velocity = Vector3.ZERO
	set_physics_process(false)
	_colisao.set_deferred("disabled", true)


## Onde o corpo está de fato: o corpo mole rola para longe deste nó.
func centro() -> Vector3:
	return ragdoll.centro() if ragdoll != null else global_position


func _tocar_som(nome: String, volume: float) -> void:
	if _sons.has(nome):
		_audio.stream = _sons[nome]
		_audio.volume_db = volume
		_audio.play()


func _atualizar_animacao() -> void:
	if anim == null or morto:
		return
	var planar := Vector2(velocity.x, velocity.z).length()
	if estado == "atordoado":
		# A reação dura ~0,3-0,4 s; num atordoamento longo (empurrão de escudo, 1,45 s) ele não pode ficar
		# congelado na última pose: volta ao idle até se recuperar.
		if not anim.is_playing():
			_tocar("Zombie_Idle_Loop", 0.1)
		return
	if _anim_travada > 0.0:
		return
	if estado == "aviso":
		return                  # o arranhão já está tocando
	elif planar > 0.3:
		_tocar("Zombie_Run_Loop" if planar > 1.8 else "Zombie_Walk_Fwd_Loop", 0.2)
		anim.speed_scale = clampf(planar / float(anim.get_animation(anim.assigned_animation).get_meta("velocidade", planar)), 0.5, 1.6)
	else:
		_tocar("Zombie_Idle_Loop", 0.15)


func _tocar(clip: String, mistura: float) -> void:
	var caminho := "combate/" + clip
	if anim and anim.has_animation(caminho) and anim.current_animation != caminho:
		anim.play(caminho, mistura)
		anim.speed_scale = 1.0
