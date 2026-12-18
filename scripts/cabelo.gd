class_name Cabelo
extends RefCounted
## Cortes de cabelo em 3D, modelados para a cabeça do herói (assets/characters/cabelos.glb, de
## "fall guys round 6"). O corte é mais uma peça que a Aparencia manda vestir: uma malha pendurada
## no osso da cabeça, com a cor de cabelo da família.
##
## Careca e raspado não têm malha: são só o couro cabeludo, que o shader do corpo pinta mais ou
## menos conforme COURO.
##
##   Cabelo.vestir(esqueleto, aparencia)       # Aparencia.aplicar já faz isto
##   Cabelo.cobrir(esqueleto, true)            # elmo: esconde a malha (Armadura já faz isto)

const MODELO := preload("res://assets/characters/cabelos.glb")
const SHADER := preload("res://shaders/cabelo.gdshader")
const NOME_NO := "Cabelo"

# --- Ajuste à vontade ----------------------------------------------------------------------------
## Peso de cada corte no sorteio (não precisa somar 1). Para tirar um do jogo, ponha 0.
const CORTES := {"careca": 0.07, "raspado": 0.13, "lateral": 0.13, "topete": 0.14, "franja": 0.11,
	"cacheado": 0.10, "afro": 0.08, "espetado": 0.10, "moicano": 0.05, "coque": 0.09}
## Quem saiu grisalho fica careca ou raspado com mais frequência: soma-se aos pesos acima.
const CORTES_GRISALHO := {"careca": 0.3, "raspado": 0.15}
## Tira de couro que prende o coque.
const COR_TIRA := Color("4a3020")

## Quanto do couro cabeludo aparece como cabelo: [no alto, dos lados e atrás]. Sem o corte aqui: 1.
const COURO := {"careca": [0.0, 0.0], "raspado": [0.62, 0.62], "moicano": [0.3, 0.3]}
const COROA_GRISALHA := 0.85     # o careca grisalho ainda tem cabelo dos lados

static var _malhas: Dictionary = {}


static func sortear(rng: RandomNumberGenerator, grisalho: bool) -> String:
	var pesos := CORTES.duplicate()
	if grisalho:
		for corte in CORTES_GRISALHO:
			pesos[corte] += CORTES_GRISALHO[corte]
	var total := 0.0
	for corte in pesos:
		total += pesos[corte]
	var sorteio := rng.randf() * total
	for corte in pesos:
		sorteio -= pesos[corte]
		if sorteio < 0.0:
			return corte
	return pesos.keys()[-1]


## Malha do corte, ou null se ele não tem (careca, raspado). Lidas do GLB uma vez só.
static func malha(corte: String) -> Mesh:
	if _malhas.is_empty():
		var cena := MODELO.instantiate()
		for no in cena.find_children("*", "MeshInstance3D", true, false):
			_malhas[String(no.name)] = (no as MeshInstance3D).mesh
		cena.free()
	return _malhas.get(corte, null)


## Couro cabeludo no material do corpo.
static func pintar_couro(material_corpo: ShaderMaterial, ap: Dictionary) -> void:
	var corte: String = ap.get("corte", "raspado")
	var couro: Array = (COURO.get(corte, [1.0, 1.0]) as Array).duplicate()
	if corte == "careca" and ap["cabelo"] == Aparencia.CABELO_GRISALHO:
		couro[1] = COROA_GRISALHA
	material_corpo.set_shader_parameter("couro_alto", couro[0])
	material_corpo.set_shader_parameter("couro_lados", couro[1])


## Pendura o corte da aparência na cabeça (troca o que houver). Devolve o nó, ou null sem malha.
static func vestir(esqueleto: Skeleton3D, ap: Dictionary) -> Node3D:
	var antigo := esqueleto.get_node_or_null(NOME_NO)
	if antigo != null:
		esqueleto.remove_child(antigo)
		antigo.queue_free()
	var m := malha(ap.get("corte", "raspado"))
	if m == null:
		return null
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("textura_detalhe", Aparencia.TEXTURA_DETALHE)
	material.set_shader_parameter("cor_cabelo", ap["cabelo"])
	material.set_shader_parameter("cor_tira", COR_TIRA)
	var apoio := BoneAttachment3D.new()
	apoio.name = NOME_NO
	apoio.bone_name = CorpoHeroi.CABECA
	esqueleto.add_child(apoio)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	# A malha está no espaço do corpo em repouso; o apoio, no do osso.
	mi.transform = esqueleto.get_bone_global_rest(esqueleto.find_bone(CorpoHeroi.CABECA)).affine_inverse()
	apoio.add_child(mi)
	apoio.visible = not esqueleto.get_meta("cabelo_coberto", false)
	return apoio


## Cabeça coberta: a malha do cabelo some (o volume furaria o elmo) e fica só o couro pintado.
static func cobrir(esqueleto: Skeleton3D, coberto: bool) -> void:
	esqueleto.set_meta("cabelo_coberto", coberto)
	var no := esqueleto.get_node_or_null(NOME_NO) as Node3D
	if no != null:
		no.visible = not coberto
