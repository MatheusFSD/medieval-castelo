class_name TerrenoCastelo
extends RefCounted
## O CHÃO DE FORA: a rocha em que o castelo está plantado, o fosso que dá a volta nele, o campo de onde
## se chega e a terra dos VÃOS ENTRE AS SALAS, que sem ela mostravam a cor de fundo da tela.
##
## É UMA CASCA, não um nível. Não tem setor, não tem porta e não entra no grafo do mapa. Só o campo
## da entrada é de pisar; o resto é plano de fundo.
##
## A FORMA NÃO NASCE AQUI. Ela é modelada no Blender (tools/terreno/modelar_terreno.py, que abre em
## terreno_castelo.blend) e chega pronta em assets/terreno/terreno_castelo.glb. Este arquivo só põe
## material, colisão e responde altura. Para mudar a forma, mude lá e exporte de novo; se o MAPA do
## castelo mudar, rode antes tools/terreno/exportar_castelo.gd, que é de onde o Blender lê a planta.
##
## POR QUE SAIU DA GRADE. O terreno era uma malha regular de 3,5 m. Grade gasta o mesmo em todo
## lugar e, onde a forma corre atravessada a ela, faz dente de serra: era o que se via no barranco.
## Agora a malha segue as LINHAS DA FORMA (pé da muralha, lábio, prateleira, pé do barranco), e o
## polígono vai para onde a câmera olha. Deu mais detalhe na entrada com menos triângulo no total.
##
## O QUE VEM NO ARQUIVO:
##   Terreno_  campo (terra), barranco (rocha facetada) e fosso (água e lama), uma peça por material
##   Arcos     os arcos e pilares que seguram a ponte; o tabuleiro continua sendo do blockout
##   Barreira  só colisão: a linha até onde se anda no campo. Segue o lábio do fosso, senão dava para
##             cair lá embaixo, de onde não há como sair
##
## A COR DO VÉRTICE é pacote de dados para shaders/castelo.gdshader: B apaga a terra até o preto
## antes de a malha acabar, A é a altura acima da água (umidade e limo no pé do barranco).

const MODELO := "res://assets/terreno/terreno_castelo.glb"
## Superfície do modelo -> receita de EstiloCastelo [estilo, parte]
const MATERIAIS := {
	"campo": ["campo", "piso"],
	"barranco": ["barranco", "parede"],
	"fosso": ["fosso", "piso"],
	"ponte": ["muralha", "parede"],
}
const Y_FORA := -7.2             # altura devolvida onde não há terra: a do fundo do fosso

# --- Consulta de altura ----------------------------------------------------------------------------
const BALDE_TRI := 6.0           # lado do balde que indexa os triângulos. O sangue pergunta a altura
                                 # gota a gota; sem índice, cada gota varreria a malha inteira.

# --- A ENCHENTE: mede o quanto cada setor está enterrado (ver `enterro`) --------------------------
const CELULA := 3.5
const X0 := -206.0
const X1 := 118.0
const Z0 := -280.5
const Z1 := 188.0
const COLAR := 14.0              # até onde o chão em volta da muralha conta como "lá fora"
const CAMPO_X := 54.0
const CAMPO_Z0 := 100.0
const CAMPO_Z1 := 188.0
const BALDE := 48.0              # lado do balde que indexa os setores por região
const LONGE := 999.0             # distância devolvida onde não há setor nenhum por perto

## Quão enterrado está um setor: 0 na borda do castelo (vê-se o barranco e o céu), 1 no meio dele.
const SAIDA_PERTO := 10.0        # com o chão de fora a esta distância, ainda é borda
const SAIDA_LONGE := 60.0        # daqui para dentro é breu

static var _setores: Array = []
static var _baldes := {}          # tudo que é construído: é o que BARRA a enchente
static var _baldes_chao := {}     # só o que está assentado no chão
static var _fora := {}            # célula (Vector2i) -> true quando se chega nela vindo de fora
static var _enterro_por_nome := {}
static var _faces := PackedVector3Array()      # triângulos do terreno, três vértices por face
static var _baldes_tri := {}                   # Vector2i -> PackedInt32Array de faces


