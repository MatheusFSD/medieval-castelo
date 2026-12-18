class_name EstiloCastelo
extends RefCounted
## A AMBIENTAÇÃO de cada tipo de lugar do castelo: que pedra, quanto musgo, quanta umidade,
## quanta fuligem e quanto sangue. É aqui que se ajusta o clima — a geometria não muda.
##
## Cada estilo tem uma receita de PAREDE e uma de PISO. `tools/assar_texturas.gd` gera os PNG em
## assets/proc/texturas/ e o jogo só carrega o arquivo. `material()` devolve o StandardMaterial3D
## COMPARTILHADO (um por textura), com projeção triplanar no espaço do mundo: a mesma pedra corre
## por paredes vizinhas sem emenda e sem UV nenhuma na malha.
##
## MEDIDA DA PEDRA: escala_piso dividido por `pedras` = o tamanho de cada paralelepípedo. Cerca de
## 65 a 80 cm é o que lê bem nesta câmera — 1,3 m vira mancha borrada e 20 cm vira ruído tremendo.
##
## `escala` = quantos metros do mundo cabem num ladrilho da parede; `escala_piso` idem para o chão
## (maior: o chão aparece em área muito maior na tela, e ladrilho pequeno nele denuncia a repetição).
##
## CLARIDADE é o único botão de brilho: as cores abaixo são a pedra como ela é, e a ambientação
## escura vem da LUZ de cada setor (castelo.gd), não de um albedo preto. Albedo escuro demais
## deixa a sala ilegível em vez de opressiva — a opressão vem do contraste, não do breu.
const CLARIDADE := 1.0

const PASTA := "res://assets/proc/texturas"

# Cores reaproveitadas: tudo escuro e dessaturado (Fear & Hunger), nada de pedra clarinha
const GRANITO := Color(0.40, 0.395, 0.38)
const GRANITO_ESCURO := Color(0.30, 0.30, 0.30)
const JUNTA := Color(0.14, 0.135, 0.13)
const TIJOLO := Color(0.34, 0.26, 0.22)
const REBOCO := Color(0.46, 0.44, 0.39)
const TERRA := Color(0.30, 0.25, 0.19)
# Musgo de porão, não grama: escuro e dessaturado. Verde vivo dá jardim, não masmorra.
const MUSGO := Color(0.125, 0.150, 0.088)
const UMIDO := Color(0.13, 0.15, 0.15)
# Sangue SECO: quase preto amarronzado. Vermelho vivo é sangue de minuto atrás, e nada no
# castelo é de minuto atrás.
const SANGUE := Color(0.135, 0.068, 0.052)

