class_name TerrenoCidadela
extends RefCounted
## A MONTANHA da cidadela: 2 x 2 km de relevo gerado em tools/cidadela/cidadela.py (gaussianas +
## fBm + ridged + desfiladeiro + terraços). Este arquivo só lê o que foi assado:
##   assets/cidadela/terreno_1m.bin   o miolo em grade de 1 m: COLISÃO (HeightMapShape3D) e altura
##   assets/cidadela/terreno_2m.bin   a montanha inteira em 2 m: altura fora do miolo
##   assets/cidadela/terreno/*.glb    a malha VISUAL (triangulação adaptativa feita no Blender por
##                                    tools/cidadela/massas.py), em blocos, com LOD automático
## Sem os GLB (antes de rodar o Blender), monta uma malha grossa direto do .bin, para o blockout
## continuar jogável.
##
## É uma casca: não tem setor nem porta. O que se pisa são os setores (lajes do blockout); a terra é
## colisão de segurança e é onde a muralha e as torres se apoiam.

const PASTA := "res://assets/cidadela"
const SHADER := "res://shaders/terreno_cidadela.gdshader"
const FUNDACAO_MARGEM := 4.0      # a fundação desce até a terra mais baixa a esta distância do setor
const FUNDACAO_ENTERRA := 1.6     # e entra este tanto nela (não sobra fresta no relevo)
const GRADE_RESERVA := 8.0        # passo da malha de reserva (sem GLB)

static var _h1 := PackedFloat32Array()
static var _h2 := PackedFloat32Array()
static var _m := {}


static func _carregar() -> void:
	if not _h1.is_empty():
		return
	_m = CasteloMapa.documento().terreno
	_h1 = FileAccess.get_file_as_bytes(PASTA + "/" + String(_m.colisao)).to_float32_array()
	_h2 = FileAccess.get_file_as_bytes(PASTA + "/" + String(_m.visual)).to_float32_array()


static func altura_em(x: float, z: float) -> float:
	_carregar()
	var nx := int(_m.cnx)
	var nz := int(_m.cnz)
	var fx := x - float(_m.cx0)
	var fz := z - float(_m.cz0)
	if fx >= 0.0 and fz >= 0.0 and fx < nx - 1 and fz < nz - 1:
		return _bilinear(_h1, nx, fx, fz)
	var n := int(_m.n)
	var p := float(_m.passo)
	fx = clampf((x - float(_m.x0)) / p, 0.0, n - 1.001)
	fz = clampf((z - float(_m.z0)) / p, 0.0, n - 1.001)
	return _bilinear(_h2, n, fx, fz)


