class_name Terreno
extends RefCounted
## Chão da praça com relevo, grama e lama, tudo decidido por Perlin noise.
##
## Três máscaras (FastNoiseLite, Perlin + fBm) cobrem a praça: GRAMA, LAMA e RELEVO.
##  - A lama é o fundo dos BURACOS: a mesma máscara que pinta a lama no shader escava o chão,
##    então cada poça está num buraco e cada buraco tem uma poça. A parede do buraco é a pedra
##    molhada (a faixa "úmida" do shader).
##  - O relevo (terceira máscara) levanta colinas leves fora dos buracos.
##  - A grama nasce nas manchas da máscara de grama, sobre a altura do chão.
## Os limiares saem de percentis das máscaras, o que fixa as coberturas (≈32 % grama, ≈9 % lama,
## ≈40 % colinas) seja qual for a semente.
##
## O terreno fica plano junto aos muros e às construções (casas, torre, poço, barris...), para que
## nada flutue nem fique enterrado. A colisão é a própria malha (trimesh), então o que se vê é o
## que se pisa. O ruído não otimiza nada sozinho: o custo baixo vem do MultiMesh da grama (uma
## chamada de desenho) e de a malha ser gerada uma vez, no carregamento.

const LADO := 90.0                 # lado do mundo coberto pelas máscaras (m), centrado em 0
const RESOLUCAO := 512
const COBERTURA_GRAMA := 0.32
const COBERTURA_LAMA := 0.09
const COBERTURA_RELEVO := 0.40
const LIMITE := 38.6               # só dentro dos muros
const CELULA_GRAMA := 0.5          # um tufo por célula de 0,5 m (4 por m²) no miolo da mancha
const SEMENTE_GRAMA := 7
const SEMENTE_LAMA := 21
const SEMENTE_RELEVO := 33
const FREQ_GRAMA := 0.022          # por pixel: manchas de ~8 m
const FREQ_LAMA := 0.03            # poças menores, de ~5 m
const FREQ_RELEVO := 0.012         # colinas largas, de ~15 m

# Relevo
const MALHA := 100.0               # lado da malha do chão (m); passa dos muros
const CELULA := 0.5                # lado de cada quadrado da malha (m)
const AMPLITUDE_RELEVO := 0.45     # altura máxima das colinas (m)
const PROFUNDIDADE_BURACO := 0.40  # fundo dos buracos de lama (m)
const FAIXA_PAREDE := 0.14         # largura (em valor da máscara) da parede, acima do corte da lama
const FUNDO_BURACO := 0.05         # a partir de corte + isto o buraco já está no fundo
const RECUO_COLINA := 0.22         # as colinas vão a zero esta distância (em valor da máscara) antes da parede
const PLANO_BORDA_INI := 36.0      # a partir daqui o terreno vai aplainando rumo aos muros...
const PLANO_BORDA_FIM := 39.0      # ...e é totalmente plano a partir daqui
const PLANO_DISTANCIA := 2.5       # distância às construções em que volta a ser relevo cheio

# Blocos (o que o motor consegue descartar quando está fora da tela)
const BLOCO := 50                  # células da malha por bloco do chão (25 m): uma malha por bloco
const GRAMA_BLOCO := 16.0          # lado (m) de cada bloco de grama: um MultiMesh por bloco
# Nível de detalhe da grama pela distância ao jogador (do bloco mais próximo, não do centro dele)
const GRAMA_PERTO := 12.0          # até aqui: todos os tufos
const GRAMA_MEDIO := 20.0          # daqui até aqui: metade; além: um quarto
const GRAMA_FRACAO_MEDIO := 0.5
const GRAMA_FRACAO_LONGE := 0.25

const PEDRA := "res://assets/environment/lapa_Lapa_pedra.png"
const SHADER_CHAO := "res://shaders/terreno.gdshader"
const SHADER_GRAMA := "res://shaders/grama.gdshader"

## O terreno em uso: Gore, a cena principal e os testes perguntam a altura por aqui.
static var atual: Terreno

