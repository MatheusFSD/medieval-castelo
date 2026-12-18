extends SceneTree
## Captura quadros reais (requer janela, não headless) logo depois de cada tipo de golpe, para ver o
## flash branco, a parada, o empurrão, o número de dano, o zoom e o tremor.
##
## godot --path . --script res://tests/capture_juice.gd -- <pasta_de_saida>
##
## Três eventos, cada um num faminto isolado: golpe comum (24), golpe pesado que NÃO derruba (46) e golpe
## comum que derruba. Cada um salva os quadros nos deslocamentos de DEPOIS (quadros após o impacto).
## Atenção: salvar o PNG leva dezenas de ms, então "+3 quadros" aqui é mais tempo real que no jogo.

const DEPOIS := [1, 3, 6, 10, 15, 22, 32, 48]
const EVENTOS := [100, 220, 340]     # quadro em que cada golpe é dado
const LONGE := Vector3(-28, 0, -28)

var _frames := 0
var _main: Node
var _saida := ""
var _a: Node       # alvo dos eventos 1 e 3
var _b: Node       # alvo do evento 2


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://"
	DirAccess.make_dir_recursive_absolute(_saida)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	get_root().size = Vector2i(1280, 720)


func _salvar(nome: String) -> void:
	root.get_texture().get_image().save_png(_saida.path_join(nome))
	print("CAPTURA ", nome)


func _colocar(e: Node, deslocamento: Vector3) -> void:
	var p: Vector3 = _main.jogador.global_position + deslocamento
	e.global_position = Vector3(p.x, Terreno.altura_em(p.x, p.z) + 0.05, p.z)
	e.velocity = Vector3.ZERO


func _golpe(j: Node, pesado: bool) -> void:
	j.estado = "livre"
	if pesado:
		j._iniciar_golpe(j.PESADO.clipe, j.PESADO.inicio, j.PESADO.fim, 0.0, true)
	else:
		j._golpe_do_combo()
	j._golpear(pesado)     # o acerto sai já, no quadro do evento; _ja_acertou evita o segundo


func _process(_delta: float) -> bool:
	_frames += 1
	var j = _main.jogador
	if _frames == 20:
		_main._iniciar_partida()
		for i in 4:
			_main.hud.confirmar()
		j._virar_para(PI, 1.0)
		var vivos := get_nodes_in_group("famintos")
		for k in vivos.size():
			vivos[k]._recarga = 99.0           # ninguém ataca durante a captura
			vivos[k].set_physics_process(true)
			_colocar(vivos[k], LONGE + Vector3(k * 4.0, 0, 0))
		_a = vivos[0]
		_b = vivos[1]
		root.get_node("/root/Jogo").dano_causado.connect(func(alvo, valor, letal):
			print("DANO quadro=%d alvo=%s valor=%d letal=%s" % [_frames, alvo.name, valor, letal]))
	# Mantém o jogador parado entre os golpes
	if _frames > 20 and _frames < EVENTOS[2] + 60:
		j.velocity = Vector3.ZERO
	# Prepara o alvo de cada evento um quadro antes. O estado do jogador é zerado para a janela de acerto
	# do golpe anterior (o pesado dura ~3 s) não atingir o alvo recém-colocado.
	if EVENTOS.has(_frames + 1):
		j.estado = "livre"
	if _frames == EVENTOS[0] - 1:
		_colocar(_a, Vector3(0, 0, -1.5))
	if _frames == EVENTOS[1] - 1:
		_colocar(_a, LONGE)
		_colocar(_b, Vector3(1.4, 0, -1.4))
		j._virar_para(atan2(1.4, -1.4), 1.0)
	if _frames == EVENTOS[2] - 1:
		_colocar(_b, LONGE + Vector3(4, 0, 0))
		_colocar(_a, Vector3(0, 0, -1.5))
		_a.vida = 20.0                       # este golpe derruba
		j._virar_para(PI, 1.0)
	for i in EVENTOS.size():
		if _frames == EVENTOS[i]:
			if i == 0:
				_salvar("a_antes.png")
			_golpe(j, i == 1)
		for d in DEPOIS:
			if _frames == EVENTOS[i] + d:
				_salvar("evento%d_%02d.png" % [i + 1, d])
	if _frames > EVENTOS[2] + 60:
		quit(0)
	return false
