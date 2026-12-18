extends SceneTree
## Teste de fumaça do jogo: monta a cena principal, confere ossos, clipes,
## espada/escudo presos à mão, famintos e um golpe real.
##
## godot --headless --path . --script res://tests/smoke_test.gd

var _frames := 0
var _main: Node
var _falhas := 0


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3 and _main.get("jogador") == null:
		_checar("cena principal carregou (jogador existe)", false)
		quit(1)
		return false
	if _frames == 3:
		var j = _main.jogador
		_checar("jogador criado", j != null)
		var anim: AnimationPlayer = j.anim
		_checar("AnimationPlayer do herói", anim != null)
		if anim:
			_checar("biblioteca de combate carregada", anim.has_animation("combate/Sword_Regular_A"),
				str(anim.get_animation_list().size()) + " clipes")
			_checar("clipe de escudo", anim.has_animation("espada/Guarda"))
		var esq: Skeleton3D = j.modelo.find_children("*", "Skeleton3D", true, false)[0]
		print("Ossos do esqueleto: ", esq.get_bone_count(), " ex.: ", esq.get_bone_name(0), ", ", esq.get_bone_name(min(20, esq.get_bone_count() - 1)))
		_checar("espada presa à mão", j.espada_no != null, str(j.espada_no.bone_name) if j.espada_no else "")
		_checar("escudo preso ao antebraço", j.escudo_no != null, str(j.escudo_no.bone_name) if j.escudo_no else "")
		var famintos := get_nodes_in_group("famintos")
		_checar("seis famintos na praça", famintos.size() == 6, str(famintos.size()))
	if _frames == 20:
		var j = _main.jogador
		# Simula a tecla de golpe e confere que o estado de ataque começou
		j.set_physics_process(true)
		j._golpe_do_combo()
		_checar("golpe muda o estado para ataque", j.estado == "ataque", j.estado)
		_checar("duração do golpe lida do clipe", j.duracao_estado > 0.2, str(j.duracao_estado))
	if _frames == 40:
		var j = _main.jogador
		# Dano direto: escudo baixo recebe dano total; escudo erguido reduz
		var vida_antes: float = j.vida
		j.receber_dano(10.0, j.global_position + Vector3(0, 0, 3), 0.0)
		_checar("dano sem bloqueio reduz vida", j.vida < vida_antes, "%.1f -> %.1f" % [vida_antes, j.vida])
		j.estado = "livre"
		j.bloqueando = true
		j.direcao_olhar = 0.0
		var vida_bloq: float = j.vida
		j.receber_dano(10.0, j.global_position + Vector3(0, 0, 3), 0.0)
		var perdida: float = vida_bloq - j.vida
		_checar("escudo reduz o dano", perdida < 10.0 * 0.5, "perdeu %.2f" % perdida)
		j.bloqueando = false
	if _frames == 60:
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
