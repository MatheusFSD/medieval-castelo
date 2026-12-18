class_name LevelBuilder
extends RefCounted
## Monta a praça medieval de Vaelmoor em código: chão, muralhas, casas, torre,
## poço, barris, braseiros e o portão norte. Todas as peças têm colisão.

const PEDRA := "res://assets/environment/lapa_Lapa_pedra.png"
const GRANITO := "res://assets/environment/lapa_Lapa_granito.png"
const MADEIRA := "res://assets/environment/lapa_Lapa_wood.png"
const TELHA := "res://assets/environment/lapa_Lapa_roof.png"
const CONCRETO := "res://assets/environment/lapa_Lapa_concrete.png"

const TAMANHO := 40.0     # metade do lado da praça
const ALTURA_MURO := 5.0

static var _cache := {}
## Áreas ocupadas por casas, torre, poço, barris e caixotes, para a grama não nascer dentro.
static var _ocupados: Array[Dictionary] = []


static func _ocupar_circulo(x: float, z: float, raio: float) -> void:
	_ocupados.append({"tipo": "circ", "x": x, "z": z, "r": raio})


static func _ocupar_retangulo(x: float, z: float, largura: float, profundidade: float, giro: float) -> void:
	_ocupados.append({"tipo": "ret", "x": x, "z": z, "w": largura, "d": profundidade, "giro": giro})


## Hash das construções (posição, tamanho, giro). O Terreno assado só vale se este hash não mudou.
static func assinatura() -> String:
	return str(_ocupados).sha256_text()


## Distância (m) de (x, z) até a construção mais próxima; 0 dentro dela. É o que o Terreno usa
## para aplainar o relevo em volta das construções. Descarta rápido as que estão longe.
static func distancia_ocupada(x: float, z: float) -> float:
	var menor := 99.0
	for o in _ocupados:
		var dx: float = x - o.x
		var dz: float = z - o.z
		if absf(dx) > 12.0 or absf(dz) > 12.0:
			continue
		var d := 99.0
		if o.tipo == "circ":
			d = maxf(Vector2(dx, dz).length() - o.r, 0.0)
		else:
			var c := cos(o.giro)
			var s := sin(o.giro)
			var ex := maxf(absf(dx * c - dz * s) - o.w * 0.5, 0.0)
			var ez := maxf(absf(dx * s + dz * c) - o.d * 0.5, 0.0)
			d = Vector2(ex, ez).length()
		menor = minf(menor, d)
	return menor


## True se (x, z) cai dentro de algo construído (com margem). Retângulos giram em Y.
static func ocupado(x: float, z: float, margem := 0.4) -> bool:
	for o in _ocupados:
		if o.tipo == "circ":
			if Vector2(x - o.x, z - o.z).length() < o.r + margem:
				return true
		else:
			var dx: float = x - o.x
			var dz: float = z - o.z
			var c := cos(o.giro)
			var s := sin(o.giro)
			# Leva o ponto para o espaço local da casa (gira por -giro em Y)
			var lx := dx * c - dz * s
			var lz := dx * s + dz * c
			if absf(lx) < o.w * 0.5 + margem + 0.2 and absf(lz) < o.d * 0.5 + margem + 0.2:
				return true
	return false


static func _textura(caminho: String) -> Texture2D:
	if not _cache.has(caminho):
		_cache[caminho] = load(caminho)
	return _cache[caminho]


static func material(caminho: String, cor: Color = Color.WHITE, rugosidade := 0.92) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _textura(caminho)
	mat.albedo_color = cor
	mat.roughness = rugosidade
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	return mat


