class_name Aparencia
extends RefCounted
## Aparência do camponês da linhagem (e, com outras paletas, dos famintos: sortear_faminto). Quando um morre, um parente assume: cada um sai com pele,
## cabelo, barba e roupas sorteados destas paletas, e o herdeiro "puxa a família" (herdar()).
##
## A textura do herói não tem cor. personagem_detalhe.png guarda só luz e sombra (dobras, costuras,
## traços do rosto) e personagem_regioes.png diz a que parte do corpo cada pixel pertence; o shader
## (shaders/personagem.gdshader) pinta cada região com a cor guardada aqui. Um herdeiro novo é só
## outro dicionário de cores: mesma malha, mesmas duas imagens. O corte de cabelo é a única parte com
## malha própria (scripts/cabelo.gd); a chave "corte" diz qual.
##
## Uso:
##   var ap := Aparencia.sortear()            # primeiro da linhagem
##   var filho := Aparencia.herdar(ap)        # quem assume depois da morte
##   Aparencia.aplicar(modelo, filho)         # pinta o corpo e põe o cabelo

const SHADER := preload("res://shaders/personagem.gdshader")
const TEXTURA_DETALHE := preload("res://assets/characters/personagem_detalhe.png")
const TEXTURA_REGIOES := preload("res://assets/characters/personagem_regioes.png")

## Ordem dos índices no mapa de regiões (canal R = índice * 16). Não reordenar: a imagem depende dela.
const REGIOES := ["pele", "cabelo", "camisa", "calca", "cinto", "sapato", "faixas", "metal",
	"barba", "queixo", "bigode"]
## Partes da barba que cada estilo pinta com a cor do cabelo (o resto fica cor de pele).
## barba = maxilar e costeletas, queixo = cavanhaque, bigode = lábio de cima com as pontas caídas.
const PARTES_DO_ESTILO := {
	"sem": [],
	"bigode": ["bigode"],
	"cavanhaque": ["bigode", "queixo"],
	"cheia": ["bigode", "queixo", "barba"],
}

# --- Paletas (ajuste à vontade) -----------------------------------------------------------------
## Pele e cabelo vão do mais claro ao mais escuro: o herdeiro anda no máximo um passo na lista.
const PELES := [Color("f1c9a5"), Color("e0ac84"), Color("c68863"), Color("a86a48"), Color("8a5236"), Color("6b3e28")]
const CABELOS := [Color("d8c79f"), Color("c9a063"), Color("a8743f"), Color("8c3b1f"), Color("7a5230"),
	Color("5a3a22"), Color("3a2618"), Color("1f1611")]
const CABELO_GRISALHO := Color("8a8580")
## Roupa de camponês: linho e lã crus ou tingidos com corantes da época (garança, ísatis, gualda, nogueira).
const CAMISAS := [Color("d8cfb8"), Color("bfb39a"), Color("8a7f68"), Color("7c3b2a"), Color("4f5f3a"),
	Color("3f4f6b"), Color("a68a4a"), Color("6b4a36")]
const CALCAS := [Color("5a4a3a"), Color("4a4038"), Color("6b5a44"), Color("3b3a35"), Color("57503f"),
	Color("3d4a5a"), Color("5e3b2c")]
const FAIXAS := [Color("cfc3a8"), Color("a89a7e"), Color("7d6f58"), Color("5a4f40")]
const CINTOS := [Color("4a3020"), Color("5c3b22"), Color("3a2a1e"), Color("6e4a2c")]
const SAPATOS := [Color("3b2a1d"), Color("4d3524"), Color("2e241c"), Color("5a4330")]
const FERRO := Color("8a8a85")

## Famintos: pele sem sangue, do cinza-esverdeado ao arroxeado, e roupa de camponês desbotada.
const PELES_FAMINTO := [Color("76786a"), Color("696f60"), Color("807c6e"), Color("5f6559"), Color("6f676e"), Color("857b66")]
const CABELOS_FAMINTO := [Color("3a342c"), Color("26221e"), Color("5c5448"), Color("7d7768")]
const DESBOTE := 0.68                     # quanto a roupa perde de cor (0 = nova)
## Poucas malhas de cabelo, e só as leves: cada uma é uma chamada de desenho a mais. Careca e raspado são
## só pintura.
const CORTES_FAMINTO := {"careca": 0.40, "raspado": 0.28, "franja": 0.16, "lateral": 0.16}

# --- Chances --------------------------------------------------------------------------------------
## Peso de cada estilo de barba no sorteio (não precisa somar 1).
const ESTILOS_BARBA := {"sem": 0.35, "bigode": 0.2, "cavanhaque": 0.2, "cheia": 0.25}
const CHANCE_GRISALHO := 0.08
const CHANCE_FAIXAS_DA_CALCA := 0.3      # perneiras da mesma cor da calça (some o contraste na canela)
const CHANCE_MESMA_PELE := 0.7           # herdeiro: mesma pele do parente; senão um tom vizinho
const CHANCE_MESMO_CABELO := 0.45        # herdeiro: mesmo cabelo; senão um tom vizinho


static func _rng(rng: RandomNumberGenerator) -> RandomNumberGenerator:
	if rng != null:
		return rng
	var novo := RandomNumberGenerator.new()
	novo.randomize()
	return novo


static func _escolher(lista: Array, rng: RandomNumberGenerator) -> Color:
	return lista[rng.randi_range(0, lista.size() - 1)]