## Põe o terreno na cena. `setores` é a mesma lista que CasteloBlockout recebeu.
static func construir(pai: Node3D, setores: Array) -> Node3D:
	if CasteloMapa.CIDADELA:
		return TerrenoCidadela.construir(pai, setores)
	_setores = setores
	_enterro_por_nome.clear()
	_montar_baldes()
	_alagar(int((X1 - X0) / CELULA), int((Z1 - Z0) / CELULA))

	var raiz := Node3D.new()
	raiz.name = "TerrenoExterno"
	pai.add_child(raiz)
	var modelo := (load(MODELO) as PackedScene).instantiate()
	_faces = PackedVector3Array()
	for nome: String in ["Terreno_campo", "Terreno_barranco", "Terreno_fosso", "Arcos"]:
		var peca := modelo.find_child(nome, true, false) as MeshInstance3D
		var malha := peca.mesh
		for i in malha.get_surface_count():
			var mat := malha.surface_get_material(i)
			var receita: Array = MATERIAIS[mat.resource_name]
			peca.set_surface_override_material(i, EstiloCastelo.material(receita[0], receita[1], "terreno"))
		peca.get_parent().remove_child(peca)
		peca.owner = null
		peca.name = "Visual" + nome
		raiz.add_child(peca)
		if nome != "Arcos":
			_faces.append_array(malha.get_faces())
	_indexar_faces()
	var chao := ConcavePolygonShape3D.new()
	chao.set_faces(_faces)
	_solido(raiz, "SolidoTerreno", chao)
	var cerca := modelo.find_child("Barreira", true, false) as MeshInstance3D
	var forma := cerca.mesh.create_trimesh_shape()
	forma.backface_collision = true
	_solido(raiz, "SolidoBarreira", forma)
	modelo.free()
	raiz.add_child(Nevoa.new())
	return raiz


## A beirada do terreno some na COR DO FUNDO, e o fundo muda de sala para sala (castelo.gd). Este nó
## calcula que cor o fundo tem DE FATO na tela e a repassa aos materiais da terra.
## Duas contas no caminho, as duas medidas em pixel: o motor põe névoa no fundo (quanto mais longe o
## `far` da câmera, mais), e o tonemap clareia a malha mas não o fundo.
class Nevoa extends Node:
	const GANHO_TONEMAP := 1.5       # quanto o FILMIC clareia um tom escuro como este
	var _antes := Color(-1, 0, 0)

	func _process(_delta: float) -> void:
		var ambiente := get_viewport().find_world_3d().environment
		var camera := get_viewport().get_camera_3d()
		if ambiente == null or camera == null:
			return
		var cor := ambiente.background_color.srgb_to_linear()
		if ambiente.fog_enabled:
			cor = cor.lerp(ambiente.fog_light_color.srgb_to_linear(),
				(1.0 - exp(-camera.far * ambiente.fog_density)) * ambiente.fog_sky_affect)
		if cor.is_equal_approx(_antes):
			return
		_antes = cor
		cor = Color(cor.r / GANHO_TONEMAP, cor.g / GANHO_TONEMAP, cor.b / GANHO_TONEMAP).linear_to_srgb()
		for s: String in ["campo", "barranco", "fosso"]:
			var receita: Array = MATERIAIS[s]
			EstiloCastelo.material(receita[0], receita[1]).set_shader_parameter("cor_apaga", cor)


static func _solido(raiz: Node3D, nome: String, forma: Shape3D) -> void:
	var corpo := StaticBody3D.new()
	corpo.name = nome
	raiz.add_child(corpo)
	var cs := CollisionShape3D.new()
	cs.shape = forma
	corpo.add_child(cs)


## Altura do chão de fora, lida da própria malha: o que se vê é o que se pisa e é onde a peça pousa.
## Vale para qualquer ponto; onde não há terra devolve o fundo do fosso.
static func altura_em(x: float, z: float) -> float:
	if CasteloMapa.CIDADELA:
		return TerrenoCidadela.altura_em(x, z)
	var h := _face_em(x, z)
	return h if h > -INF else Y_FORA


## Há terra neste ponto? Serve ao teste que procura vão sem chão.
static func tem_chao(x: float, z: float) -> bool:
	if CasteloMapa.CIDADELA:
		return true
	return _face_em(x, z) > -INF


## A altura da face mais alta neste ponto, ou -INF se não há nenhuma.
static func _face_em(x: float, z: float) -> float:
	var lista = _baldes_tri.get(Vector2i(floori(x / BALDE_TRI), floori(z / BALDE_TRI)))
	if lista == null:
		return -INF
	var melhor := -INF
	for f: int in lista:
		var a := _faces[f]
		var b := _faces[f + 1]
		var c := _faces[f + 2]
		var det := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(det) < 1e-6:
			continue
		var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
		var v := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
		if u < -1e-4 or v < -1e-4 or u + v > 1.0001:
			continue
		melhor = maxf(melhor, u * a.y + v * b.y + (1.0 - u - v) * c.y)
	return melhor


static func _indexar_faces() -> void:
	_baldes_tri.clear()
	for f in range(0, _faces.size(), 3):
		var a := _faces[f]
		var b := _faces[f + 1]
		var c := _faces[f + 2]
		for iz in range(floori(minf(a.z, minf(b.z, c.z)) / BALDE_TRI), floori(maxf(a.z, maxf(b.z, c.z)) / BALDE_TRI) + 1):
			for ix in range(floori(minf(a.x, minf(b.x, c.x)) / BALDE_TRI), floori(maxf(a.x, maxf(b.x, c.x)) / BALDE_TRI) + 1):
				var k := Vector2i(ix, iz)
				if not _baldes_tri.has(k):
					_baldes_tri[k] = []
				(_baldes_tri[k] as Array).append(f)


