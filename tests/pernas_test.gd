extends SceneTree
## Com o escudo erguido, as pernas andam na direção do movimento (passo lateral, de ré, e cintura
## torcida nas diagonais) enquanto o peito continua na mira. Mede a linha dos ombros e o caminho do pé.
##
## godot --headless --path . --script res://tests/pernas_test.gd

var _frames := 0
var _main: Node
var _falhas := 0
var _ombros0 := 0.0
var _faixa_min := Vector3(1e9, 1e9, 1e9)
var _faixa_max := Vector3(-1e9, -1e9, -1e9)
var _faixa_parado := 0.0


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _yaw_linha(sk: Skeleton3D, a: String, b: String) -> float:
	var pa := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(a))).origin
	var pb := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))).origin
	var v := pa - pb
	return atan2(v.x, v.z)


func _process(_delta: float) -> bool:
	_frames += 1
	var j = _main.jogador
	if _frames == 3:
		_main._iniciar_partida()
		j.set_physics_process(false)   # o teste conduz o estado à mão
	if _frames >= 5:
		j.estado = "livre"
		j.bloqueando = true
		j._virar_para(PI, 1.0)          # olhando para -Z (a mira)
		# Fase A (até o frame 40): parado com a guarda. Fase B: andando de lado (+X) a 1,4 m/s.
		j.velocity = Vector3(1.4, 0, 0) if _frames > 40 else Vector3.ZERO
		j._atualizar_animacao_base()
	var sk: Skeleton3D = j._esqueleto
	if _frames == 40:
		_ombros0 = _yaw_linha(sk, "mixamorig_LeftArm", "mixamorig_RightArm")
		_checar("parado com escudo toca a guarda", j.anim.current_animation == "espada/Guarda", j.anim.current_animation)
	# Posição do pé esquerdo relativa ao quadril, no mundo: acumula a faixa de cada eixo.
	# Fase parada (frames 20 a 40) e fase andando (frames 70 a 130).
	if (_frames >= 20 and _frames <= 40) or (_frames > 70 and _frames < 130):
		var pe := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_LeftFoot"))).origin
		var quadril_pos := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_Hips"))).origin
		var rel := pe - quadril_pos
		_faixa_min = Vector3(minf(_faixa_min.x, rel.x), minf(_faixa_min.y, rel.y), minf(_faixa_min.z, rel.z))
		_faixa_max = Vector3(maxf(_faixa_max.x, rel.x), maxf(_faixa_max.y, rel.y), maxf(_faixa_max.z, rel.z))
	if _frames == 41:
		var f := _faixa_max - _faixa_min
		_faixa_parado = maxf(f.x, maxf(f.y, f.z))
		_faixa_min = Vector3(1e9, 1e9, 1e9)
		_faixa_max = Vector3(-1e9, -1e9, -1e9)
	if _frames == 130:
		var ombros := _yaw_linha(sk, "mixamorig_LeftArm", "mixamorig_RightArm")
		var giro_ombros := wrapf(ombros - _ombros0, -PI, PI)
		# Olhando para -Z, +X é a direita dele.
		_checar("para a direita toca o passo lateral direito", j.anim.current_animation == "espada/Guarda_Dir", j.anim.current_animation)
		var fa := _faixa_max - _faixa_min
		var faixa_andando := maxf(fa.x, maxf(fa.y, fa.z))
		_checar("o pé se move (pernas não ficam paradas)", faixa_andando > 0.25 and faixa_andando > _faixa_parado * 4.0, "andando %.2f m, parado %.2f m" % [faixa_andando, _faixa_parado])
		_checar("o pé anda de lado, na direção do movimento", fa.x > fa.z * 2.0, "x %.2f m, z %.2f m" % [fa.x, fa.z])
		_checar("passo lateral puro não torce a cintura", absf(j._torcao_alvo) < 0.1, "alvo %.2f" % j._torcao_alvo)
		_checar("peito continua na mira", absf(giro_ombros) < 0.35, "giro dos ombros %.2f rad" % giro_ombros)
		j.velocity = Vector3(-1.4, 0, 0)
		j._atualizar_animacao_base()
		_checar("para a esquerda toca o passo lateral esquerdo", j.anim.current_animation == "espada/Guarda_Esq", j.anim.current_animation)
		# Diagonal (frente-esquerda): a cintura torce o que falta para o clipe.
		j.velocity = Vector3(-1.0, 0, -1.0)
		j._atualizar_animacao_base()
		_checar("na diagonal a cintura completa a direção", absf(absf(j._torcao_alvo) - PI * 0.25) < 0.05, "alvo %.2f" % j._torcao_alvo)
		# Para trás: a mira para -Z e o movimento para +Z
		j.velocity = Vector3(0, 0, 1.4)
		j._atualizar_animacao_base()
		_checar("de costas toca o passo comum ao contrário", j.anim.current_animation == "espada/Guarda_Frente" and j.anim.speed_scale < 0.0, "speed_scale %.2f" % j.anim.speed_scale)
		_checar("de costas o quadril não gira para trás", absf(j._torcao_alvo) < 0.3, "alvo %.2f" % j._torcao_alvo)
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
