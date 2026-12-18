class_name CorpoHeroi
extends RefCounted
## O corpo do camponês e dos famintos, que foram camponeses: modelo, esqueleto e clipes. Tudo o que
## depende de NOME DE OSSO mora aqui.
##
## O modelo (hero.glb) veio de "fall guys round 6": o Character_01 no esqueleto Mixamo
## (mixamorig_*), com a UV projetada do herói antigo, então os mapas de detalhe e de regiões do
## camponês servem nele sem mudar um pixel. Os clipes da UAL foram feitos para outro esqueleto (RioRig)
## e chegam aqui convertidos por tools/converter_clipes.gd.
##
## O que ele veste não é assunto daqui: cor e cabelo são de Aparencia, placas são de Armadura.
##
##   var modelo := CorpoHeroi.criar()
##   Aparencia.aplicar(modelo, Aparencia.sortear())
##   var anim := CorpoHeroi.animador(modelo)
##   anim.play(CorpoHeroi.caminho(anim, "Parado"))

const MODELO := preload("res://assets/characters/hero.glb")
const COMBATE := "res://assets/animations/combate_clips_mixamo.res"
const CLIPS := "combate/"
## Espada e escudo do Mixamo (tools/importar_mixamo.gd): é o que o herói usa quase sempre. A
## biblioteca de combate cobre o que o pacote não tem (rolamento, empurrão de escudo).
const ESPADA_ESCUDO := "res://assets/animations/espada_escudo.res"
const CLIPS_ESPADA := "espada/"

## O que o faminto toca, e só isso: cada um carrega a biblioteca dele, não a do herói.
const CLIPS_FAMINTO := "res://assets/animations/faminto_clips_mixamo.res"

const QUADRIL := "mixamorig_Hips"
const CABECA := "mixamorig_Head"
const MAO_DIREITA := "mixamorig_RightHand"
const MAO_ESQUERDA := "mixamorig_LeftHand"
const ANTEBRACO_ESQUERDO := "mixamorig_LeftForeArm"
## As três vértebras e quanto da torção da cintura cada uma devolve (soma 1).
const COLUNA := {"mixamorig_Spine": 0.3, "mixamorig_Spine1": 0.35, "mixamorig_Spine2": 0.35}
## Da cintura para baixo: o que vem do andar quando o tronco está na guarda.
const PERNAS := ["UpLeg", "Leg", "Foot", "ToeBase", "Toe_End"]


## Modelo novo, já com AnimationPlayer e os clipes de combate. O GLB vem sem animação nenhuma,
## então o Godot não cria o AnimationPlayer dele.
static func criar() -> Node3D:
	return _criar({CLIPS: COMBATE, CLIPS_ESPADA: ESPADA_ESCUDO})


static func criar_faminto() -> Node3D:
	return _criar({CLIPS: CLIPS_FAMINTO})


static func _criar(bibliotecas: Dictionary) -> Node3D:
	var modelo := MODELO.instantiate() as Node3D
	var anim := AnimationPlayer.new()
	anim.name = "AnimationPlayer"
	modelo.add_child(anim)
	anim.root_node = NodePath("..")
	for prefixo: String in bibliotecas:
		anim.add_animation_library(prefixo.trim_suffix("/"), load(bibliotecas[prefixo]))
	return modelo


## Nome completo do clipe, seja de que biblioteca for (a de espada e escudo vem primeiro).
static func caminho(anim: AnimationPlayer, clipe: String) -> String:
	return CLIPS_ESPADA + clipe if anim.has_animation(CLIPS_ESPADA + clipe) else CLIPS + clipe


static func esqueleto(modelo: Node) -> Skeleton3D:
	return modelo.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


static func animador(modelo: Node) -> AnimationPlayer:
	return modelo.get_node("AnimationPlayer") as AnimationPlayer


static func osso_inferior(nome: String) -> bool:
	if nome == QUADRIL:
		return true
	for parte in PERNAS:
		if nome.ends_with("Left" + parte) or nome.ends_with("Right" + parte):
			return true
	return false