var img_grama: Image
var img_lama: Image
var img_relevo: Image
var corte_grama := 0.0
var corte_lama := 0.0
var corte_relevo := 0.0
var tufos := 0
var inclinacao_max := 0.0          # maior declive da malha (tangente do ângulo)
var tempo_construcao_ms := 0
var chao: Node3D                   # contém um MeshInstance3D por bloco ("Bloco_i_j")
var corpo: StaticBody3D
var grama: Node3D                  # contém um MultiMeshInstance3D por bloco de grama ("Grama_i_j")

var _d_grama: PackedByteArray
var _buffer_grama := PackedFloat32Array()   # dados dos tufos: FLOATS_TUFO floats cada (ver _espalhar_grama)
var _grama_cortes := PackedInt32Array()     # onde cada bloco de grama começa no buffer (em tufos); tem blocos+1 itens
var _grama_celulas: Array[Dictionary] = []  # {mm, centro, total}: o que o nível de detalhe precisa
const FLOATS_TUFO := 16                     # 12 da matriz 3x4 + 4 da cor RGBA
var _d_lama: PackedByteArray
var _d_relevo: PackedByteArray
var _distancia: Callable
var _n := 0                        # vértices por lado
var _alturas: PackedFloat32Array
var _planos: PackedByteArray       # planura por vértice, 0..255 (255 = relevo cheio)

## Onde o terreno nasceu: "arquivo" (assado, rápido) ou "gerado" (calculado no carregamento).
var origem_dados := ""
var assinatura := ""

## Arquivo com o terreno pré-calculado. Para refazer: godot --headless --script res://tools/assar_terreno.gd
const ARQUIVO_ASSADO := "res://assets/terreno/praca.res"
## Ignora o arquivo assado e calcula tudo (é o que a ferramenta de assar e os testes usam).
static var forcar_geracao := false


## `ocupado`: Callable(x, z) -> bool; `distancia`: Callable(x, z) -> float, distância até a
## construção mais próxima (0 dentro dela). Ambos vêm de LevelBuilder, assim como
## `assinatura_nivel`, o hash das construções (para saber se o arquivo assado ainda vale).
func construir(pai: Node3D, ocupado: Callable, distancia: Callable = Callable(), assinatura_nivel := "") -> void:
	var inicio := Time.get_ticks_msec()
	_marca_ms = inicio
	_distancia = distancia
	assinatura = _assinatura(assinatura_nivel)
	var assado := _carregar_assado()
	# As máscaras vêm sempre do FastNoiseLite (código nativo, poucos ms): são necessárias ao shader
	# e às consultas (grama_em, lama_em...) e guardá-las pesaria ~0,8 MB no download.
	img_grama = _gerar(SEMENTE_GRAMA, FREQ_GRAMA)
	img_lama = _gerar(SEMENTE_LAMA, FREQ_LAMA)
	img_relevo = _gerar(SEMENTE_RELEVO, FREQ_RELEVO)
	_d_grama = img_grama.get_data()
	_d_lama = img_lama.get_data()
	_d_relevo = img_relevo.get_data()
	_fase("1 máscaras de ruído (3 imagens 512x512, nativo)")
	if assado != null:
		origem_dados = "arquivo"
		corte_grama = assado.corte_grama
		corte_lama = assado.corte_lama
		corte_relevo = assado.corte_relevo
		inclinacao_max = assado.inclinacao_max
		_n = assado.n
		_alturas = assado.alturas
		_planos = assado.planos
		_fase("2 limiares + alturas + planura (lidos do arquivo)")
	else:
		origem_dados = "gerado"
		corte_grama = _corte(_d_grama, COBERTURA_GRAMA)
		corte_lama = _corte(_d_lama, COBERTURA_LAMA)
		corte_relevo = _corte(_d_relevo, COBERTURA_RELEVO)
		_fase("2 limiares por percentil (histogramas)")
		_calcular_grade()
		_fase("3 alturas da grade (201x201)")
	_criar_chao(pai)
	atual = self
	if assado != null:
		tufos = assado.tufos
		_buffer_grama = assado.grama_buffer
		_grama_cortes = assado.grama_cortes
	else:
		_espalhar_grama(ocupado)
	_montar_grama(pai)
	_fase("6 grama (" + ("MultiMesh lido do arquivo" if assado != null else "espalhar + MultiMesh") + ")")
	tempo_construcao_ms = Time.get_ticks_msec() - inicio


