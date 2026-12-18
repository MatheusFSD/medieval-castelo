class_name Armadura
extends RefCounted
## Peças de armadura que o camponês vai achando e vestindo ao longo do castelo.
##
## assets/armor/armadura.glb tem o mesmo esqueleto do herói (Mixamo) e uma malha por placa. Cada
## placa foi ajustada no Blender (tools/armadura/) para envolver o corpo em TODAS as poses dos clipes
## do jogo, inclusive a torção da cintura (player.gd): braços, pernas, elmo e ombreiras são placas
## rígidas presas a um osso; o peitoral usa os pesos do tronco e dobra junto com a coluna.
##
## Vestir é só pendurar as malhas da peça no Skeleton3D do personagem (a pele da malha liga os ossos
## pelo nome). Tirar é apagá-las.
##
## Uso:
##   var nos := Armadura.vestir(esqueleto, "peitoral", material)
##   Armadura.defesa(["peitoral", "elmo"])  # fração do dano que a armadura segura

const MODELO := preload("res://assets/armor/armadura.glb")
const SHADER := preload("res://shaders/armadura.gdshader")
const TEXTURA_DETALHE := preload("res://assets/armor/armadura_detalhe.png")
const TEXTURA_REGIOES := preload("res://assets/armor/armadura_regioes.png")

## Cada item que se pega no chão: nome para o jogador, malhas do GLB e quanto do dano segura.
## As defesas somam (todas vestidas: DEFESA_MAX). cobre_cabelo: a peça esconde o corte de cabelo.
const ITENS := {
	"elmo": {"nome": "Elmo", "malhas": ["Elmo"], "defesa": 0.08, "cobre_cabelo": true},
	"peitoral": {"nome": "Peitoral", "malhas": ["Peitoral"], "defesa": 0.18},
	"ombreiras": {"nome": "Ombreiras", "malhas": ["Ombreira_E", "Ombreira_D", "Bracal_E", "Bracal_D"], "defesa": 0.07},
	"bracadeiras": {"nome": "Braçadeiras", "malhas": ["Bracadeira_E", "Bracadeira_D"], "defesa": 0.05},
	"coxotes": {"nome": "Coxotes", "malhas": ["Coxote_E", "Coxote_D"], "defesa": 0.06},
	"grevas": {"nome": "Grevas e joelheiras", "malhas": ["Greva_E", "Greva_D", "Joelheira_E", "Joelheira_D"], "defesa": 0.06},
}
## Ordem de cima para baixo (só para listas e testes).
const ORDEM := ["elmo", "peitoral", "ombreiras", "bracadeiras", "coxotes", "grevas"]
const DEFESA_MAX := 0.6

## Conjuntos de cores (shaders/armadura.gdshader). Por enquanto um só: o de teste.
const ESTILOS := {
	"aco": {"placa": Color("8a8f94"), "rebite": Color("b38c4d"), "couro": Color("5c3820"),
		"forro": Color("75231a"), "metalico": 0.4, "aspereza": 0.5},
}
const ESTILO_PADRAO := "aco"

static var _modelo: Node3D = null


## Instância guardada do GLB, só para copiar malhas e peles (nunca entra na árvore).
static func _origem() -> Node3D:
	if _modelo == null:
		_modelo = MODELO.instantiate()
	return _modelo


static func criar_material(estilo: String = ESTILO_PADRAO) -> ShaderMaterial:
	var e: Dictionary = ESTILOS.get(estilo, ESTILOS[ESTILO_PADRAO])
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("textura_detalhe", TEXTURA_DETALHE)
	m.set_shader_parameter("textura_regioes", TEXTURA_REGIOES)
	for r in ["placa", "rebite", "couro", "forro"]:
		m.set_shader_parameter("cor_" + r, e[r])
	m.set_shader_parameter("metalico_placa", e["metalico"])
	m.set_shader_parameter("aspereza_placa", e["aspereza"])
	return m


## Malha de uma placa do GLB (Mesh e Skin), pelo nome.
static func _placa(nome: String) -> MeshInstance3D:
	return _origem().find_child(nome, true, false) as MeshInstance3D


## Veste o item no esqueleto: uma MeshInstance3D por placa, filha do Skeleton3D. Devolve os nós.
static func vestir(esqueleto: Skeleton3D, item: String, material: Material) -> Array:
	var nos := []
	for nome in ITENS[item]["malhas"]:
		var fonte := _placa(nome)
		if fonte == null:
			push_warning("armadura.glb sem a malha " + nome)
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Armadura_" + nome
		mi.mesh = fonte.mesh
		mi.skin = fonte.skin
		esqueleto.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.material_override = material
		nos.append(mi)
	if ITENS[item].get("cobre_cabelo", false) and not nos.is_empty():
		(nos[0] as Node).set_meta("cobre_cabelo", true)
		Cabelo.cobrir(esqueleto, true)
	return nos


static func tirar(nos: Array) -> void:
	for n in nos:
		if is_instance_valid(n):
			if (n as Node).has_meta("cobre_cabelo"):
				Cabelo.cobrir((n as Node).get_parent() as Skeleton3D, false)
			(n as Node).queue_free()


static func defesa(itens: Array) -> float:
	var total := 0.0
	for i in itens:
		total += ITENS[i]["defesa"]
	return minf(total, DEFESA_MAX)


## Placas de um item soltas (sem esqueleto), para o item no chão e vitrines. As malhas estão na pose
## de ligação (braços abertos em T), então um par (_E/_D) é aproximado: cada lado fica centrado a
## FOLGA_PAR do meio, mantendo o que é do mesmo lado junto (ombreira sobre o braçal).
const FOLGA_PAR := 0.03

static func modelo_solto(item: String, material: Material) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Placas_" + item
	var lados := {}       # "_E" / "_D" / "" -> malhas
	for nome in ITENS[item]["malhas"]:
		var fonte := _placa(nome)
		if fonte == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = nome
		mi.mesh = fonte.mesh
		mi.material_override = material
		raiz.add_child(mi)
		var lado: String = nome.right(2) if nome.ends_with("_E") or nome.ends_with("_D") else ""
		if not lados.has(lado):
			lados[lado] = []
		lados[lado].append(mi)
	for lado in lados:
		if lado == "":
			continue
		var caixa: AABB = (lados[lado][0] as MeshInstance3D).get_aabb()
		for mi in lados[lado]:
			caixa = caixa.merge((mi as MeshInstance3D).get_aabb())
		# no GLB o lado esquerdo do personagem (_E) fica em +X
		var alvo_x := (caixa.size.x * 0.5 + FOLGA_PAR) * (1.0 if lado == "_E" else -1.0)
		for mi in lados[lado]:
			(mi as MeshInstance3D).position.x = alvo_x - caixa.get_center().x
	return raiz
