class_name PortaoAtalho
extends Node3D
## A GRADE de um atalho da cidadela: fechada no começo de cada corrida, ela barra o vão do lado de
## lá e só abre quando o jogador chega pelo lado CERTO (o lado de dentro do atalho, que é por onde
## se chega depois de dar a volta). Aberta, fica aberta até o fim da corrida; a cena recarrega na
## morte e a grade volta fechada. Não é mecânica nova de jogo: é uma porta que só tem trinco de um lado.
##
## Os dados vêm de CasteloMapa.atalhos() (assets/cidadela/cidadela.json):
##   x, y, z   o meio do vão          lado   que lado do setor-atalho o vão ocupa
##   larg      largura do vão         setor  o atalho (é de dentro dele que se abre)

const ALTURA := 4.2
const SOBE := 3.9                 # o quanto a grade sobe ao abrir
const TEMPO_ABRIR := 1.4
const BARRA := 0.09
const VAO_BARRAS := 0.34
const ALCANCE := 2.6              # quão perto da grade, do lado certo, o jogador tem que chegar

var id := ""
var aberto := false
var _corpo: StaticBody3D
var _grade: Node3D
var _dentro := Vector3.ZERO       # a direção que aponta para o lado que abre


static func criar_todos(pai: Node3D, abertos := false) -> Array:
	var r := []
	for a: Dictionary in CasteloMapa.atalhos():
		var p := PortaoAtalho.new()
		p.configurar(a, abertos or String(a.get("estado_inicial", "fechado")) == "aberto")
		pai.add_child(p)
		r.append(p)
	return r


func configurar(a: Dictionary, ja_aberto: bool) -> void:
	id = String(a.id)
	name = "Atalho_" + id
	position = Vector3(float(a.x), float(a.y), float(a.z))
	var lado := String(a.lado)
	# o vão está no lado `lado` do setor-atalho; o lado de dentro (que abre) fica para o miolo dele
	match lado:
		"norte": _dentro = Vector3(0, 0, 1)
		"sul": _dentro = Vector3(0, 0, -1)
		"oeste": _dentro = Vector3(1, 0, 0)
		_: _dentro = Vector3(-1, 0, 0)
	var ao_longo_x := lado == "norte" or lado == "sul"
	var larg := float(a.larg)
	_corpo = StaticBody3D.new()
	_corpo.collision_layer = 1
	_corpo.collision_mask = 0
	var cs := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(larg, ALTURA, 0.35) if ao_longo_x else Vector3(0.35, ALTURA, larg)
	cs.shape = caixa
	cs.position = Vector3(0, ALTURA * 0.5, 0)
	_corpo.add_child(cs)
	add_child(_corpo)
	_grade = Node3D.new()
	add_child(_grade)
	var mi := MeshInstance3D.new()
	mi.mesh = _malha_grade(larg, ao_longo_x)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.15, 0.14)
	mat.metallic = 0.7
	mat.roughness = 0.55
	mi.material_override = mat
	_grade.add_child(mi)
	if ja_aberto:
		_abrir(true)


func _malha_grade(larg: float, ao_longo_x: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(larg / VAO_BARRAS)
	for i in n + 1:
		var u := -larg * 0.5 + i * larg / n
		_caixa(st, Vector3(u, ALTURA * 0.5, 0), Vector3(BARRA, ALTURA, BARRA), ao_longo_x)
	for k in 5:
		var y := 0.4 + k * (ALTURA - 0.6) / 4.0
		_caixa(st, Vector3(0, y, 0), Vector3(larg, 0.08, BARRA * 1.6), ao_longo_x)
	st.generate_normals()
	return st.commit()


static func _caixa(st: SurfaceTool, c: Vector3, t: Vector3, ao_longo_x: bool) -> void:
	if not ao_longo_x:
		c = Vector3(c.z, c.y, c.x)
		t = Vector3(t.z, t.y, t.x)
	var h := t * 0.5
	var v := [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
		Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]
	var f := [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
	for q in f:
		var p: Array = []
		for idx in q:
			p.append(c + (v[idx] as Vector3) * h)
		st.add_vertex(p[0]); st.add_vertex(p[2]); st.add_vertex(p[1])
		st.add_vertex(p[0]); st.add_vertex(p[3]); st.add_vertex(p[2])


func _physics_process(_delta: float) -> void:
	if aberto:
		return
	var j := get_tree().get_first_node_in_group("jogador") as Node3D
	if j == null:
		return
	var d := j.global_position - global_position
	# do lado certo (para dentro do atalho), perto, e na altura do vão
	if d.dot(_dentro) > 0.2 and d.length() < ALCANCE + 1.5 and absf(d.y) < 2.5:
		_abrir(false)


func _abrir(ja: bool) -> void:
	aberto = true
	_corpo.process_mode = Node.PROCESS_MODE_DISABLED
	_corpo.get_child(0).set_deferred("disabled", true)
	if ja:
		_grade.position.y = SOBE
		return
	var t := create_tween()
	t.tween_property(_grade, "position:y", SOBE, TEMPO_ABRIR).set_trans(Tween.TRANS_SINE)
