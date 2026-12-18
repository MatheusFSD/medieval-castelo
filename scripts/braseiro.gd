class_name Braseiro
extends Node3D
## Um braseiro posto na cena: a malha assada, o colisor e — o que importa — a LUZ.
##
## O asset sozinho não acende nada. A luz não vai dentro do `.res` de propósito: onde há fogo e
## quanto ele alcança é decisão de level design, não propriedade do modelo. Duas salas podem usar
## o mesmo braseiro com alcances muito diferentes.
##
## POR QUE ISTO EXISTE: até agora o castelo não tinha uma única fonte de luz pontual. A masmorra,
## a sala de tortura e a barbacã eram escuras por igual, e sem poça de luz quente não existe o
## contraste de Fear & Hunger — existe só um lugar cinza. E todo o relevo que o shader calcula
## some sob luz ambiente chapada: relevo precisa de luz com direção para aparecer.
##
## Uso:  Braseiro.por(raiz, Vector3(0, 0, 90))
##       Braseiro.por(raiz, pos, {"asset": "braseiro_02", "alcance": 7.0, "energia": 1.1})

## Sem sombra, de propósito: cada omni com sombra redesenha a cena seis vezes (mapa em cubo). Com
## um punhado de braseiros isso sozinho derruba o navegador, e o brilho do fogo não precisa dela.
const SOMBRA := false
const COR_FOGO := Color(1.0, 0.56, 0.22)
const ALCANCE := 8.5
const ENERGIA := 1.6
## Altura da luz acima da base: um palmo acima da brasa, senão o próprio cesto faz sombra de si.
const ALTURA_LUZ := 1.15

var _luz: OmniLight3D
var _energia := ENERGIA
var _fase := 0.0


## Põe um braseiro em `pos` (base no chão) e devolve o nó. `op`: asset, alcance, energia, cor, giro.
static func por(pai: Node3D, pos: Vector3, op := {}) -> Braseiro:
	var b := Braseiro.new()
	b.name = "Braseiro"
	b.position = pos
	b.rotation.y = deg_to_rad(float(op.get("giro", 0.0)))
	b._energia = float(op.get("energia", ENERGIA))
	b._fase = float(op.get("fase", pos.x * 1.7 + pos.z * 0.9))
	pai.add_child(b)
	var asset: AssetProc = BibliotecaProc.carregar("objetos", String(op.get("asset", "braseiro_01")))
	if asset != null:
		var visual := BibliotecaProc.instanciar(asset)
		b.add_child(visual)
		if asset.colisor != null:
			var corpo := StaticBody3D.new()
			corpo.name = "Solido"
			b.add_child(corpo)
			var col := CollisionShape3D.new()
			col.shape = asset.colisor
			corpo.add_child(col)
	b._luz = OmniLight3D.new()
	b._luz.name = "Luz"
	b._luz.position = Vector3(0, ALTURA_LUZ, 0)
	b._luz.light_color = op.get("cor", COR_FOGO)
	b._luz.light_energy = b._energia
	b._luz.omni_range = float(op.get("alcance", ALCANCE))
	b._luz.omni_attenuation = 1.6          # cai rápido: a poça de luz tem que ter beirada
	b._luz.shadow_enabled = SOMBRA
	b.add_child(b._luz)
	return b


## O tremor. Três senos de período primo entre si, para o olho não achar o laço: uma oscilação só
## lê como pulso de máquina, e três que nunca repetem leem como chama.
func _process(delta: float) -> void:
	_fase += delta
	var t := _fase
	var tremor := sin(t * 7.3) * 0.055 + sin(t * 11.9) * 0.035 + sin(t * 3.1) * 0.045
	_luz.light_energy = _energia * (1.0 + tremor)
