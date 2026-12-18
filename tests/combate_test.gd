extends SceneTree
## Teste de combate: golpe real acerta um faminto à frente, a morte remove o
## inimigo do grupo e o portão abre quando todos caem.
##
## godot --headless --path . --script res://tests/combate_test.gd

var _frames := 0
var _main: Node
var _falhas := 0
var _cabeca
var _meio
var _inicio_gore := 0
var _fim := false


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_main._iniciar_partida()
		var j = _main.jogador
		var e = get_nodes_in_group("famintos")[0]
		# Coloca um faminto a 1,2 m à frente do jogador (frente = -Z quando olha para o portão)
		e.global_position = j.global_position + Vector3(0, 0, -1.2)
		e.set_physics_process(false)
		j.direcao_olhar = PI
		j.estado = "livre"
		j._mudar("ataque", 0.0)
		j.duracao_estado = 1.0
		j.tempo_estado = 0.3
		j._golpear(false)
		_checar("golpe acerta faminto à frente", e.vida < 60.0, "vida %.1f" % e.vida)
		var atras = get_nodes_in_group("famintos")[1]
		atras.global_position = j.global_position + Vector3(0, 0, 1.5)
		atras.set_physics_process(false)
		var vida_atras: float = atras.vida
		j._ja_acertou.clear()
		j._golpear(false)
		_checar("faminto atrás não é atingido", atras.vida == vida_atras)
	if _frames == 10:
		var vivos := get_nodes_in_group("famintos")
		var gore: Node = get_first_node_in_group("gore")
		var antes := gore.get_child_count()
		# Dois com gore forçado: cabeça arrancada e corte ao meio
		_cabeca = vivos[0]
		_meio = vivos[1]
		_cabeca.set_physics_process(false)
		_meio.set_physics_process(false)
		_cabeca.vida = 0.0
		_cabeca._morrer("head", Vector3(0, 0, -1))
		_meio._morrer("half", Vector3(0, 0, -1))
		_checar("cabeça arrancada vira pedaço solto", _cabeca.corpo.removed.has("head"))
		var cabecas := 0
		for filho in gore.get_children():
			if String(filho.name).begins_with("Detached_head"):
				cabecas += 1
		_checar("decapitação: a cabeça sai inteira, sem explodir", cabecas == 1, "%d pedaço(s)" % cabecas)
		_checar("corte ao meio solta a parte de cima", _meio.corpo.removed.has("half"))
		_checar("pedaços e sangue no nó de gore", gore.get_child_count() > antes, "%d -> %d" % [antes, gore.get_child_count()])
		for e in get_nodes_in_group("famintos"):
			e.set_physics_process(false)
			e.receber_golpe(100.0, Vector3.ZERO, true, Vector3(0, 0, -1))
		_checar("famintos mortos saem do grupo", get_nodes_in_group("famintos").size() == 0,
			"restantes=%d abates=%d" % [get_nodes_in_group("famintos").size(), root.get_node("/root/Jogo").abates])
	if _frames == 10:
		_inicio_gore = Time.get_ticks_msec()
	if _frames == 30:
		_checar("quem morre inteiro vira corpo mole; o cortado ao meio, não", _cabeca.ragdoll != null and _cabeca.ragdoll.vivo and _meio.ragdoll == null)
	if _frames > 30 and not _fim and Time.get_ticks_msec() - _inicio_gore > 2500:
		_fim = true
		_checar("pernas do cortado ao meio caem (Death01)", _meio.anim.assigned_animation == "combate/Death01", _meio.anim.assigned_animation)
		var pousados := 0
		for p in get_first_node_in_group("gore")._pedacos:
			if p.membro and p.pousou:
				pousados += 1
		_checar("membros pousam no chão", pousados > 0, str(pousados))
		_checar("portão abre quando a praça fica vazia", _main._portao_aberto)
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
