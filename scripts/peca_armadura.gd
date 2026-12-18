class_name PecaArmadura
extends Area3D
## Peça de armadura caída no chão. Gira devagar e pulsa um brilho para chamar o olho; quando o
## jogador encosta, ele veste (Jogador.vestir) e a peça some. Se ele já veste uma igual, fica onde está.
##
##   var p := PecaArmadura.criar("peitoral")
##   p.position = Vector3(2, 0, 120)
##   add_child(p)

const ALTURA := 0.55           # metros acima do chão (centro da peça)
const TAMANHO := 0.75          # a peça é encolhida/aumentada para caber nisto (maior lado, metros)
const GIRO := 0.9              # rad/s
const FLUTUAR := 0.06          # amplitude do sobe e desce
const BRILHO_MIN := 0.05
const BRILHO_MAX := 0.35

@export var item := "peitoral"
var _visual: Node3D
var _material: ShaderMaterial
var _t := 0.0


static func criar(qual: String) -> PecaArmadura:
	var p := PecaArmadura.new()
	p.item = qual
	return p


func _ready() -> void:
	name = "Peca_" + item
	collision_layer = 0
	collision_mask = 2            # só o jogador (camada 2)
	monitoring = true
	var forma := CollisionShape3D.new()
	var esfera := SphereShape3D.new()
	esfera.radius = 0.75
	forma.shape = esfera
	forma.position.y = ALTURA
	add_child(forma)
	_material = Armadura.criar_material()
	var pecas := Armadura.modelo_solto(item, _material)
	# centraliza e ajusta o tamanho: o elmo está a 1,7 m de altura no corpo, as grevas perto do chão
	var caixa := AABB()
	var primeira := true
	for mi in pecas.get_children():
		var c: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
		caixa = c if primeira else caixa.merge(c)
		primeira = false
	var escala := clampf(TAMANHO / maxf(caixa.get_longest_axis_size(), 0.01), 0.6, 1.4)
	_visual = Node3D.new()
	_visual.position.y = ALTURA
	add_child(_visual)
	pecas.scale = Vector3.ONE * escala
	pecas.position = -caixa.get_center() * escala
	_visual.add_child(pecas)
	var rotulo := Label3D.new()
	rotulo.text = Armadura.ITENS[item]["nome"]
	rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rotulo.pixel_size = 0.004
	rotulo.font_size = 40
	rotulo.outline_size = 10
	rotulo.modulate = Color(0.93, 0.86, 0.68)
	rotulo.position.y = ALTURA + TAMANHO * 0.5 + 0.25
	rotulo.no_depth_test = true
	add_child(rotulo)
	body_entered.connect(_ao_encostar)


func _process(delta: float) -> void:
	_t += delta
	_visual.rotation.y += GIRO * delta
	_visual.position.y = ALTURA + sin(_t * 2.0) * FLUTUAR
	_material.set_shader_parameter("brilho", lerpf(BRILHO_MIN, BRILHO_MAX, 0.5 + 0.5 * sin(_t * 3.0)))


func _ao_encostar(corpo: Node3D) -> void:
	if corpo is Jogador and (corpo as Jogador).vestir(item):
		queue_free()