## Hash dos parâmetros do terreno + construções do nível. Muda se qualquer coisa que influencie
## altura, máscara ou grama mudar, e então o arquivo assado deixa de valer.
func _assinatura(assinatura_nivel: String) -> String:
	var parametros := [LADO, RESOLUCAO, COBERTURA_GRAMA, COBERTURA_LAMA, COBERTURA_RELEVO, LIMITE, CELULA_GRAMA,
		SEMENTE_GRAMA, SEMENTE_LAMA, SEMENTE_RELEVO, FREQ_GRAMA, FREQ_LAMA, FREQ_RELEVO, MALHA, CELULA,
		AMPLITUDE_RELEVO, PROFUNDIDADE_BURACO, FAIXA_PAREDE, FUNDO_BURACO, RECUO_COLINA, PLANO_BORDA_INI,
		PLANO_BORDA_FIM, PLANO_DISTANCIA, GRAMA_BLOCO, assinatura_nivel]
	return str(parametros).sha256_text()


## O arquivo assado, se existir e ainda valer para estes parâmetros; senão null.
func _carregar_assado() -> TerrenoAssado:
	if forcar_geracao or assinatura == "" or not ResourceLoader.exists(ARQUIVO_ASSADO):
		return null
	var r := ResourceLoader.load(ARQUIVO_ASSADO) as TerrenoAssado
	if r == null:
		return null
	# Arquivo sem os dados da grama (ou truncado) não vale: melhor gerar do zero que ficar sem grama.
	var blocos := _grama_lado() * _grama_lado()
	var incompleto := r.tufos <= 0 or r.grama_buffer.size() != r.tufos * FLOATS_TUFO
	incompleto = incompleto or r.grama_cortes.size() != blocos + 1 or r.grama_cortes[blocos] != r.tufos
	if incompleto:
		push_warning("Terreno assado sem os dados da grama: gerando do zero. Rode tools/assar_terreno.gd.")
		return null
	if r.assinatura != assinatura:
		push_warning("Terreno assado desatualizado (parâmetros ou construções mudaram): gerando do zero. Rode tools/assar_terreno.gd.")
		return null
	return r


## Grava o terreno atual (que deve ter sido GERADO, não lido) no arquivo assado.
func assar(caminho: String) -> int:
	if origem_dados != "gerado":
		push_error("Só se assa um terreno gerado (use Terreno.forcar_geracao = true).")
		return ERR_INVALID_PARAMETER
	var dados := TerrenoAssado.new()
	dados.assinatura = assinatura
	dados.n = _n
	dados.alturas = _alturas
	dados.planos = _planos
	dados.corte_grama = corte_grama
	dados.corte_lama = corte_lama
	dados.corte_relevo = corte_relevo
	dados.inclinacao_max = inclinacao_max
	dados.tufos = tufos
	dados.grama_buffer = _buffer_grama
	dados.grama_cortes = _grama_cortes
	DirAccess.make_dir_recursive_absolute(caminho.get_base_dir())
	return ResourceSaver.save(dados, caminho, ResourceSaver.FLAG_COMPRESS)


## Tempo gasto em cada fase da construção (ms), para saber o que vale assar em arquivo.
var fases: Dictionary = {}
var _marca_ms := 0


func _fase(nome: String) -> void:
	var agora := Time.get_ticks_msec()
	fases[nome] = agora - _marca_ms
	_marca_ms = agora


func _gerar(semente: int, frequencia: float) -> Image:
	var ruido := FastNoiseLite.new()
	ruido.noise_type = FastNoiseLite.TYPE_PERLIN
	ruido.seed = semente
	ruido.frequency = frequencia
	ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	ruido.fractal_octaves = 3
	var img := ruido.get_image(RESOLUCAO, RESOLUCAO, false, false, true)
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	return img