static func _bilinear(h: PackedFloat32Array, n: int, fx: float, fz: float) -> float:
	var j := int(fx)
	var i := int(fz)
	var tx := fx - j
	var tz := fz - i
	var a := h[i * n + j]
	var b := h[i * n + j + 1]
	var c := h[(i + 1) * n + j]
	var d := h[(i + 1) * n + j + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


## Onde a fundação (a "saia" do blockout) de um setor encontra a terra: a cota mais baixa do chão
## em volta dele, mais o tanto que ela entra. Ligado em CasteloBlockout.base_saia.
static func base_saia(s: Setor) -> float:
	var m := FUNDACAO_MARGEM
	var menor := INF
	var x := s.x0() - m
	while x <= s.x1() + m + 0.01:
		var z := s.z0() - m
		while z <= s.z1() + m + 0.01:
			# só a borda importa: o miolo está terraplenado na altura do piso
			if x < s.x0() + 1.0 or x > s.x1() - 1.0 or z < s.z0() + 1.0 or z > s.z1() - 1.0:
				menor = minf(menor, altura_em(x, z))
			z += 2.0
		x += 2.0
	return menor - FUNDACAO_ENTERRA


## O quanto o lugar está enterrado (0 = vê o céu e o horizonte, 1 = breu). Na cidadela quem decide
## é o tipo: escavado na montanha é breu, o resto está numa encosta aberta.
static func enterro(s: Setor) -> float:
	if s.sub:
		return 1.0
	return 0.0 if s.aberto else 0.5


static func construir(pai: Node3D, _setores: Array) -> Node3D:
	_carregar()
	var raiz := Node3D.new()
	raiz.name = "TerrenoCidadela"
	pai.add_child(raiz)
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	# a máscara do recinto (dentro da muralha): ali a face íngreme é degrau de socalco, pintado de cantaria
	var rec: Dictionary = _m.get("recinto", {})
	if not rec.is_empty() and ResourceLoader.exists(PASTA + "/" + String(rec.arquivo)):
		var r: Array = rec.ret
		mat.set_shader_parameter("recinto", load(PASTA + "/" + String(rec.arquivo)))
		mat.set_shader_parameter("recinto_ret", Vector4(r[0], r[1], r[2] - r[0], r[3] - r[1]))
		mat.set_shader_parameter("tem_recinto", true)
	var achou := false
	var pasta := PASTA + "/terreno"
	if DirAccess.dir_exists_absolute(pasta):
		for arq in ResourceLoader.list_directory(pasta):
			if not arq.ends_with(".glb"):
				continue
			var cena := load(pasta + "/" + arq) as PackedScene
			if cena == null:
				continue
			var no := cena.instantiate() as Node3D
			raiz.add_child(no)
			for mi: MeshInstance3D in no.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = mat
				# a montanha de longe não projeta sombra no mapa de sombra (que só cobre 60 m)
				if not String(mi.name).begins_with("perto"):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			achou = true
	if not achou:
		_malha_reserva(raiz, mat)
	_colisao(raiz)
	return raiz


static func _colisao(raiz: Node3D) -> void:
	var nx := int(_m.cnx)
	var nz := int(_m.cnz)
	var forma := HeightMapShape3D.new()
	forma.map_width = nx
	forma.map_depth = nz
	# FUROS: dentro de túnel e poço de escada (terreno.furos) a terra não tem colisão; a amostra vira
	# NAN, que o HeightMapShape3D (Jolt) trata como buraco. altura_em continua lendo _h1 intacto.
	var dados := _h1.duplicate()
	for f in _m.get("furos", []):
		var j0 := int(ceil(float(f[0]) + 0.3 - float(_m.cx0)))
		var j1 := int(floor(float(f[2]) - 0.3 - float(_m.cx0)))
		var i0 := int(ceil(float(f[1]) + 0.3 - float(_m.cz0)))
		var i1 := int(floor(float(f[3]) - 0.3 - float(_m.cz0)))
		for i in range(maxi(i0, 0), mini(i1, nz - 1) + 1):
			for j in range(maxi(j0, 0), mini(j1, nx - 1) + 1):
				dados[i * nx + j] = NAN
	forma.map_data = dados
	var corpo := StaticBody3D.new()
	corpo.name = "SoloCidadela"
	corpo.collision_layer = 1
	corpo.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = forma
	# o HeightMapShape3D é centrado na origem do nó, com 1 m entre amostras
	cs.position = Vector3(float(_m.cx0) + (nx - 1) * 0.5, 0.0, float(_m.cz0) + (nz - 1) * 0.5)
	corpo.add_child(cs)
	raiz.add_child(corpo)


## Sem os blocos do Blender: uma grade de 8 m do .bin de 2 m. Feia, mas o blockout fica de pé.
static func _malha_reserva(raiz: Node3D, mat: Material) -> void:
	var n := int(_m.n)
	var p := float(_m.passo)
	var passo := int(round(GRADE_RESERVA / p))
	var k := (n - 1) / passo + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in k:
		for j in k:
			var x := float(_m.x0) + j * passo * p
			var z := float(_m.z0) + i * passo * p
			st.add_vertex(Vector3(x, _h2[mini(i * passo, n - 1) * n + mini(j * passo, n - 1)], z))
	for i in k - 1:
		for j in k - 1:
			var a := i * k + j
			st.add_index(a); st.add_index(a + 1); st.add_index(a + k)
			st.add_index(a + 1); st.add_index(a + k + 1); st.add_index(a + k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "TerrenoReserva"
	mi.mesh = st.commit()
	mi.material_override = mat
	raiz.add_child(mi)
