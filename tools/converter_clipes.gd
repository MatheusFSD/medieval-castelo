extends SceneTree
## Passa os clipes de combate do esqueleto RioRig (o da UAL) para o esqueleto Mixamo do corpo novo
## (assets/characters/hero.glb, trazido de "fall guys round 6"). Saem duas bibliotecas: a do herói e a
## dos famintos, que têm o mesmo corpo e outro jeito de andar.
##
##   godot --headless --path . --script res://tools/converter_clipes.gd
##
## Rode de novo se combate_clips.res (tools/extract_clips.gd) ou o esqueleto do herói mudarem.
## Também imprime as empunhaduras da espada e do escudo no espaço da mão nova (scripts/player.gd).

const Redirecionar := preload("res://tools/redirecionar.gd")
## O herói antigo: só o esqueleto dele interessa, é o repouso a partir do qual os clipes foram feitos.
const FONTE := "res://tools/heroi/hero_riorig.glb"
const ALVO := "res://assets/characters/hero.glb"
const ENCAIXE := "res://tools/heroi/encaixe_rio.json"     # usamos só a tabela de nomes dos ossos
const ORIGEM := "res://assets/animations/combate_clips.res"
const DESTINO := "res://assets/animations/combate_clips_mixamo.res"
const CAMINHO_ALVO := "Mixamo/Skeleton3D"
const SO_DOS_FAMINTOS := "Zombie_"                        # prefixo dos clipes que o herói não toca
const DESTINO_FAMINTOS := "res://assets/animations/faminto_clips_mixamo.res"
## Só o que o faminto toca (scripts/enemy.gd): biblioteca pequena para carregar.
const CLIPES_FAMINTOS := ["Zombie_Idle_Loop", "Zombie_Walk_Fwd_Loop", "Zombie_Scratch", "Hit_Chest", "Hit_Head", "Death01"]

const CORRIDA := "res://assets/animations/espada_escudo.res"     # de tools/importar_mixamo.gd: rode aquela antes
const VEL_PASSO_ZUMBI := 1.0                              # m/s do pé no chão em Zombie_Walk_Fwd_Loop (medido)

## Empunhaduras como eram na mão do RioRig (hand_r / hand_l).
const ESPADA_RIO := Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(-0.025, 0.085, -0.05))
const ESCUDO_RIO := Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(-0.09, -0.12, 0.0))


## Direto do arquivo, sem passar pela importação: tools/heroi fica fora do projeto (.gdignore).
func _abrir(caminho: String) -> Node:
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(caminho), estado) != OK:
		push_error("Não foi possível ler " + caminho)
		return null
	return doc.generate_scene(estado)


func _initialize() -> void:
	var cena_f := _abrir(FONTE)
	var cena_a := _abrir(ALVO)
	var fonte := Redirecionar.Esqueleto.new(cena_f.find_children("*", "Skeleton3D", true, false)[0])
	var alvo := Redirecionar.Esqueleto.new(cena_a.find_children("*", "Skeleton3D", true, false)[0])
	var nomes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ENCAIXE)).mixamo_para_ual
	var mapa := {}
	var encaixe := {}
	for mixamo: String in nomes:
		mapa[mixamo.replace(":", "_")] = nomes[mixamo]
		# Os dois repousos são T-pose com o pé no chão: repouso corresponde a repouso, sem giro extra.
		encaixe[nomes[mixamo]] = Quaternion()
	var origem := load(ORIGEM) as AnimationLibrary
	var nova := AnimationLibrary.new()
	var famintos := AnimationLibrary.new()
	for clipe in origem.get_animation_list():
		var convertido: Animation = Redirecionar.converter(origem.get_animation(clipe), fonte, alvo, mapa,
			encaixe, "mixamorig_Hips", "pelvis", CAMINHO_ALVO)
		if not String(clipe).begins_with(SO_DOS_FAMINTOS):
			nova.add_animation(clipe, convertido)
		if String(clipe) in CLIPES_FAMINTOS:
			famintos.add_animation(clipe, convertido)
	# O pacote não tem zumbi correndo: pernas da corrida do herói (a 2,7 m/s ela sai lenta e pesada, que
	# é o que se quer) e tronco da caminhada de zumbi.
	famintos.get_animation("Zombie_Walk_Fwd_Loop").set_meta("velocidade", VEL_PASSO_ZUMBI)
	famintos.add_animation("Zombie_Run_Loop", Redirecionar.misturar((load(CORRIDA) as AnimationLibrary).get_animation("Correr"),
		famintos.get_animation("Zombie_Walk_Fwd_Loop"), CAMINHO_ALVO, "mixamorig_Hips", "mixamorig_Spine"))
	var erro := ResourceSaver.save(nova, DESTINO)
	print("CONVERTIDOS ", nova.get_animation_list().size(), " -> ", DESTINO, " erro=", erro)
	var erro_f := ResourceSaver.save(famintos, DESTINO_FAMINTOS, ResourceSaver.FLAG_COMPRESS)
	print("CONVERTIDOS ", famintos.get_animation_list().size(), " -> ", DESTINO_FAMINTOS, " erro=", erro_f)
	_imprimir_empunhadura("espada", fonte, alvo, "hand_r", "mixamorig_RightHand", ESPADA_RIO)
	_imprimir_empunhadura("escudo", fonte, alvo, "hand_l", "mixamorig_LeftHand", ESCUDO_RIO)
	cena_f.free()
	cena_a.free()
	quit(0 if erro == OK and erro_f == OK else 1)


## O osso novo faz no mundo o mesmo giro que o antigo a partir do repouso, então a mesma arma no
## mesmo lugar da mão é: repouso_novo^-1 * repouso_antigo * empunhadura_antiga (a partir do punho).
func _imprimir_empunhadura(nome: String, fonte, alvo, osso_f: String, osso_a: String, t: Transform3D) -> void:
	var rf := Basis(fonte.giro_repouso(fonte.no.find_bone(osso_f)))
	var ra := Basis(alvo.giro_repouso(alvo.no.find_bone(osso_a)))
	var m := ra.inverse() * rf
	var b := m * t.basis
	print(nome, ": Basis(", b.x, ", ", b.y, ", ", b.z, ") origem ", m * t.origin, "  giro RioRig->Mixamo ", m)