## Valor (0..1) acima do qual fica a fração `cobertura` dos pixels.
func _corte(dados: PackedByteArray, cobertura: float) -> float:
	var histograma := PackedInt32Array()
	histograma.resize(256)
	for b in dados:
		histograma[b] += 1
	var alvo := int(dados.size() * cobertura)
	var acumulado := 0
	for i in range(255, -1, -1):
		acumulado += histograma[i]
		if acumulado >= alvo:
			return float(i) / 255.0
	return 1.0


## Valor da máscara no ponto (x, z) do mundo, no mesmo mapeamento que o shader usa.
func _amostra_dados(dados: PackedByteArray, x: float, z: float) -> float:
	var px := clampi(int((x + LADO * 0.5) / LADO * RESOLUCAO), 0, RESOLUCAO - 1)
	var pz := clampi(int((z + LADO * 0.5) / LADO * RESOLUCAO), 0, RESOLUCAO - 1)
	return float(dados[pz * RESOLUCAO + px]) / 255.0


func grama_em(x: float, z: float) -> float:
	return _amostra_dados(_d_grama, x, z)


func lama_em(x: float, z: float) -> float:
	return _amostra_dados(_d_lama, x, z)


func relevo_em(x: float, z: float) -> float:
	return _amostra_dados(_d_relevo, x, z)


# --- Relevo -------------------------------------------------------------------------------

## Quanto do relevo vale neste ponto (0 = plano, 1 = cheio): aplaina rumo aos muros e perto
## das construções.
func _planura(x: float, z: float) -> float:
	var borda := 1.0 - smoothstep(PLANO_BORDA_INI, PLANO_BORDA_FIM, maxf(absf(x), absf(z)))
	if borda <= 0.0:
		return 0.0
	var d := 99.0
	if _distancia.is_valid():
		d = _distancia.call(x, z)
	return borda * smoothstep(0.0, PLANO_DISTANCIA, d)


## Quanto este ponto é buraco (0 = chão, 1 = fundo). Mesma máscara e mesmo corte da lama.
func _buraco(l: float) -> float:
	return smoothstep(corte_lama - FAIXA_PAREDE, corte_lama + FUNDO_BURACO, l)


## Altura "crua" (antes da planura): colinas fora dos buracos, fundo dentro deles.
func _altura_crua(x: float, z: float) -> float:
	var buraco := _buraco(lama_em(x, z))
	var l := lama_em(x, z)
	var colina := smoothstep(corte_relevo, corte_relevo + 0.22, relevo_em(x, z)) * AMPLITUDE_RELEVO
	# Sem isto uma colina encostada num buraco cairia 85 cm em menos de 1 m (parede de ~60°)
	colina *= 1.0 - smoothstep(corte_lama - FAIXA_PAREDE - RECUO_COLINA, corte_lama - FAIXA_PAREDE, l)
	return lerpf(colina, -PROFUNDIDADE_BURACO, buraco)


func _calcular_grade() -> void:
	_n = int(MALHA / CELULA) + 1
	_alturas = PackedFloat32Array()
	_alturas.resize(_n * _n)
	_planos = PackedByteArray()
	_planos.resize(_n * _n)
	var meio := MALHA * 0.5
	for j in _n:
		for i in _n:
			var x := -meio + i * CELULA
			var z := -meio + j * CELULA
			var crua := _altura_crua(x, z)
			var plano := 1.0
			if absf(crua) > 0.002 or absf(x) > PLANO_BORDA_INI or absf(z) > PLANO_BORDA_INI:
				plano = _planura(x, z)    # só onde importa: poupa o laço sobre as construções
			_planos[j * _n + i] = int(roundf(plano * 255.0))
			_alturas[j * _n + i] = crua * plano
	# Maior declive entre vértices vizinhos
	for j in _n - 1:
		for i in _n - 1:
			var h := _alturas[j * _n + i]
			inclinacao_max = maxf(inclinacao_max, absf(_alturas[j * _n + i + 1] - h) / CELULA)
			inclinacao_max = maxf(inclinacao_max, absf(_alturas[(j + 1) * _n + i] - h) / CELULA)