const ESTILOS := {
	# --- Ao ar livre: muralha batida de chuva, chão de laje e lama ----------------------------
	"muralha": {"escala": 3.0,
		"parede": {"tipo": "silhar", "cor": GRANITO, "cor_junta": JUNTA, "fiadas": 4, "colunas": 2,
			"irregularidade": 0.45, "desgaste": 0.5, "musgo": 0.55, "umidade": 0.5, "fuligem": 0.0},
		"escala_piso": 4.5,
		"piso": {"tipo": "lajota", "cor": GRANITO, "pedras": 5, "irregularidade": 0.5,
			"desgaste": 0.5, "umidade": 0.3}},
	# --- FORA DOS MUROS: o chão em que o castelo está plantado --------------------------------
	# "campo" é terra batida de caminho, com pouco musgo. Herdar o musgo de uma parede de jardim
	# punha 0,36 de cobertura e a entrada do castelo virava pasto — o verde tem que ser da moita,
	# não do chão.
	# "fosso" é o fundo da vala: escuro, gasto e encharcado a ponto de alagar. É o CONTRASTE DE
	# VALOR que faz fundo parecer fundo. Numa câmera ortográfica não há perspectiva para dizer que
	# aquilo está nove metros abaixo; se o fundo for da mesma cor da margem, olhar da ponte para
	# baixo é olhar um gramado, e a ponte volta a não ser ponte.
	"campo": {"escala": 2.5,
		"parede": {"tipo": "rocha", "cor": Color(0.30, 0.28, 0.24), "cor_junta": JUNTA,
			"pedras": 3, "irregularidade": 0.9, "desgaste": 0.7, "musgo": 0.3, "umidade": 0.3},
		"escala_piso": 3.2,
		# UMIDADE ZERO NÃO É ESCOLHA DE LOOK, É DE CUSTO: `umidade` liga a poça, e a poça é o trecho
		# mais caro do shader (ruído com derivada, três vezes por pixel). O campo é o chão que mais
		# ocupa tela no jogo inteiro; com poça ali, o quadro dobrava de preço. Água parada fica onde
		# ela conta a história e ocupa pouca tela: no fundo do fosso.
		"piso": {"tipo": "terra", "cor": Color(0.215, 0.195, 0.145), "irregularidade": 0.95,
			"desgaste": 0.55, "umidade": 0.0, "musgo": 0.44}},
	"fosso": {"escala": 2.5,
		"parede": {"tipo": "rocha", "cor": Color(0.22, 0.21, 0.19), "cor_junta": JUNTA,
			"pedras": 3, "irregularidade": 0.9, "desgaste": 0.8, "musgo": 0.4, "umidade": 0.8},
		"escala_piso": 3.0,
		"piso": {"tipo": "terra", "cor": Color(0.17, 0.16, 0.13), "irregularidade": 0.9,
			"desgaste": 0.85, "umidade": 0.95, "musgo": 0.18,
			# A linha d'água acima do padrão: o fosso é ÁGUA com bancos de lama, não lama com poças.
			"poca_nivel": 0.26}},
	# "barranco" é a rocha em que o castelo assenta. Usa a receita de TERRA, e não a de "rocha": a de
	# rocha desenha pedra com junta, e num barranco de nove metros aquilo lia como muro de arrimo.
	# Quem faz a rocha aqui é a faceta da malha; a fórmula só dá o grão.
	"barranco": {"escala": 2.2,
		"parede": {"tipo": "terra", "cor": Color(0.205, 0.188, 0.160), "irregularidade": 1.0,
			"desgaste": 0.8, "musgo": 0.42, "umidade": 0.14},
		"escala_piso": 2.2,
		"piso": {"tipo": "terra", "cor": Color(0.205, 0.188, 0.160), "irregularidade": 1.0,
			"desgaste": 0.8, "musgo": 0.42, "umidade": 0.0}},
	"rua": {"escala": 2.5,
		"parede": {"tipo": "alvenaria", "cor": GRANITO, "cor_junta": JUNTA, "fiadas": 5, "colunas": 3,
			"irregularidade": 0.7, "desgaste": 0.7, "musgo": 0.5, "umidade": 0.45, "fuligem": 0.1},
		"escala_piso": 2.4,
		"piso": {"tipo": "terra", "cor": TERRA, "irregularidade": 0.8, "desgaste": 0.6,
			"umidade": 0.35}},
	"jardim": {"escala": 2.5,
		"parede": {"tipo": "silhar", "cor": GRANITO, "cor_junta": JUNTA, "fiadas": 4, "colunas": 2,
			"irregularidade": 0.5, "desgaste": 0.6, "musgo": 0.75, "umidade": 0.5},
		"escala_piso": 2.4,
		"piso": {"tipo": "terra", "cor": Color(0.26, 0.26, 0.18), "irregularidade": 0.9,
			"desgaste": 0.7, "umidade": 0.3}},

	# --- Castelo por dentro: salão, torre, trono ------------------------------------------------
	"salao": {"escala": 3.0,
		"parede": {"tipo": "reboco", "cor": REBOCO, "cor_sob": TIJOLO, "cor_junta": JUNTA, "fiadas": 5,
			"colunas": 3, "irregularidade": 0.4, "desgaste": 0.55, "musgo": 0.1, "umidade": 0.3, "fuligem": 0.5},
		"escala_piso": 4.5,
		"piso": {"tipo": "lajota", "cor": GRANITO, "pedras": 5, "irregularidade": 0.3,
			"desgaste": 0.4, "umidade": 0.2, "fuligem": 0.25}},
	"torre": {"escala": 2.5,
		"parede": {"tipo": "silhar", "cor": GRANITO_ESCURO, "cor_junta": JUNTA, "fiadas": 4, "colunas": 2,
			"irregularidade": 0.3, "desgaste": 0.35, "musgo": 0.1, "umidade": 0.35, "fuligem": 0.35},
		"escala_piso": 4.5,
		"piso": {"tipo": "lajota", "cor": GRANITO_ESCURO, "pedras": 5, "irregularidade": 0.25,
			"desgaste": 0.3, "umidade": 0.2, "fuligem": 0.2}},
	"trono": {"escala": 3.5,
		"parede": {"tipo": "silhar", "cor": Color(0.38, 0.35, 0.30), "cor_junta": JUNTA, "fiadas": 4,
			"colunas": 2, "irregularidade": 0.2, "desgaste": 0.25, "umidade": 0.2, "fuligem": 0.45},
		"escala_piso": 4.8,
		"piso": {"tipo": "lajota", "cor": Color(0.34, 0.32, 0.29), "pedras": 5, "irregularidade": 0.15,
			"desgaste": 0.2, "fuligem": 0.3}},
	"servico": {"escala": 2.5,
		"parede": {"tipo": "alvenaria", "cor": TIJOLO, "cor_junta": JUNTA, "fiadas": 6, "colunas": 3,
			"irregularidade": 0.5, "desgaste": 0.6, "musgo": 0.15, "umidade": 0.4, "fuligem": 0.6},
		"escala_piso": 4.5,
		"piso": {"tipo": "lajota", "cor": Color(0.33, 0.29, 0.25), "pedras": 5, "irregularidade": 0.5,
			"desgaste": 0.6, "umidade": 0.35, "fuligem": 0.4}},

	# --- Embaixo: a masmorra. Aqui o jogo fica opressivo de verdade ---------------------------
	"masmorra": {"escala": 2.0,
		"parede": {"tipo": "rocha", "cor": Color(0.28, 0.28, 0.27), "cor_junta": Color(0.09, 0.09, 0.09),
			"pedras": 3, "irregularidade": 0.9, "desgaste": 0.8, "contraste": 0.3,
			"musgo": 0.45, "umidade": 0.85, "fuligem": 0.2, "sangue": 0.0, "decalques": 3},
		"escala_piso": 2.4,
		"piso": {"tipo": "terra", "cor": Color(0.22, 0.20, 0.17), "irregularidade": 0.9,
			"desgaste": 0.8, "umidade": 0.7, "decalques": 5}},
	"tortura": {"escala": 2.0,
		"parede": {"tipo": "rocha", "cor": Color(0.27, 0.25, 0.24), "cor_junta": Color(0.08, 0.07, 0.07),
			"pedras": 3, "irregularidade": 0.9, "desgaste": 0.85, "contraste": 0.32,
			"musgo": 0.2, "umidade": 0.7, "fuligem": 0.5, "sangue": 0.12, "decalques": 9},
		"escala_piso": 2.4,
		"piso": {"tipo": "terra", "cor": Color(0.21, 0.17, 0.15), "irregularidade": 0.95,
			"desgaste": 0.9, "umidade": 0.6, "sangue": 0.1, "decalques": 16}},
	"cripta": {"escala": 2.2,
		"parede": {"tipo": "rocha", "cor": Color(0.26, 0.28, 0.26), "cor_junta": Color(0.08, 0.09, 0.08),
			"pedras": 3, "irregularidade": 0.8, "desgaste": 0.7, "contraste": 0.28,
			"musgo": 0.6, "umidade": 0.8, "sangue": 0.0},
		"escala_piso": 4.5,
		"piso": {"tipo": "lajota", "cor": Color(0.25, 0.26, 0.25), "pedras": 5, "irregularidade": 0.6,
			"desgaste": 0.7, "umidade": 0.6}},

	# --- A enfermaria: reboco pálido de hospital, e o que fizeram nele -------------------------
	"enfermaria": {"escala": 2.5,
		"parede": {"tipo": "reboco", "cor": Color(0.47, 0.49, 0.44), "cor_sob": Color(0.30, 0.28, 0.24),
			"cor_junta": Color(0.13, 0.14, 0.12), "fiadas": 6, "colunas": 3, "irregularidade": 0.35,
			"desgaste": 0.6, "musgo": 0.1, "umidade": 0.5, "sangue": 0.08, "decalques": 7,
			"cor_musgo": Color(0.145, 0.160, 0.090)},
		"escala_piso": 4.2,
		"piso": {"tipo": "lajota", "cor": Color(0.40, 0.42, 0.38), "pedras": 5, "irregularidade": 0.3,
			"desgaste": 0.5, "umidade": 0.45, "sangue": 0.08, "decalques": 12}},
}


