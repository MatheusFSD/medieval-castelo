class_name GeradorObjeto
extends RefCounted
## Gerador procedural de objetos de cenário low-poly (recipientes, madeira, carroças, poço, lápides e o
## clima Fear & Hunger: forca, gaiola, estaca, pelourinho, pira). Um gerador, `tipo` escolhe o construtor
## (um arquivo por família: ObjetoRecipientes, ObjetoMadeira, ObjetoCarroca, ObjetoPoco, ObjetoLapide, ObjetoHorror).
##
## É FERRAMENTA DE CRIAÇÃO: o resultado aprovado é gravado em `.res` (BibliotecaProc).
## Uso:  var p := GeradorObjeto.predefinicoes()["barril"]; p["seed"] = 7
##       var r := GeradorObjeto.gerar_completo(p)   # {"malha": ArrayMesh, "colisor": Shape3D|null}
##
## Parâmetros comuns: largura/altura/profundidade (cada tipo as lê do seu jeito: ver os construtores),
## `irregularidade` = empeno/desalinhamento, `desgaste` = tábuas faltando, quebrado, tombado, afundado,
## `detalhes` = nº de aduelas/tábuas/estacas/raios, `complexidade` = quanta peça extra (aros, postes, travessas).
## Superfícies: "madeira", "ferro", "pedra" (as vazias não entram). O seed muda quais peças faltam, ângulos e composição.

const TIPOS := ["barril", "caixote", "pilha_caixotes", "cerca", "guarda_corpo", "barricada", "palicada", "carroca", "roda", "poco",
	"tabuas", "viga", "lapide", "tumulo", "estrutura_danificada", "forca", "gaiola", "estaca", "pelourinho", "pira", "braseiro"]
const ALTURA_MIN_COLISOR := 0.35
const VARIACAO_FACE := 0.05


static func esquema() -> Array[Dictionary]:
	var e: Array[Dictionary] = [
		{"nome": "seed", "rotulo": "Semente", "tipo": "int", "min": 0, "max": 999999, "passo": 1, "padrao": 1},
		{"nome": "tipo", "rotulo": "Tipo", "tipo": "opcao", "opcoes": TIPOS, "padrao": "barril"},
		{"nome": "largura", "rotulo": "Largura (m)", "tipo": "float", "min": 0.1, "max": 8.0, "passo": 0.01, "padrao": 0.7},
		{"nome": "altura", "rotulo": "Altura (m)", "tipo": "float", "min": 0.1, "max": 8.0, "passo": 0.01, "padrao": 0.9},
		{"nome": "profundidade", "rotulo": "Profundidade (m)", "tipo": "float", "min": 0.1, "max": 8.0, "passo": 0.01, "padrao": 0.7},
		{"nome": "irregularidade", "rotulo": "Irregularidade", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.4},
		{"nome": "desgaste", "rotulo": "Desgaste", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.4},
		{"nome": "complexidade", "rotulo": "Complexidade", "tipo": "int", "min": 0, "max": 2, "passo": 1, "padrao": 1},
		{"nome": "detalhes", "rotulo": "Detalhes (aduelas / tábuas / estacas / raios)", "tipo": "int", "min": 1, "max": 24, "passo": 1, "padrao": 8},
		{"nome": "paleta", "rotulo": "Paleta", "tipo": "opcao", "opcoes": ObjetoCor.nomes(), "padrao": "podre"},
	]
	return e


static func _p(tipo: String, w: float, h: float, d: float, ir: float, de: float, cx: int, det: int, pal := "podre") -> Dictionary:
	return {"seed": 1, "tipo": tipo, "largura": w, "altura": h, "profundidade": d, "irregularidade": ir, "desgaste": de,
		"complexidade": cx, "detalhes": det, "paleta": pal}