func _bilinear_bytes(grade: PackedByteArray, x: float, z: float) -> float:
	var meio := MALHA * 0.5
	var u := clampf((x + meio) / CELULA, 0.0, _n - 1.001)
	var v := clampf((z + meio) / CELULA, 0.0, _n - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var a := lerpf(grade[j * _n + i], grade[j * _n + i + 1], fu)
	var b := lerpf(grade[(j + 1) * _n + i], grade[(j + 1) * _n + i + 1], fu)
	return lerpf(a, b, fv) / 255.0


## Altura do chão em (x, z): exatamente a da malha e da colisão. Interpola pelos MESMOS
## triângulos da malha (diagonal b-c de cada célula), não bilinear: em encostas a diferença
## entre os dois passava de 4 cm.
func altura(x: float, z: float) -> float:
	var meio := MALHA * 0.5
	var u := clampf((x + meio) / CELULA, 0.0, _n - 1.001)
	var v := clampf((z + meio) / CELULA, 0.0, _n - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var a := _alturas[j * _n + i]
	var b := _alturas[j * _n + i + 1]
	var c := _alturas[(j + 1) * _n + i]
	var d := _alturas[(j + 1) * _n + i + 1]
	if fu + fv <= 1.0:
		return a + (b - a) * fu + (c - a) * fv       # triângulo a-b-c
	return d + (b - d) * (1.0 - fv) + (c - d) * (1.0 - fu)   # triângulo b-d-c


func normal(x: float, z: float) -> Vector3:
	var e := CELULA
	return Vector3(altura(x - e, z) - altura(x + e, z), 2.0 * e, altura(x, z - e) - altura(x, z + e)).normalized()


func planura_em(x: float, z: float) -> float:
	return _bilinear_bytes(_planos, x, z)


## True na poça de lama: dentro do corte da máscara e onde o terreno não foi aplainado.
func em_lama(x: float, z: float) -> bool:
	return lama_em(x, z) >= corte_lama and planura_em(x, z) >= 0.75


static func altura_em(x: float, z: float) -> float:
	return atual.altura(x, z) if atual != null else 0.0


static func normal_em(x: float, z: float) -> Vector3:
	return atual.normal(x, z) if atual != null else Vector3.UP


# --- Malha, colisão e shader --------------------------------------------------------------

func _criar_chao(pai: Node3D) -> void:
	var meio := MALHA * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_CHAO)
	mat.set_shader_parameter("pedra", load(PEDRA))
	mat.set_shader_parameter("mapa_grama", ImageTexture.create_from_image(img_grama))
	mat.set_shader_parameter("mapa_lama", ImageTexture.create_from_image(img_lama))
	mat.set_shader_parameter("mapa_plano", _textura_planos())
	mat.set_shader_parameter("origem", Vector2(-LADO * 0.5, -LADO * 0.5))
	mat.set_shader_parameter("lado", LADO)
	mat.set_shader_parameter("origem_plano", Vector2(-meio, -meio))
	mat.set_shader_parameter("lado_plano", MALHA)
	mat.set_shader_parameter("corte_grama", corte_grama)
	mat.set_shader_parameter("corte_lama", corte_lama)
	mat.set_shader_parameter("faixa_parede", FAIXA_PAREDE)
	_fase("4a material e texturas do chão")

	# O chão é uma malha por bloco de BLOCO x BLOCO células (25 m). Uma malha só (80 mil triângulos)
	# é desenhada inteira mesmo com a câmera isométrica vendo uns 7 % dela; em blocos, o motor
	# descarta os que estão fora da tela. Altura e normal de cada vértice vêm da grade inteira,
	# então os vértices das bordas coincidem nos dois lados: não há fresta. Cada bloco também só
	# recebe as luzes que o alcançam, em vez de todas.
	chao = Node3D.new()
	chao.name = "ChaoVisual"
	pai.add_child(chao)
	var blocos := ceili(float(_n - 1) / BLOCO)
	for bj in blocos:
		for bi in blocos:
			chao.add_child(_malha_bloco(bi, bj, mat))
	_fase("4b malha do chão (%d blocos)" % (blocos * blocos))

	# Colisão = a grade de alturas (o que se vê é o que se pisa). O nome "Chao" é usado pela
	# detecção de paredes na frente do personagem, que ignora o chão.
	corpo = StaticBody3D.new()
	corpo.name = "Chao"
	var col := CollisionShape3D.new()
	# HeightMapShape3D lê a MESMA grade de alturas: não há BVH de 80 mil triângulos para construir
	# (era ~210-260 ms) e as consultas de colisão são mais baratas. A célula é de 1 unidade: a escala
	# do CollisionShape3D leva para 0,5 m.
	var forma := HeightMapShape3D.new()
	forma.map_width = _n
	forma.map_depth = _n
	forma.map_data = _alturas
	col.shape = forma
	col.scale = Vector3(CELULA, 1.0, CELULA)
	_fase("5 colisão (HeightMapShape3D)")
	corpo.add_child(col)
	pai.add_child(corpo)


## A malha de um bloco do chão (bi, bj contam blocos, não vértices).
func _malha_bloco(bi: int, bj: int, mat: Material) -> MeshInstance3D:
	var meio := MALHA * 0.5
	var i0 := bi * BLOCO
	var j0 := bj * BLOCO
	var i1 := mini(i0 + BLOCO, _n - 1)
	var j1 := mini(j0 + BLOCO, _n - 1)
	var nx := i1 - i0 + 1
	var nz := j1 - j0 + 1
	var vertices := PackedVector3Array()
	var normais := PackedVector3Array()
	vertices.resize(nx * nz)
	normais.resize(nx * nz)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k := (j - j0) * nx + (i - i0)
			vertices[k] = Vector3(-meio + i * CELULA, _alturas[j * _n + i], -meio + j * CELULA)
			var hl := _alturas[j * _n + maxi(i - 1, 0)]
			var hr := _alturas[j * _n + mini(i + 1, _n - 1)]
			var hc := _alturas[maxi(j - 1, 0) * _n + i]
			var hb := _alturas[mini(j + 1, _n - 1) * _n + i]
			normais[k] = Vector3(hl - hr, 2.0 * CELULA, hc - hb).normalized()
	var indices := PackedInt32Array()
	indices.resize((nx - 1) * (nz - 1) * 6)
	var q := 0
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			# Sentido horário visto de cima = face da frente no Godot (diagonal b-c, como altura())
			indices[q] = a
			indices[q + 1] = b
			indices[q + 2] = c
			indices[q + 3] = b
			indices[q + 4] = d
			indices[q + 5] = c
			q += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normais
	arrays[Mesh.ARRAY_INDEX] = indices
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	malha.surface_set_material(0, mat)
	var no := MeshInstance3D.new()
	no.name = "Bloco_%d_%d" % [bi, bj]
	no.mesh = malha
	# O chão não projeta sombra: sem isto a malha era redesenhada em cada passada de sombra
	# (4 braseiros em cubo + sol), ~20 vezes por frame. Continua RECEBENDO sombra.
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return no


## Fator de planura por vértice como textura L8, para o shader esconder a lama onde o terreno
## foi aplainado (o buraco ali é raso, então a poça também some).
func _textura_planos() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(_n, _n, false, Image.FORMAT_L8, _planos))