## Receita completa de uma superfície ("parede" ou "piso") de um estilo, com os padrões preenchidos.
static func receita(estilo: String, parte: String) -> Dictionary:
	var e: Dictionary = ESTILOS.get(estilo, ESTILOS["masmorra"])
	var r: Dictionary = (e[parte] as Dictionary).duplicate()
	for k in ["cor", "cor_sob"]:
		if r.has(k):
			r[k] = (r[k] as Color) * CLARIDADE
	r["seed"] = int(abs(hash(estilo + parte))) % 100000
	# A textura é SEMPRE uniforme. Um degradê assado na imagem (claro em cima, escuro no pé) faz o
	# topo não casar com a base, e a emenda vira uma linha a cada ladrilho — foi o que aconteceu.
	# O degradê de umidade e musgo passou para o shader, que usa a altura do MUNDO e não repete.
	r["gradiente"] = false
	r["musgo"] = float(r.get("musgo", 0.0)) * 0.35
	r["umidade"] = float(r.get("umidade", 0.0)) * 0.40
	r["cor_musgo"] = r.get("cor_musgo", MUSGO)
	r["cor_umido"] = r.get("cor_umido", UMIDO)
	r["cor_sangue"] = r.get("cor_sangue", SANGUE)
	return r


static func nomes() -> Array:
	return ESTILOS.keys()