## O ALAGAMENTO. Entra pela borda do mapa e escorre por onde não há setor. Já foi o que decidia onde
## nascia terra; isso hoje é feito no Blender, com a mesma regra. Aqui ele ficou para medir o enterro
## de cada sala: os buracos do miolo do castelo a água não alcança.
static func _alagar(nx: int, nz: int) -> void:
	_fora.clear()
	var fila: Array[Vector2i] = []
	var visto := {}
	for iz in nz:
		for ix in nx:
			if ix != 0 and ix != nx - 1 and iz != 0 and iz != nz - 1:
				continue
			var c := Vector2i(ix, iz)
			visto[c] = true
			fila.append(c)
	var i := 0
	while i < fila.size():
		var c: Vector2i = fila[i]
		i += 1
		var x: float = X0 + (c.x + 0.5) * CELULA
		var z: float = Z0 + (c.y + 0.5) * CELULA
		if _dist(_baldes, x, z) <= 0.0:
			continue                       # bateu no construído: a água para aqui
		if _dist(_baldes_chao, x, z) <= COLAR or _no_campo(x, z):
			_fora[c] = true
		for p: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var v := c + p
			if v.x < 0 or v.y < 0 or v.x >= nx or v.y >= nz or visto.has(v):
				continue
			visto[v] = true
			fila.append(v)


static func _no_campo(x: float, z: float) -> bool:
	return z >= CAMPO_Z0 and absf(x) <= CAMPO_X and z <= CAMPO_Z1


static func _dist(baldes: Dictionary, x: float, z: float) -> float:
	var lista = baldes.get(Vector2i(floori(x / BALDE), floori(z / BALDE)))
	if lista == null:
		return LONGE
	var melhor := LONGE
	for s: Setor in lista:
		var dx: float = maxf(maxf(s.x0() - x, x - s.x1()), 0.0)
		var dz: float = maxf(maxf(s.z0() - z, z - s.z1()), 0.0)
		if dx >= melhor or dz >= melhor:
			continue
		melhor = minf(melhor, sqrt(dx * dx + dz * dz))
	return melhor


## Cada setor entra nos baldes que o seu retângulo, crescido do colarinho, encosta. Assim uma
## consulta só compara com os poucos setores da região, e não com o castelo inteiro.
## A PONTE não conta: ela atravessa o fosso. A MASMORRA barra a enchente mas não conta como chão.
static func _montar_baldes() -> void:
	_baldes.clear()
	_baldes_chao.clear()
	var m := COLAR + CELULA
	for s: Setor in _setores:
		if s.nome == "ponte":
			continue
		var a := s.alturas()
		var no_chao: bool = minf(a.x, a.y) >= -0.5
		for iz in range(floori((s.z0() - m) / BALDE), floori((s.z1() + m) / BALDE) + 1):
			for ix in range(floori((s.x0() - m) / BALDE), floori((s.x1() + m) / BALDE) + 1):
				var k := Vector2i(ix, iz)
				if not _baldes.has(k):
					_baldes[k] = []
				(_baldes[k] as Array).append(s)
				if not no_chao:
					continue
				if not _baldes_chao.has(k):
					_baldes_chao[k] = []
				(_baldes_chao[k] as Array).append(s)


## QUÃO ENTERRADO está este setor, de 0 (borda) a 1 (meio do castelo): quantos metros o separam do
## primeiro chão de fora, andando em oito direções a partir do centro. Serve ao fundo da tela: um
## pátio no meio do castelo é a céu aberto e mesmo assim não tem horizonte, porque além da muralha
## dele há outra muralha.
static func enterro(s: Setor) -> float:
	if CasteloMapa.CIDADELA:
		return TerrenoCidadela.enterro(s)
	if _enterro_por_nome.has(s.nome):
		return _enterro_por_nome[s.nome]
	var perto := SAIDA_LONGE + CELULA
	for k in 8:
		var a := TAU * float(k) / 8.0
		var dir := Vector2(cos(a), sin(a))
		var t := 0.0
		while t < perto:
			t += CELULA
			var p := Vector2(s.x, s.z) + dir * t
			if _fora.has(Vector2i(floori((p.x - X0) / CELULA), floori((p.y - Z0) / CELULA))):
				break
		perto = minf(perto, t)
	var v: float = smoothstep(SAIDA_PERTO, SAIDA_LONGE, perto)
	_enterro_por_nome[s.nome] = v
	return v