## Um passo para o lado na lista (ou o mesmo, se não achar a cor).
static func _vizinho(lista: Array, cor: Color, rng: RandomNumberGenerator) -> Color:
	var i := lista.find(cor)
	if i < 0:
		return _escolher(lista, rng)
	var j := clampi(i + (1 if rng.randf() < 0.5 else -1), 0, lista.size() - 1)
	return lista[j]


static func _sortear_roupa(ap: Dictionary, rng: RandomNumberGenerator) -> void:
	ap["camisa"] = _escolher(CAMISAS, rng)
	ap["calca"] = _escolher(CALCAS, rng)
	ap["faixas"] = ap["calca"] if rng.randf() < CHANCE_FAIXAS_DA_CALCA else _escolher(FAIXAS, rng)
	ap["cinto"] = _escolher(CINTOS, rng)
	ap["sapato"] = _escolher(SAPATOS, rng)
	ap["metal"] = FERRO


static func _sortear_barba(ap: Dictionary, rng: RandomNumberGenerator) -> void:
	var total := 0.0
	for e in ESTILOS_BARBA:
		total += ESTILOS_BARBA[e]
	var sorteio := rng.randf() * total
	var estilo: String = ESTILOS_BARBA.keys()[-1]
	for e in ESTILOS_BARBA:
		sorteio -= ESTILOS_BARBA[e]
		if sorteio < 0.0:
			estilo = e
			break
	pintar_barba(ap, estilo)


## Aplica um estilo de barba (chave de PARTES_DO_ESTILO) ao dicionário, com a cor do cabelo.
static func pintar_barba(ap: Dictionary, estilo: String) -> void:
	ap["estilo_barba"] = estilo
	for parte in ["barba", "queixo", "bigode"]:
		ap[parte] = ap["cabelo"] if (PARTES_DO_ESTILO[estilo] as Array).has(parte) else ap["pele"]


## Primeiro camponês da linhagem: tudo sorteado.
static func sortear(rng: RandomNumberGenerator = null) -> Dictionary:
	rng = _rng(rng)
	var ap := {}
	ap["pele"] = _escolher(PELES, rng)
	ap["cabelo"] = CABELO_GRISALHO if rng.randf() < CHANCE_GRISALHO else _escolher(CABELOS, rng)
	_sortear_roupa(ap, rng)
	_sortear_barba(ap, rng)
	ap["corte"] = Cabelo.sortear(rng, ap["cabelo"] == CABELO_GRISALHO)
	return ap


## Parente que assume depois da morte: pele e cabelo da família (iguais ou um tom ao lado),
## roupa, barba e corte de cabelo novos.
static func herdar(anterior: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	rng = _rng(rng)
	var ap := {}
	ap["pele"] = anterior["pele"] if rng.randf() < CHANCE_MESMA_PELE else _vizinho(PELES, anterior["pele"], rng)
	if anterior["cabelo"] == CABELO_GRISALHO or rng.randf() < CHANCE_MESMO_CABELO:
		ap["cabelo"] = _escolher(CABELOS, rng) if anterior["cabelo"] == CABELO_GRISALHO else anterior["cabelo"]
	else:
		ap["cabelo"] = _vizinho(CABELOS, anterior["cabelo"], rng)
	_sortear_roupa(ap, rng)
	_sortear_barba(ap, rng)
	ap["corte"] = Cabelo.sortear(rng, ap["cabelo"] == CABELO_GRISALHO)
	return ap


## Faminto: quem já foi camponês. A mesma semente dá sempre a mesma pessoa.
static func sortear_faminto(semente: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var ap := {}
	ap["pele"] = _escolher(PELES_FAMINTO, rng)
	ap["cabelo"] = _escolher(CABELOS_FAMINTO, rng)
	_sortear_roupa(ap, rng)
	for parte in ["camisa", "calca", "faixas"]:
		var cor: Color = ap[parte]
		var cinza := cor.get_luminance()
		ap[parte] = cor.lerp(Color(cinza, cinza * 0.96, cinza * 0.86), DESBOTE).darkened(0.34)
	_sortear_barba(ap, rng)
	var sorteio := rng.randf()
	ap["corte"] = "careca"
	for corte in CORTES_FAMINTO:
		sorteio -= CORTES_FAMINTO[corte]
		if sorteio < 0.0:
			ap["corte"] = corte
			break
	ap["podre"] = rng.randf_range(0.8, 1.0)
	ap["semente"] = rng.randf() * 10.0
	return ap


static func criar_material(ap: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("textura_detalhe", TEXTURA_DETALHE)
	m.set_shader_parameter("textura_regioes", TEXTURA_REGIOES)
	for r in REGIOES:
		m.set_shader_parameter("cor_" + r, ap.get(r, ap.get("pele", FERRO)))
	m.set_shader_parameter("podre", ap.get("podre", 0.0))
	m.set_shader_parameter("semente", ap.get("semente", 0.0))
	Cabelo.pintar_couro(m, ap)
	return m


## Pinta as malhas com esqueleto do modelo (o corpo) e pendura o corte de cabelo. Espada e escudo presos nos ossos ficam como estão.
static func aplicar(modelo: Node, ap: Dictionary) -> ShaderMaterial:
	var mat := criar_material(ap)
	for no in modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, mat)
	Cabelo.vestir(CorpoHeroi.esqueleto(modelo), ap)
	return mat