# --- Grama --------------------------------------------------------------------------------

## Blocos de grama por lado.
func _grama_lado() -> int:
	return ceili(2.0 * LIMITE / GRAMA_BLOCO)


## Decide onde nasce cada tufo e guarda os dados já no formato do MultiMesh (`_buffer_grama`),
## agrupados por bloco de GRAMA_BLOCO m (`_grama_cortes` diz onde cada bloco começa) e embaralhados
## dentro de cada bloco: qualquer prefixo de um bloco é uma amostra uniforme dele, o que permite o
## nível de detalhe mostrar só os primeiros N tufos. Não toca no renderizador: funciona igual em
## --headless (é daqui que o arquivo assado sai).
func _espalhar_grama(ocupado: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var lado := _grama_lado()
	var por_bloco: Array[PackedFloat32Array] = []
	for b in lado * lado:
		por_bloco.append(PackedFloat32Array())
	var n := int(2.0 * LIMITE / CELULA_GRAMA)
	for i in n:
		for k in n:
			var x := -LIMITE + (i + rng.randf()) * CELULA_GRAMA
			var z := -LIMITE + (k + rng.randf()) * CELULA_GRAMA
			var g := grama_em(x, z)
			var l := lama_em(x, z)
			# Folhas só dentro do verde (margem de 0,02) e longe da lama (margem de 0,05)
			if g < corte_grama + 0.02 or l > corte_lama - 0.05:
				continue
			# Rarefeita na borda da mancha, densa no miolo
			if rng.randf() > smoothstep(corte_grama, corte_grama + 0.14, g):
				continue
			if ocupado.is_valid() and ocupado.call(x, z):
				continue
			var escala_h := rng.randf_range(0.8, 1.3)
			var escala_v := rng.randf_range(0.65, 1.5)
			var base := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(escala_h, escala_v, escala_h))
			var o := Vector3(x, altura(x, z), z)
			var cor := Color(rng.randf_range(0.8, 1.1), rng.randf_range(0.85, 1.15), rng.randf_range(0.7, 1.0))
			var bi := clampi(int((x + LIMITE) / GRAMA_BLOCO), 0, lado - 1)
			var bj := clampi(int((z + LIMITE) / GRAMA_BLOCO), 0, lado - 1)
			# Formato do buffer do MultiMesh (TRANSFORM_3D + cores): a matriz 3x4 por LINHAS
			# (cada linha: os três eixos da base e a origem), depois RGBA.
			por_bloco[bj * lado + bi].append_array([base.x.x, base.y.x, base.z.x, o.x,
				base.x.y, base.y.y, base.z.y, o.y,
				base.x.z, base.y.z, base.z.z, o.z,
				cor.r, cor.g, cor.b, cor.a])
	var buffer := PackedFloat32Array()
	var cortes := PackedInt32Array([0])
	for b in lado * lado:
		var dados := por_bloco[b]
		var m := dados.size() / FLOATS_TUFO
		var ordem := PackedInt32Array()
		ordem.resize(m)
		for t in m:
			ordem[t] = t
		for t in range(m - 1, 0, -1):          # Fisher-Yates com o mesmo gerador: determinístico
			var r := rng.randi_range(0, t)
			var troca := ordem[t]
			ordem[t] = ordem[r]
			ordem[r] = troca
		for t in m:
			buffer.append_array(dados.slice(ordem[t] * FLOATS_TUFO, (ordem[t] + 1) * FLOATS_TUFO))
		cortes.append(buffer.size() / FLOATS_TUFO)
	_buffer_grama = buffer
	_grama_cortes = cortes
	tufos = buffer.size() / FLOATS_TUFO


