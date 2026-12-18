extends SceneTree
## Movimento com a mira no mouse: WASD leva o corpo para qualquer lado sem tirar o olhar do cursor, as
## pernas usam o clipe da direção certa, o golpe trava a direção ao cortar e o fôlego tem de voltar.
##
## godot --headless --path . --script res://tests/mira_test.gd

## Andando para +X, o lado do cursor e o clipe que as pernas devem tocar.
const DIRECOES := [
	[Vector3(1, 0, 0), "Correr"], [Vector3(-1, 0, 0), "Correr_Costas"],
	[Vector3(0, 0, -1), "Correr_Dir"], [Vector3(0, 0, 1), "Correr_Esq"],
	[Vector3(1, 0, 1), ""], [Vector3(-1, 0, -1), ""],
]
const TEMPO_DIRECAO := 45        # passos de física em cada uma
const OSSOS := ["mixamorig_LeftFoot", "mixamorig_RightFoot"]

var _main: Node
var _j                       # sem tipo: citar Jogador aqui o compilaria antes dos autoloads
var _falhas := 0
var _passo := 0
var _fase := 0
var _inicio := 0
var _giro_max := 0.0
var _salto_max := 0.0
var _pes := []
var _yaw_golpe := 0.0
var _partida := Vector3.ZERO


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _teclas(dir: Vector3) -> void:
	# O WASD é relativo à tela: desfaz o giro da câmera para andar na direção pedida do mundo.
	var local := dir.rotated(Vector3.UP, -_j.pivo.rotation.y)
	for par in [["andar_dir", local.x], ["andar_esq", -local.x], ["andar_tras", local.z], ["andar_frente", -local.z]]:
		if par[1] > 0.01:
			Input.action_press(par[0], par[1])
		else:
			Input.action_release(par[0])


func _proxima() -> void:
	_fase += 1
	_inicio = _passo


## Para onde o rosto aponta. Os ombros não servem: a pose de luta é de perfil, com o escudo à frente.
func _rosto() -> float:
	var sk: Skeleton3D = _j._esqueleto
	var osso := sk.find_bone("mixamorig_Head")
	# O eixo do osso não é a frente do rosto: acha qual é pela pose de repouso, em que ele olha para a frente.
	var eixo: Vector3 = (sk.global_basis * sk.get_bone_global_rest(osso).basis).inverse() * _j.modelo.global_basis.z
	var frente: Vector3 = sk.global_basis * sk.get_bone_global_pose(osso).basis * eixo
	return atan2(frente.x, frente.z)


## Na velocidade do quadro desenhado, que sem janela varia: por isso m/s, e não metros por quadro.
func _process(delta: float) -> bool:
	if _passo > 95 and _fase < DIRECOES.size():
		_medir_pes(delta)
	return false


func _medir_pes(delta: float) -> void:
	var sk: Skeleton3D = _j._esqueleto
	var agora := []
	for osso in OSSOS:
		agora.append(sk.get_bone_global_pose(sk.find_bone(osso)).origin)
	if not _pes.is_empty():
		for i in agora.size():
			_salto_max = maxf(_salto_max, agora[i].distance_to(_pes[i]) / maxf(delta, 1.0 / 60.0))
	_pes = agora