## Peças estáticas que viram UMA malha, com uma superfície por textura (a cor de cada peça vai nos
## vértices). Cada MeshInstance3D é uma chamada de desenho (duas, com a sombra do sol): uma casa tinha
## 5 malhas e agora tem 1 com 3 superfícies, e as 36 ameias eram 36 malhas.
##
## As colisões continuam uma por peça. Cada corpo recebe o meta "visual" apontando para a malha
## fundida, que é o que o esmaecimento de oclusores (player.gd) enxerga: ao esconder uma casa que
## tapa o jogador, esmaece a malha fundida inteira, como antes esmaecia as peças da casa.
class Grupo extends RefCounted:
	var raiz: Node3D
	var nome := ""
	var _itens: Array[Dictionary] = []

	func _init(r: Node3D, n: String) -> void:
		raiz = r
		nome = n

	func registrar(corpo: Node3D, malha: Mesh, mat: StandardMaterial3D) -> void:
		_itens.append({"corpo": corpo, "malha": malha, "mat": mat})

	## Transformação da peça no espaço de `raiz`, lida do que a peça é no fim da montagem (o telhado,
	## por exemplo, só ganha a inclinação depois de criado).
	func _relativo(corpo: Node3D) -> Transform3D:
		var xf := Transform3D.IDENTITY
		var n: Node = corpo
		while n != null and n != raiz:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		return xf

	func construir() -> MeshInstance3D:
		var blocos := {}   # Texture2D -> {rug, v, n, c, i}
		for it in _itens:
			var mat: StandardMaterial3D = it.mat
			var chave: Texture2D = mat.albedo_texture
			if not blocos.has(chave):
				blocos[chave] = {"rug": mat.roughness, "v": PackedVector3Array(), "n": PackedVector3Array(),
					"c": PackedColorArray(), "i": PackedInt32Array()}
			var b: Dictionary = blocos[chave]
			var xf := _relativo(it.corpo)
			var arrays: Array = (it.malha as Mesh).get_mesh_arrays()
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var base: int = b.v.size()
			for k in vs.size():
				b.v.append(xf * vs[k])
				b.n.append((xf.basis * ns[k]).normalized())
				b.c.append(mat.albedo_color)
			for k in ix:
				b.i.append(base + k)
		var malha := ArrayMesh.new()
		for textura in blocos:
			var b: Dictionary = blocos[textura]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = b.v
			arrays[Mesh.ARRAY_NORMAL] = b.n
			arrays[Mesh.ARRAY_COLOR] = b.c
			arrays[Mesh.ARRAY_INDEX] = b.i
			malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			malha.surface_set_material(malha.get_surface_count() - 1, LevelBuilder.material_fundido(textura, b.rug))
		var instancia := MeshInstance3D.new()
		instancia.name = "Visual" + nome
		instancia.mesh = malha
		raiz.add_child(instancia)
		for it in _itens:
			(it.corpo as Node).set_meta("visual", instancia)
		return instancia


## Material das malhas fundidas: igual ao de material() (mesma textura triplanar no espaço do mundo),
## mas a cor vem dos vértices (sRGB, como o albedo_color de antes).
static func material_fundido(textura: Texture2D, rugosidade: float) -> StandardMaterial3D:
	var chave := "fundido|%d|%s" % [textura.get_instance_id() if textura else 0, rugosidade]
	if not _cache.has(chave):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = textura
		mat.roughness = rugosidade
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
		_cache[chave] = mat
	return _cache[chave]


## Caixa com colisão. Devolve o StaticBody3D criado. Com `grupo`, o desenho vai para a malha fundida
## do grupo; sem ele, a peça tem a própria malha (o portão, que sobe, e o que esmaece sozinho).
static func caixa(pai: Node3D, pos: Vector3, tamanho: Vector3, mat: Material, nome := "", grupo: Grupo = null) -> StaticBody3D:
	var corpo := StaticBody3D.new()
	corpo.name = nome if nome != "" else "Bloco"
	corpo.position = pos
	pai.add_child(corpo)
	var box := BoxMesh.new()
	box.size = tamanho
	if grupo != null:
		grupo.registrar(corpo, box, mat as StandardMaterial3D)
	else:
		var malha := MeshInstance3D.new()
		box.material = mat
		malha.mesh = box
		corpo.add_child(malha)
	var col := CollisionShape3D.new()
	var forma := BoxShape3D.new()
	forma.size = tamanho
	col.shape = forma
	corpo.add_child(col)
	return corpo