## As manchas soltas de sangue. Cada uma tem o seu formato e a sua proporção de quadrado: a de
## arrasto é comprida porque arrasto é comprido, e a de escorrido vai em PAREDE, não no chão.
const DECALQUE := [
	{"tipo": "poca", "aspecto": 1.0, "parede": false},
	{"tipo": "poca", "aspecto": 1.3, "parede": false},
	{"tipo": "arrasto", "aspecto": 3.4, "parede": false},
	{"tipo": "arrasto", "aspecto": 2.6, "parede": false},
	{"tipo": "escorrido", "aspecto": 0.8, "parede": true},
]
const DECALQUES := 5
## Altura do abaulamento de cada pedra do calçamento, EM METROS. 0 deixa o chão chapado como
## antes; 4,5 cm é pedra de rua assentada; acima de 10 cm a calçada parece estourada.
const RELEVO := 0.075
## Idem para tijolo e silhar: a quina da peça é bem menos abaulada que a pedra de rua.
const RELEVO_PAREDE := 0.032
## Espessura da junta de argamassa, em metros.
const JUNTA_M := 0.045
## Desnível entre a vala e a crista da terra batida, em metros, antes da irregularidade do estilo.
const TERRA_RELEVO := 0.40
## De quantos em quantos metros o chão de PEDRA tem caimento. Não é relevo visível: é só o campo
## que diz para onde a água correria, e por isso é bem mais largo que a pedra.
const POCA_TAM := 6.5
const SHADER := "res://shaders/castelo.gdshader"

## Caminho das duas únicas imagens que o castelo ainda carrega.
static func caminho_mascara() -> String:
	return "%s/mascara.png" % PASTA


## A colônia de musgo/líquen, vinda de reação-difusão (ver ReacaoDifusao). Uma só para o castelo.
static func caminho_colonia() -> String:
	return "%s/colonia.png" % PASTA

