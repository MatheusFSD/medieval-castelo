extends SceneTree
## PASSO 0 — grava em _cache/ossos.json quanto cada osso do herói saiu do repouso, em todas as poses
## dos clipes do jogo (com a torção da cintura do andar com escudo, feita pelo próprio Jogador).
##
##   godot --headless --path . --script res://tools/armadura/exportar_poses.gd
##
## As poses saem do Godot, e não dos GLBs da UAL como antes, porque agora o herói toca os clipes
## convertidos para o esqueleto Mixamo: assim a armadura é medida exatamente no que o jogo mostra.

const DESTINO := "res://tools/armadura/_cache/ossos.json"
const PASSO := 1.0 / 15.0                       # s entre duas poses
const COM_TORCAO := ["Guarda_Frente", "Guarda_Esq", "Guarda_Dir"]   # os que player.gd toca com a cintura torcida
const TORCOES := [-0.96, -0.5, 0.5, 0.96]       # rad (o pior caso é a diagonal, em _animar_passo_guarda)

var _poses := []


func _initialize() -> void:
	_rodar()


func _rodar() -> void:
	var j = load("res://scripts/player.gd").new()   # em tempo de execução: usa o autoload Jogo
	root.add_child(j)
	await process_frame                             # o _ready dele monta o modelo
	j.set_process(false)
	j.set_physics_process(false)
	j.modelo.rotation = Vector3.ZERO
	var esq: Skeleton3D = j._esqueleto
	var anim: AnimationPlayer = j.anim
	var nomes := []
	for i in esq.get_bone_count():
		nomes.append(esq.get_bone_name(i))
	for caminho in anim.get_animation_list():
		var clipe := String(caminho).get_slice("/", 1)
		var dura := anim.get_animation(caminho).length
		anim.play(caminho)
		for q in int(dura / PASSO) + 1:
			anim.seek(q * PASSO, true)
			_gravar(esq, clipe)
			if COM_TORCAO.has(clipe) and q % 2 == 0:
				for angulo in TORCOES:
					j._aplicar_torcao(angulo)
					_gravar(esq, clipe + "+torcao")
					j._desfazer_torcao()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DESTINO.get_base_dir()))
	var arq := FileAccess.open(DESTINO, FileAccess.WRITE)
	arq.store_string(JSON.stringify({"ossos": nomes, "poses": _poses}))
	arq.close()
	print("SALVO ", _poses.size(), " poses de ", nomes.size(), " ossos")
	quit()


## Por osso, as três linhas de (pose * repouso^-1), no espaço do modelo.
func _gravar(esq: Skeleton3D, clipe: String) -> void:
	esq.force_update_all_bone_transforms()
	var m := []
	for i in esq.get_bone_count():
		var t := esq.get_bone_global_pose(i) * esq.get_bone_global_rest(i).affine_inverse()
		for l in 3:
			for v in [t.basis.x[l], t.basis.y[l], t.basis.z[l], t.origin[l]]:
				m.append(snappedf(v, 0.000001))
	_poses.append({"clipe": clipe, "m": m})