## Cria um MultiMesh por bloco de grama a partir de `_buffer_grama`. O motor descarta os blocos
## fora da tela (antes era um MultiMesh só, sempre desenhado inteiro).
func _montar_grama(pai: Node3D) -> void:
	grama = Node3D.new()
	grama.name = "Grama"
	pai.add_child(grama)
	_grama_celulas.clear()
	var malha := _malha_tufo()           # uma só, compartilhada por todos os blocos
	var lado := _grama_lado()
	for b in lado * lado:
		var a := _grama_cortes[b]
		var z := _grama_cortes[b + 1]
		if z <= a:
			continue
		var bi := b % lado
		var bj := b / lado
		var x0 := -LIMITE + bi * GRAMA_BLOCO
		var z0 := -LIMITE + bj * GRAMA_BLOCO
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = malha
		mm.instance_count = z - a
		mm.buffer = _buffer_grama.slice(a * FLOATS_TUFO, z * FLOATS_TUFO)
		# Caixa de culling do bloco: o relevo vai de -0,4 a +0,45 m e um tufo tem até ~0,85 m
		mm.custom_aabb = AABB(Vector3(x0 - 0.5, -0.9, z0 - 0.5), Vector3(GRAMA_BLOCO + 1.0, 2.3, GRAMA_BLOCO + 1.0))
		var no := MultiMeshInstance3D.new()
		no.name = "Grama_%d_%d" % [bi, bj]
		no.multimesh = mm
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grama.add_child(no)
		_grama_celulas.append({"mm": mm, "centro": Vector2(x0 + GRAMA_BLOCO * 0.5, z0 + GRAMA_BLOCO * 0.5), "total": z - a})