static func predefinicoes() -> Dictionary:
	return {
		"barril": _p("barril", 0.75, 0.95, 0.75, 0.4, 0.45, 1, 8),
		"caixote": _p("caixote", 0.8, 0.65, 0.7, 0.4, 0.4, 1, 8),
		"pilha_caixotes": _p("pilha_caixotes", 1.4, 1.15, 0.8, 0.55, 0.4, 1, 9),
		"cerca": _p("cerca", 2.0, 1.1, 0.2, 0.45, 0.45, 1, 8),
		# O comprimento 4,0 é o PASSO do guarda-corpo: quem enfileira módulos (CenarioCastelo) conta
		# com ele. Mudar aqui é mudar o espaçamento das peças já postas na ponte.
		"guarda_corpo": _p("guarda_corpo", 4.0, 1.15, 0.14, 0.4, 0.4, 2, 5),
		"barricada": _p("barricada", 2.2, 1.1, 0.9, 0.4, 0.4, 1, 10),
		"palicada": _p("palicada", 2.0, 1.2, 0.3, 0.4, 0.4, 1, 9),
		"tabuas": _p("tabuas", 1.6, 0.3, 1.2, 0.5, 0.5, 1, 9),
		"viga": _p("viga", 3.0, 0.3, 0.3, 0.5, 0.5, 1, 4),
		"estrutura_danificada": _p("estrutura_danificada", 3.2, 2.8, 1.8, 0.5, 0.6, 1, 9),
		"carroca": _p("carroca", 2.1, 1.15, 1.05, 0.4, 0.45, 1, 6),
		"roda": _p("roda", 1.0, 1.0, 0.09, 0.4, 0.4, 1, 6),
		"poco": _p("poco", 1.7, 2.4, 1.7, 0.4, 0.55, 1, 8),
		"lapide": _p("lapide", 0.7, 1.1, 0.2, 0.4, 0.5, 1, 6),
		"tumulo": _p("tumulo", 2.0, 0.8, 0.95, 0.4, 0.5, 1, 6),
		"forca": _p("forca", 2.3, 3.4, 1.7, 0.4, 0.5, 1, 8),
		"gaiola": _p("gaiola", 2.6, 3.8, 1.0, 0.4, 0.4, 1, 8),
		"estaca": _p("estaca", 0.5, 2.4, 0.5, 0.4, 0.4, 1, 6),
		"pelourinho": _p("pelourinho", 1.5, 1.4, 0.5, 0.4, 0.5, 1, 6),
		"pira": _p("pira", 1.4, 0.9, 1.4, 0.4, 0.5, 1, 9),
		"braseiro": _p("braseiro", 0.8, 1.0, 0.8, 0.35, 0.4, 2, 11, "carvao"),
	}


## Completa o que falta (com o padrão do esquema) e limita cada valor à sua faixa.
static func normalizar(p: Dictionary) -> Dictionary:
	var q := {}
	for campo in esquema():
		var v = p.get(campo.nome, campo.padrao)
		match campo.tipo:
			"int":
				v = clampi(int(v), campo.min, campo.max)
			"float":
				v = clampf(float(v), campo.min, campo.max)
			_:
				if not (campo.opcoes as Array).has(v):
					v = campo.padrao
		q[campo.nome] = v
	return q


## {"partes": {superfície: Malha}, "col": pontos opcionais (coordenadas do construtor), "so_xz": bool, "enterro": m}
static func _construir(q: Dictionary) -> Dictionary:
	var rng := RuidoProc.rng(q.seed, 7)
	match q.tipo:
		"caixote":
			return ObjetoRecipientes.caixote(q, rng)
		"pilha_caixotes":
			return ObjetoRecipientes.pilha(q, rng)
		"cerca":
			return ObjetoMadeira.cerca(q, rng)
		"guarda_corpo":
			return ObjetoMadeira.guarda_corpo(q, rng)
		"barricada":
			return ObjetoMadeira.barricada(q, rng)
		"palicada":
			return ObjetoMadeira.palicada(q, rng)
		"tabuas":
			return ObjetoEntulho.tabuas(q, rng)
		"viga":
			return ObjetoEntulho.viga(q, rng)
		"estrutura_danificada":
			return ObjetoEntulho.estrutura(q, rng)
		"carroca":
			return ObjetoCarroca.carroca(q, rng)
		"roda":
			return ObjetoCarroca.roda(q, rng)
		"poco":
			return ObjetoPoco.poco(q, rng)
		"lapide":
			return ObjetoLapide.lapide(q, rng)
		"tumulo":
			return ObjetoLapide.tumulo(q, rng)
		"forca":
			return ObjetoHorror.forca(q, rng)
		"gaiola":
			return ObjetoHorror.gaiola(q, rng)
		"estaca":
			return ObjetoHorror.estaca(q, rng)
		"pelourinho":
			return ObjetoSuplicio.pelourinho(q, rng)
		"pira":
			return ObjetoSuplicio.pira(q, rng)
		"braseiro":
			return ObjetoBraseiro.braseiro(q, rng)
		_:
			return ObjetoRecipientes.barril(q, rng)


## Constrói, assenta (base em y = 0, centrado) e monta malha + colisor.
static func gerar_completo(p: Dictionary) -> Dictionary:
	var q := normalizar(p)
	var r := _construir(q)
	var partes: Dictionary = r.partes
	var d := ObjetoConjunto.assentar(partes, float(r.get("enterro", 0.02)), true, bool(r.get("so_xz", false)))
	var malha := MalhaProc.para_array_mesh_superficies(partes, VARIACAO_FACE)
	var tudo := ObjetoConjunto.fundir_partes(partes)
	var pts: PackedVector3Array = r.get("col", PackedVector3Array())
	var colisor: Shape3D = null
	if not tudo.v.is_empty() and tudo.aabb().size.y >= ALTURA_MIN_COLISOR and not bool(r.get("sem_col", false)):
		if pts.is_empty():
			pts = MalhaProc.pontos_extremos(tudo, MalhaProc.direcoes_casco())
		else:
			for k in pts.size():
				pts[k] += d
		colisor = ObjetoConjunto.colisor_de(pts)
	return {"malha": malha, "colisor": colisor}


static func gerar(p: Dictionary) -> ArrayMesh:
	return gerar_completo(p).malha


static func colisor(p: Dictionary) -> Shape3D:
	return gerar_completo(p).colisor