static var _cache := {}


## Quantas manchas soltas o chão deste estilo recebe (0 = nenhuma).
static func decalques(estilo: String) -> int:
	var e: Dictionary = ESTILOS.get(estilo, {})
	return int((e.get("piso", {}) as Dictionary).get("decalques", 0))


## Material compartilhado das manchas: alfa, sem sombra, sem brilho.
static func material_decalque(indice: int) -> StandardMaterial3D:
	var chave := "decalque%d" % indice
	if _cache.has(chave):
		return _cache[chave]
	var mat := StandardMaterial3D.new()
	var arq := "%s/sangue_%d.png" % [PASTA, indice]
	if ResourceLoader.exists(arq):
		mat.albedo_texture = load(arq)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.roughness = 0.6
	mat.no_depth_test = false
	_cache[chave] = mat
	return mat

## De que fórmula cada acabamento sai. O número é o modo do shader.
##   1 calçamento (Voronoi)   2 alvenaria (grade)   3 rocha (Voronoi)
##   4 reboco                  5 terra batida (Perlin)
const MODO := {"lajota": 1, "alvenaria": 2, "silhar": 2, "rocha": 3, "reboco": 4, "terra": 5}

## Material compartilhado de uma superfície. TUDO é gerado no shader, em coordenadas do mundo: o
## castelo inteiro é uma alvenaria só, que não repete e não tem emenda. Das texturas assadas só
## sobraram duas, e nenhuma delas é de superfície: a máscara de manchas largas e a colônia de
## musgo. As variantes de pedra que existiam aqui foram embora junto com o ladrilho.
static func material(estilo: String, parte: String, lugar := "") -> ShaderMaterial:
	var e: Dictionary = ESTILOS.get(estilo, ESTILOS["masmorra"])
	var crua: Dictionary = e[parte]
	var tipo: String = crua.get("tipo", "alvenaria")
	var modo: int = MODO.get(tipo, 2)
	var chave := "%s/%s" % [estilo, parte]
	if _cache.has(chave):
		return _cache[chave]
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	mat.set_shader_parameter("modo", modo)
	if ResourceLoader.exists(caminho_mascara()):
		mat.set_shader_parameter("mascara", load(caminho_mascara()))
	if ResourceLoader.exists(caminho_colonia()):
		mat.set_shader_parameter("colonia", load(caminho_colonia()))
	var metros: float = float(e.get("escala", 2.5))
	if parte == "piso":
		metros = float(e.get("escala_piso", metros * 2.2))
	if true:
		var irreg := float(crua.get("irregularidade", 0.3))
		var desg := float(crua.get("desgaste", 0.4))
		var umid := float(crua.get("umidade", 0.0))
		# As medidas vêm das MESMAS contas que o ladrilho usava, só que agora em metros do mundo:
		# escala / nº de colunas = largura do tijolo, escala / nº de fiadas = altura.
		mat.set_shader_parameter("pedra_tam", metros / maxf(1.0, float(crua.get("pedras", 7))))
		mat.set_shader_parameter("junta_larg", float(crua.get("junta_pedra", 0.10)))
		mat.set_shader_parameter("tij_larg", metros / maxf(1.0, float(crua.get("colunas", 4))))
		mat.set_shader_parameter("tij_alt", metros / maxf(1.0, float(crua.get("fiadas", 8))))
		mat.set_shader_parameter("tij_junta", JUNTA_M)
		mat.set_shader_parameter("torto", irreg)
		# Terra: `escala_piso` já diz de quantos em quantos metros o chão mudava de cara. Agora é o
		# tamanho do maior monte. Mais irregular = vala mais funda.
		mat.set_shader_parameter("terra_tam", metros)
		mat.set_shader_parameter("terra_relevo", TERRA_RELEVO * (0.5 + irreg))
		mat.set_shader_parameter("cor_lama", (crua.get("cor", TERRA) as Color) * 0.40)
		# Reboco: a cor do estilo é a da massa; o que aparece onde ela caiu é "cor_sob".
		var pedra: Color = crua.get("cor_sob", crua.get("cor", GRANITO)) if modo == 4 			else crua.get("cor", GRANITO)
		mat.set_shader_parameter("cor_pedra", pedra * CLARIDADE)
		mat.set_shader_parameter("cor_reboco", (crua.get("cor", REBOCO) as Color) * CLARIDADE)
		mat.set_shader_parameter("cor_junta", crua.get("cor_junta", JUNTA))
		mat.set_shader_parameter("variacao", (0.18 if parte == "piso" else 0.30) + 0.34 * desg)
		# RELEVO: a normal sai derivada da mesma fórmula, no shader. Não existe imagem de normal
		# map para assar — logo não custa memória nem volta a ter emenda. Quanto mais irregular a
		# peça, mais torta ela foi assentada; quanto mais gasta, mais comida a borda.
		mat.set_shader_parameter("relevo", RELEVO if parte == "piso" else RELEVO_PAREDE)
		mat.set_shader_parameter("chanfro", 3.2 + 2.0 * desg)
		mat.set_shader_parameter("desnivel", 0.08 + 0.20 * irreg)
		mat.set_shader_parameter("cavidade", 0.10 + 0.14 * desg)
		mat.set_shader_parameter("falhas", desg)
		# Pedra seca não espelha. Só o que está encharcado ganha lustro.
		mat.set_shader_parameter("brilho_molhado", clampf(umid * 0.8, 0.0, 0.7))
	# O degradê do pé fica por conta do shader, que usa a altura do MUNDO e não repete
	mat.set_shader_parameter("forca_umido", float(crua.get("umidade", 0.0)) * 0.85)
	# Musgo na parede E no chão. Antes ficava só na parede porque o degradê lavava a laje inteira
	# de verde; agora quem desenha o musgo é a colônia de reação-difusão, que tem forma própria, e
	# no chão ele se agarra nas frestas entre as pedras — que é onde musgo cresce mesmo.
	# As receitas de piso nunca declararam musgo (quando ele só existia na parede, não fazia falta).
	# Em vez de repetir o número em dez lugares, o chão herda o da parede da mesma sala: é a mesma
	# umidade de ambiente, e no chão ela pega um pouco menos porque ali se pisa.
	var quanto_musgo: float = float(crua.get("musgo",
		float((e["parede"] as Dictionary).get("musgo", 0.0)) * 0.6 if parte == "piso" else 0.0))
	mat.set_shader_parameter("forca_musgo", quanto_musgo * (0.95 if parte == "parede" else 0.8))
	mat.set_shader_parameter("cor_umido", crua.get("cor_umido", UMIDO))
	# Escorrido e fuligem são de PAREDE: água desce por parede, fumaça encosta em parede.
	mat.set_shader_parameter("forca_escorrido",
		float(crua.get("umidade", 0.0)) * 0.95 if parte == "parede" else 0.0)
	mat.set_shader_parameter("forca_fuligem",
		float(crua.get("fuligem", 0.0)) if parte == "parede" else 0.0)
	mat.set_shader_parameter("cor_musgo", crua.get("cor_musgo", MUSGO))
	mat.set_shader_parameter("sujeira_canto", 0.42)
	# POÇA: só no chão, e só onde o estilo já diz que o lugar é úmido. A cota da linha d'água é o
	# que decide quanto do chão alaga — de -0.58 (um charco aqui e ali) a -0.16 (chão encharcado).
	var molhado: float = float(crua.get("umidade", 0.0))
	mat.set_shader_parameter("poca_forca", clampf(molhado * 1.6, 0.0, 1.0) if parte == "piso" else 0.0)
	mat.set_shader_parameter("poca_nivel", float(crua.get("poca_nivel", -0.34 + 0.32 * molhado)))
	mat.set_shader_parameter("poca_tam", POCA_TAM)
	mat.set_shader_parameter("cor_agua", (crua.get("cor", GRANITO) as Color) * 0.16)
	mat.set_shader_parameter("sedimento", 0.25 + 0.5 * float(crua.get("desgaste", 0.4)))
	_cache[chave] = mat
	return mat