## Cilindro com colisão (torres, poços, barris).
static func cilindro(pai: Node3D, pos: Vector3, raio: float, altura: float, mat: Material, nome := "", grupo: Grupo = null) -> StaticBody3D:
	var corpo := StaticBody3D.new()
	corpo.name = nome if nome != "" else "Cilindro"
	corpo.position = pos
	pai.add_child(corpo)
	_ocupar_circulo(pos.x, pos.z, raio)
	var cil := CylinderMesh.new()
	cil.top_radius = raio
	cil.bottom_radius = raio
	cil.height = altura
	cil.radial_segments = 14
	if grupo != null:
		grupo.registrar(corpo, cil, mat as StandardMaterial3D)
	else:
		var malha := MeshInstance3D.new()
		cil.material = mat
		malha.mesh = cil
		corpo.add_child(malha)
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = raio
	forma.height = altura
	col.shape = forma
	corpo.add_child(col)
	return corpo


## Telhado de duas águas: duas placas inclinadas sobre uma casa de largura w e profundidade d.
static func telhado(pai: Node3D, base: Vector3, w: float, d: float, altura: float, mat: Material, grupo: Grupo = null) -> void:
	var meia := sqrt(pow(w * 0.5, 2) + pow(altura, 2))
	var angulo := atan2(altura, w * 0.5)
	for lado in [-1.0, 1.0]:
		var placa := caixa(pai, base + Vector3(lado * w * 0.25, altura * 0.5, 0),
			Vector3(meia + 0.2, 0.18, d + 0.4), mat, "Telhado", grupo)
		placa.rotation.z = -lado * angulo


static func casa(pai: Node3D, pos: Vector3, largura: float, profundidade: float, altura: float, rotacao := 0.0) -> void:
	var raiz := Node3D.new()
	raiz.name = "Casa"
	raiz.position = pos
	raiz.rotation.y = rotacao
	pai.add_child(raiz)
	_ocupar_retangulo(pos.x, pos.z, largura, profundidade, rotacao)
	# Paredes, porta, janela e telhado: uma malha só (3 superfícies: granito, madeira e telha)
	var grupo := Grupo.new(raiz, "Casa")
	caixa(raiz, Vector3(0, altura * 0.5, 0), Vector3(largura, altura, profundidade),
		material(GRANITO, Color(0.78, 0.72, 0.64)), "Paredes", grupo)
	# Porta escura
	caixa(raiz, Vector3(0, 1.1, profundidade * 0.5 + 0.02), Vector3(1.1, 2.2, 0.05),
		material(MADEIRA, Color(0.35, 0.2, 0.12)), "Porta", grupo)
	# Janela
	caixa(raiz, Vector3(largura * 0.28, altura * 0.6, profundidade * 0.5 + 0.02), Vector3(0.7, 0.8, 0.05),
		material(MADEIRA, Color(0.12, 0.09, 0.07)), "Janela", grupo)
	telhado(raiz, Vector3(0, altura, 0), largura, profundidade, 1.9, material(TELHA, Color(0.45, 0.28, 0.2)), grupo)
	grupo.construir()


static func braseiro(pai: Node3D, pos: Vector3) -> OmniLight3D:
	cilindro(pai, pos + Vector3(0, 0.6, 0), 0.35, 1.2, material(GRANITO, Color(0.35, 0.33, 0.3)), "Braseiro")
	var luz := OmniLight3D.new()
	luz.name = "LuzBraseiro"
	luz.position = pos + Vector3(0, 1.6, 0)
	luz.light_color = Color(1.0, 0.55, 0.22)
	luz.light_energy = 1.5
	luz.omni_range = 9.0
	# Sem sombra: cada omni com sombra redesenha a cena 6 vezes (cubo). O brilho do fogo não precisa dela.
	luz.shadow_enabled = false
	pai.add_child(luz)
	return luz