func _physics_process(delta: float) -> bool:
	_passo += 1
	_j = _main.jogador
	var t := _passo - _inicio
	if _passo == 5:
		_main._iniciar_partida()
	if _passo == 80:          # só depois que main.gd terminou de aquecer os corpos
		for e in get_nodes_in_group("famintos"):
			e.queue_free()
	if _passo < 90:
		_inicio = _passo
		return false
	if _fase < DIRECOES.size():
		var caso: Array = DIRECOES[_fase]
		if t == 1:
			_partida = _j.global_position
			_j.mira_roteirizada = _j.global_position + (caso[0] as Vector3) * 60.0
		_teclas(Vector3(1, 0, 0))
		var alvo := atan2(caso[0].x, caso[0].z)
		if t == 8:
			_checar("em 8 passos ele já encara o cursor", absf(angle_difference(_j.direcao_olhar, alvo)) < 0.15,
				"falta %.2f rad" % angle_difference(_j.direcao_olhar, alvo))
		if t > 20:
			_giro_max = maxf(_giro_max, absf(angle_difference(_rosto(), alvo)))
		if t == TEMPO_DIRECAO:
			var nome: String = caso[1] if caso[1] != "" else "diagonal"
			_checar(nome + ": anda para +X na velocidade de andar", absf(_j.velocity.x - _j.VEL_ANDAR) < 0.1 and absf(_j.velocity.z) < 0.1, str(_j.velocity))
			if caso[1] != "":
				_checar(nome + ": é o clipe que toca", _j.anim.current_animation == "espada/" + caso[1], _j.anim.current_animation)
				_checar(nome + ": a cintura não precisa torcer", absf(_j._torcao_alvo) < 0.05, "%.2f" % _j._torcao_alvo)
			else:
				_checar("diagonal: a cintura completa a direção", absf(absf(_j._torcao_alvo) - PI * 0.25) < 0.06, "%.2f em %s" % [_j._torcao_alvo, _j.anim.current_animation])
			_j.global_position = _partida
			_proxima()
		return false
	match _fase - DIRECOES.size():
		0:
			_checar("o rosto fica na mira em todas as direções", _giro_max < 0.7, "máximo %.2f rad" % _giro_max)
			# Virando 180° de uma vez o pé chega a ~22 m/s por dois quadros; sem a mistura entre clipes passa disto.
			_checar("trocar de direção não dá salto nos pés", _salto_max < 28.0, "pé a no máximo %.1f m/s" % _salto_max)
			_teclas(Vector3.ZERO)
			_proxima()
		1:
			if t == 8:
				_checar("soltou o teclado, parou", Vector2(_j.velocity.x, _j.velocity.z).length() < 0.05, str(_j.velocity))
				_j.mira_roteirizada = _j.global_position + Vector3(0, 0, -5)
			if t == 30:
				_j._golpe_do_combo()
				_j.mira_roteirizada = _j.global_position + Vector3(5, 0, 0)
			if t > 30 and _j.estado == "ataque" and _j.tempo_estado > _j._janela_inicio + 0.02 and _yaw_golpe == 0.0:
				_yaw_golpe = _j.direcao_olhar
				_checar("na preparação o golpe ainda segue o cursor", absf(angle_difference(_yaw_golpe, PI * 0.5)) < 0.15, "%.2f" % _yaw_golpe)
				_j.mira_roteirizada = _j.global_position + Vector3(-5, 0, 0)
			if _yaw_golpe != 0.0 and _j.estado == "ataque":
				_giro_max = absf(angle_difference(_j.direcao_olhar, _yaw_golpe))
			if t == 100:
				_checar("cortando, a direção está travada", _giro_max < 0.05, "%.2f" % _giro_max)
				_checar("acabou o golpe, volta a encarar o cursor", absf(angle_difference(_j.direcao_olhar, -PI * 0.5)) < 0.05, "%.2f" % _j.direcao_olhar)
				_proxima()
		2:
			# Correndo até zerar o fôlego, de costas para onde vai.
			if t == 1:
				_j.resistencia = 5.0
				_j.global_position = _partida
				Input.action_press("correr")
			_teclas(Vector3(1, 0, 0))
			if t == 12:
				_checar("Shift corre, mesmo de costas", absf(_j.velocity.x - _j.VEL_CORRER) < 0.1, "%.2f m/s" % _j.velocity.x)
			if t == 40:
				_checar("sem fôlego, só anda (com o Shift apertado)", _j._exausto and absf(_j.velocity.x - _j.VEL_ANDAR) < 0.1, "%.2f m/s, resistência %.0f" % [_j.velocity.x, _j.resistencia])
				_checar("e o fôlego volta andando", _j.resistencia > 3.0, "%.1f" % _j.resistencia)
				_j.resistencia = _j.FOLEGO_VOLTA
				_j.global_position = _partida
			if t == 55:
				_checar("recuperou o fôlego, corre de novo", _j.correndo, "%.2f m/s" % _j.velocity.x)
				Input.action_release("correr")
				_teclas(Vector3.ZERO)
				_proxima()
		3:
			if t == 1:
				_j.mira_roteirizada = _j.global_position
			if t == 60:
				_partida = _j.camera.global_position - _j._alvo_camera()
				_j.mira_roteirizada = _j.global_position + Vector3(8, 0, 0)
			if t == 150:
				var d: Vector3 = (_j.camera.global_position - _j._alvo_camera()) - _partida
				_checar("a câmera se adianta para o cursor", absf(d.x - 8.0 * _j.CAMERA_ADIANTA) < 0.2 and absf(d.z) < 0.1, str(d))
				_j.mira_roteirizada = null
				_j._morrer()
			if t > 151:
				print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
				quit(0 if _falhas == 0 else 1)
	return false