## Nível de detalhe da grama: quanto mais longe do jogador (onde o tilt-shift já borra), menos
## tufos. Cada bloco mostra só os primeiros N dos seus tufos (embaralhados na geração).
## Barato: ~25 blocos; chamar poucas vezes por segundo.
func atualizar_lod(centro: Vector3) -> void:
	var p := Vector2(centro.x, centro.z)
	var meia := GRAMA_BLOCO * 0.5
	for c in _grama_celulas:
		var q: Vector2 = c.centro
		# Distância até o ponto do bloco mais próximo do jogador (0 se estiver dentro dele)
		var d := Vector2(maxf(absf(p.x - q.x) - meia, 0.0), maxf(absf(p.y - q.y) - meia, 0.0)).length()
		var fracao := 1.0
		if d > GRAMA_MEDIO:
			fracao = GRAMA_FRACAO_LONGE
		elif d > GRAMA_PERTO:
			fracao = GRAMA_FRACAO_MEDIO
		(c.mm as MultiMesh).visible_instance_count = -1 if fracao >= 1.0 else int(ceil(c.total * fracao))


## Quantos tufos estão sendo desenhados (para testes e medições).
func tufos_visiveis() -> int:
	var soma := 0
	for c in _grama_celulas:
		var v: int = (c.mm as MultiMesh).visible_instance_count
		soma += c.total if v < 0 else v
	return soma


## Um tufo: quatro folhas de cinco vértices (base, meio, ponta), levemente inclinadas.
func _malha_tufo() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normais := PackedVector3Array()
	var cores := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var cor_base := Color(0.20, 0.30, 0.09)
	var cor_ponta := Color(0.34, 0.46, 0.13)
	for b in 4:
		var angulo := b * TAU / 4.0 + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(angulo), 0.0, sin(angulo))
		var lat := Vector3(-dir.z, 0.0, dir.x)
		var altura_folha := rng.randf_range(0.38, 0.55)
		var inclina := rng.randf_range(0.05, 0.18)
		var desloc := dir * rng.randf_range(0.02, 0.1)
		var largura := 0.045
		var pontos := [
			[desloc - lat * largura, 0.0],
			[desloc + lat * largura, 0.0],
			[desloc + dir * inclina * 0.5 + Vector3(0, altura_folha * 0.5, 0) - lat * largura * 0.7, 0.5],
			[desloc + dir * inclina * 0.5 + Vector3(0, altura_folha * 0.5, 0) + lat * largura * 0.7, 0.5],
			[desloc + dir * inclina + Vector3(0, altura_folha, 0), 1.0],
		]
		var o := vertices.size()
		for ponto in pontos:
			vertices.append(ponto[0])
			normais.append(Vector3.UP)
			uvs.append(Vector2(0.0, ponto[1]))
			cores.append(cor_base.lerp(cor_ponta, ponto[1]))
		indices.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2, o + 2, o + 3, o + 4])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normais
	arrays[Mesh.ARRAY_COLOR] = cores
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_GRAMA)
	malha.surface_set_material(0, mat)
	return malha
