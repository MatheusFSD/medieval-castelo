extends SceneTree
## O cadáver cai mole (Ragdoll), deita no chão, não o atravessa e vira estátua depois de um tempo.
##
## godot --headless --path . --script res://tests/cadaver_test.gd

var _frames := 0
var _main: Node
var _falhas := 0
var _e
var _quadril := Vector3.ZERO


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
		_e = get_nodes_in_group("famintos")[0]
		_e.global_position = Vector3(0, Terreno.altura_em(0.0, 24.5) + 0.05, 24.5)
	if _frames == 8:
		_e.receber_golpe(100.0, Vector3.ZERO, true, Vector3(0, 0, -1))
		_checar("o inimigo morreu", _e.morto)
		_checar("morto não é mais alvo nem bloqueia", _e.collision_layer == 0)
	if _frames == 300:
		var q: Vector3 = _e.centro()
		var alto := q.y - Terreno.altura_em(q.x, q.z)
		_checar("o quadril deitou sobre o chão", alto > 0.03 and alto < 0.35, "%.3f m" % alto)
		_checar("o golpe o levou na direção certa", q.z < 24.3 and q.z > 20.0, "z = %.2f" % q.z)
		_checar("este nó não gasta mais física", not _e.is_physics_processing())
		_quadril = q
	# Espera pela física, não por quadros: sem janela, os quadros correm mais que ela.
	if _frames > 300 and (not _e.ragdoll.vivo or _frames > 5000):
		var sk = _e.corpo.skeleton
		var q: Vector3 = _e.centro()
		_checar("virou estátua: nenhum corpo físico", not _e.ragdoll.vivo and sk.get_node_or_null("Ragdoll") == null)
		_checar("a estátua ficou onde a física a deixou", q.distance_to(_quadril) < 0.15, "%.3f m" % q.distance_to(_quadril))
		var cabeca: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_Head")).origin
		_checar("e deitada", cabeca.y - Terreno.altura_em(cabeca.x, cabeca.z) < 0.5, "cabeça a %.2f m" % (cabeca.y - Terreno.altura_em(cabeca.x, cabeca.z)))
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