## Constrói tudo e devolve o nó "Nodo" do portão (para abrir depois) e a lista de pontos úteis.
static func construir(pai: Node3D) -> Dictionary:
	var ambiente := Node3D.new()
	ambiente.name = "Praca"
	pai.add_child(ambiente)

	_ocupados.clear()

	# O chão de verdade (malha com relevo, buracos de lama e colisão) é montado no fim, por
	# Terreno. Aqui fica só uma rede de segurança funda, abaixo do fundo dos buracos (-0,4 m):
	# se algo atravessar a malha, para aqui em vez de cair para sempre.
	var seguranca := caixa(ambiente, Vector3(0, -2.5, 0), Vector3(TAMANHO * 2.0 + 10.0, 1.0, TAMANHO * 2.0 + 10.0),
		null, "ChaoSeguranca")
	(seguranca.get_child(0) as MeshInstance3D).visible = false

	# Muralhas em quatro lados; o norte tem a abertura do portão.
	var mat_muro := material(GRANITO, Color(0.52, 0.5, 0.47))
	var t := 1.6
	var L := TAMANHO * 2.0
	caixa(ambiente, Vector3(0, ALTURA_MURO * 0.5, TAMANHO), Vector3(L, ALTURA_MURO, t), mat_muro, "MuroSul")
	caixa(ambiente, Vector3(-TAMANHO, ALTURA_MURO * 0.5, 0), Vector3(t, ALTURA_MURO, L), mat_muro, "MuroOeste")
	caixa(ambiente, Vector3(TAMANHO, ALTURA_MURO * 0.5, 0), Vector3(t, ALTURA_MURO, L), mat_muro, "MuroLeste")
	# Muro norte com vão de 6 m no centro (o portão fecha esse vão)
	var lado := TAMANHO - 3.0
	caixa(ambiente, Vector3(-3.0 - lado * 0.5, ALTURA_MURO * 0.5, -TAMANHO), Vector3(lado, ALTURA_MURO, t), mat_muro, "MuroNorteOeste")
	caixa(ambiente, Vector3(3.0 + lado * 0.5, ALTURA_MURO * 0.5, -TAMANHO), Vector3(lado, ALTURA_MURO, t), mat_muro, "MuroNorteLeste")
	# Ameias: blocos baixos no topo dos muros norte e sul (silhueta). Cada 3 blocos vizinhos (12 m) são
	# uma malha (eram 36 malhas); as colisões continuam uma por bloco. Trechos curtos, e não uma
	# fileira inteira de 72 m, para que ao esmaecer só esmaeça o trecho que atrapalha a vista, e
	# para o motor descartar os trechos fora da tela.
	var ameias := {}
	var k := 0
	for x in range(-36, 37, 4):
		if abs(x) > 2:
			for fila in ["N", "S"]:
				var chave := "%s%d" % [fila, floori(k / 3.0)]
				if not ameias.has(chave):
					ameias[chave] = Grupo.new(ambiente, "Ameias" + chave)
				var z := -TAMANHO if fila == "N" else TAMANHO
				caixa(ambiente, Vector3(x, ALTURA_MURO + 0.4, z), Vector3(1.4, 0.8, t + 0.2), mat_muro, "Ameia", ameias[chave])
			k += 1
	for g in ameias.values():
		g.construir()

	# Portão de madeira reforçada (abre quando os famintos morrem)
	var portao := caixa(ambiente, Vector3(0, 2.2, -TAMANHO), Vector3(5.6, 4.4, 0.5),
		material(MADEIRA, Color(0.42, 0.26, 0.16)), "Portao")
	var ferro := caixa(portao, Vector3(0, 0, 0.3), Vector3(5.8, 0.25, 0.12),
		material(GRANITO, Color(0.25, 0.23, 0.22)), "Ferragem")
	ferro.position = Vector3.ZERO

	# Casas
	casa(ambiente, Vector3(-22, 0, -20), 7.0, 6.0, 4.2)
	casa(ambiente, Vector3(-22, 0, 4), 6.5, 7.0, 4.6, 0.04)
	casa(ambiente, Vector3(22, 0, -22), 7.5, 6.5, 4.0, -0.08)
	casa(ambiente, Vector3(24, 0, 10), 6.0, 7.5, 4.4)
	casa(ambiente, Vector3(-6, 0, -30), 6.0, 5.0, 3.8, 0.12)
	casa(ambiente, Vector3(13, 0, -31), 5.5, 5.0, 3.6, -0.15)

	# Torre central (sino da capela)
	var torre := cilindro(ambiente, Vector3(-30.0, 6.0, 30.0), 2.2, 12.0,
		material(GRANITO, Color(0.6, 0.57, 0.52)), "Torre")
	torre.name = "Torre"
	var topo := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 2.6
	cone.height = 3.2
	cone.material = material(TELHA, Color(0.3, 0.2, 0.18))
	topo.mesh = cone
	topo.position = Vector3(-30.0, 13.6, 30.0)
	ambiente.add_child(topo)

	# Poço, barris e caixotes
	cilindro(ambiente, Vector3(-8, 0.5, 6), 1.3, 1.0, material(GRANITO, Color(0.45, 0.43, 0.4)), "Poco")
	# O par de barris juntos e a pilha de caixotes são uma malha cada; os barris isolados ficam sozinhos.
	var barris_juntos := Grupo.new(ambiente, "BarrisJuntos")
	for p in [Vector3(4, 0.5, 18), Vector3(5.2, 0.5, 17.2)]:
		cilindro(ambiente, p, 0.45, 1.0, material(MADEIRA, Color(0.4, 0.25, 0.15)), "Barril", barris_juntos)
	barris_juntos.construir()
	for p in [Vector3(-14, 0.5, -10), Vector3(9, 0.5, -12)]:
		cilindro(ambiente, p, 0.45, 1.0, material(MADEIRA, Color(0.4, 0.25, 0.15)), "Barril")
	var caixotes := Grupo.new(ambiente, "Caixotes")
	for p in [Vector3(-3, 0.6, 22), Vector3(-2, 0.6, 22.8), Vector3(-2.9, 1.7, 22.4)]:
		caixa(ambiente, p, Vector3(1.1, 1.2, 1.1), material(MADEIRA, Color(0.5, 0.36, 0.22)), "Caixote", caixotes)
		_ocupar_circulo(p.x, p.z, 0.8)
	caixotes.construir()

	# Braseiros
	var braseiros: Array[OmniLight3D] = []
	for p in [Vector3(-16, 0, 0), Vector3(16, 0, 0), Vector3(0, 0, -14), Vector3(-2, 0, 30)]:
		braseiros.append(braseiro(ambiente, p))

	# Chão com pedra, grama e poças de lama (Perlin noise). Por último: já sabe o que está ocupado.
	var terreno := Terreno.new()
	terreno.construir(ambiente, Callable(LevelBuilder, "ocupado"), Callable(LevelBuilder, "distancia_ocupada"), assinatura())
	# Pedras e entulho em posições fixas (assets lidos de assets/proc/pedras). NÃO entram em _ocupados: isso
	# mudaria a assinatura e invalidaria o terreno assado; elas assentam sobre o relevo que já existe.
	CenarioProc.construir(ambiente)

	return {
		"terreno": terreno,
		"braseiros": braseiros,
		"raiz": ambiente,
		"portao": portao,
		"pontos_comida": [Vector3(-12, 0.5, 14), Vector3(11, 0.5, -4), Vector3(-6, 0.5, -20), Vector3(18, 0.5, 24)],
		"pontos_famintos": [Vector3(-10, 0, -6), Vector3(9, 0, -6), Vector3(-14, 0, 8), Vector3(13, 0, 6), Vector3(-4, 0, -22), Vector3(4, 0, -16)],
		"inicio": Vector3(0, 0, 28),
		"saida": Vector3(0, 0, -TAMANHO - 3.0),
	}
