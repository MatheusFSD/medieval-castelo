class_name GeradorCasa
extends RefCounted
## Gerador procedural de casas (low-poly, sombreamento plano, dark fantasy): térreo de pedra, andares de cima
## em enxaimel com balanço sobre a rua, telhado de verdade com beiral/cumeeira/empenas, chaminé, lucarnas,
## vãos recuados com molduras e postigos, plantas em L / com anexo / com torre, tortuosidade e desgaste
## (telhas faltando, reboco caído, tábuas em cruz; em desgaste alto vira ruína).
##
## Frente = +Z; a câmera do jogo vê as faces +X e +Z. Base em y = 0 (enterrada 3 cm), centrada em x/z.
## Uso: var p := GeradorCasa.predefinicoes()["taverna"]; p["seed"] = 7
##      var malha := GeradorCasa.gerar(p); var colisor := GeradorCasa.colisor(p)
## Superfícies: "pedra", "reboco", "madeira", "telha". O trabalho está dividido em casa_*.gd:
## CasaPlanta (volumes) -> CasaTelhado.preparar -> CasaParede (+Vaos/Alvenaria/Enxaimel) -> CasaTelhado ->
## CasaDetalhe (chaminé, lucarnas, ruína) -> CasaForma (deformação contínua) -> CasaCor (pintura).

const TIPOS := ["casa", "casebre", "taverna", "capela"]
const TELHADOS := ["duas_aguas", "quatro_aguas", "meia_agua", "mansarda"]
const PLANTAS := ["retangular", "em_L", "com_anexo", "torreada"]
const VARIACAO_FACE := 0.06
const ENTERRO := 0.03


static func esquema() -> Array[Dictionary]:
	var e: Array[Dictionary] = [
		{"nome": "seed", "rotulo": "Semente", "tipo": "int", "min": 0, "max": 999999, "passo": 1, "padrao": 1},
		{"nome": "tipo", "rotulo": "Tipo", "tipo": "opcao", "opcoes": TIPOS, "padrao": "casa"},
		{"nome": "planta", "rotulo": "Planta", "tipo": "opcao", "opcoes": PLANTAS, "padrao": "retangular"},
		{"nome": "largura", "rotulo": "Largura (m)", "tipo": "float", "min": 3.5, "max": 14.0, "passo": 0.1, "padrao": 7.0},
		{"nome": "profundidade", "rotulo": "Profundidade (m)", "tipo": "float", "min": 3.0, "max": 12.0, "passo": 0.1, "padrao": 6.0},
		{"nome": "andares", "rotulo": "Andares", "tipo": "int", "min": 1, "max": 3, "passo": 1, "padrao": 2},
		{"nome": "altura_andar", "rotulo": "Altura do andar (m)", "tipo": "float", "min": 2.4, "max": 3.2, "passo": 0.05, "padrao": 2.8},
		{"nome": "telhado", "rotulo": "Telhado", "tipo": "opcao", "opcoes": TELHADOS, "padrao": "duas_aguas"},
		{"nome": "inclinacao_telhado", "rotulo": "Inclinação do telhado", "tipo": "float", "min": 0.35, "max": 1.8, "passo": 0.05, "padrao": 1.0},
		{"nome": "balanco", "rotulo": "Balanço (m)", "tipo": "float", "min": 0.0, "max": 0.8, "passo": 0.05, "padrao": 0.35},
		{"nome": "chamine", "rotulo": "Chaminés", "tipo": "int", "min": 0, "max": 2, "passo": 1, "padrao": 1},
		{"nome": "portas", "rotulo": "Portas", "tipo": "int", "min": 1, "max": 2, "passo": 1, "padrao": 1},
		{"nome": "janelas", "rotulo": "Janelas (densidade)", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.05, "padrao": 0.6},
		{"nome": "irregularidade", "rotulo": "Irregularidade", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.45},
		{"nome": "desgaste", "rotulo": "Desgaste", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.3},
		{"nome": "complexidade", "rotulo": "Complexidade (lucarnas)", "tipo": "int", "min": 0, "max": 2, "passo": 1, "padrao": 1},
		{"nome": "detalhes", "rotulo": "Detalhes (relevos)", "tipo": "int", "min": 0, "max": 8, "passo": 1, "padrao": 4},
		{"nome": "paleta", "rotulo": "Paleta", "tipo": "opcao", "opcoes": CasaCor.nomes(), "padrao": "ocre_mofado"},
	]
	return e


static func predefinicoes() -> Dictionary:
	return {
		"casebre": {"seed": 1, "tipo": "casebre", "planta": "retangular", "largura": 4.8, "profundidade": 3.9, "andares": 1, "altura_andar": 2.5,
			"telhado": "duas_aguas", "inclinacao_telhado": 0.8, "balanco": 0.0, "chamine": 1, "portas": 1, "janelas": 0.3, "irregularidade": 0.6,
			"desgaste": 0.4, "complexidade": 0, "detalhes": 3, "paleta": "ocre_mofado"},
		"casa_estreita": {"seed": 1, "tipo": "casa", "planta": "retangular", "largura": 4.6, "profundidade": 6.8, "andares": 3, "altura_andar": 2.7,
			"telhado": "duas_aguas", "inclinacao_telhado": 1.25, "balanco": 0.45, "chamine": 1, "portas": 1, "janelas": 0.8, "irregularidade": 0.5,
			"desgaste": 0.3, "complexidade": 1, "detalhes": 4, "paleta": "cinza_umido"},
		"casa_larga": {"seed": 1, "tipo": "casa", "planta": "retangular", "largura": 9.0, "profundidade": 6.0, "andares": 2, "altura_andar": 2.8,
			"telhado": "duas_aguas", "inclinacao_telhado": 0.95, "balanco": 0.35, "chamine": 2, "portas": 2, "janelas": 0.7, "irregularidade": 0.45,
			"desgaste": 0.3, "complexidade": 1, "detalhes": 4, "paleta": "ocre_mofado"},
		"casa_em_L": {"seed": 1, "tipo": "casa", "planta": "em_L", "largura": 8.0, "profundidade": 5.4, "andares": 2, "altura_andar": 2.8,
			"telhado": "duas_aguas", "inclinacao_telhado": 1.0, "balanco": 0.35, "chamine": 1, "portas": 1, "janelas": 0.6, "irregularidade": 0.45,
			"desgaste": 0.35, "complexidade": 1, "detalhes": 4, "paleta": "esverdeada"},
		"casa_com_anexo": {"seed": 1, "tipo": "casa", "planta": "com_anexo", "largura": 6.6, "profundidade": 5.4, "andares": 2, "altura_andar": 2.8,
			"telhado": "duas_aguas", "inclinacao_telhado": 1.0, "balanco": 0.3, "chamine": 1, "portas": 2, "janelas": 0.55, "irregularidade": 0.5,
			"desgaste": 0.4, "complexidade": 1, "detalhes": 4, "paleta": "cinza_umido"},
		"taverna": {"seed": 1, "tipo": "taverna", "planta": "retangular", "largura": 10.4, "profundidade": 7.4, "andares": 2, "altura_andar": 2.9,
			"telhado": "mansarda", "inclinacao_telhado": 0.9, "balanco": 0.4, "chamine": 2, "portas": 2, "janelas": 0.8, "irregularidade": 0.35,
			"desgaste": 0.25, "complexidade": 2, "detalhes": 5, "paleta": "ocre_mofado"},
		"casa_torre": {"seed": 1, "tipo": "casa", "planta": "torreada", "largura": 6.2, "profundidade": 5.0, "andares": 2, "altura_andar": 2.8,
			"telhado": "quatro_aguas", "inclinacao_telhado": 0.95, "balanco": 0.0, "chamine": 1, "portas": 1, "janelas": 0.5, "irregularidade": 0.4,
			"desgaste": 0.35, "complexidade": 0, "detalhes": 4, "paleta": "enegrecida"},
		"capela": {"seed": 1, "tipo": "capela", "planta": "retangular", "largura": 5.2, "profundidade": 8.8, "andares": 1, "altura_andar": 2.8,
			"telhado": "duas_aguas", "inclinacao_telhado": 1.3, "balanco": 0.0, "chamine": 0, "portas": 1, "janelas": 0.7, "irregularidade": 0.45,
			"desgaste": 0.4, "complexidade": 0, "detalhes": 5, "paleta": "cinza_umido"},
		"casa_abandonada": {"seed": 1, "tipo": "casa", "planta": "retangular", "largura": 6.6, "profundidade": 5.2, "andares": 2, "altura_andar": 2.8,
			"telhado": "duas_aguas", "inclinacao_telhado": 1.0, "balanco": 0.4, "chamine": 1, "portas": 1, "janelas": 0.7, "irregularidade": 0.75,
			"desgaste": 0.62, "complexidade": 1, "detalhes": 4, "paleta": "esverdeada"},
		"ruina": {"seed": 1, "tipo": "casa", "planta": "retangular", "largura": 7.0, "profundidade": 5.4, "andares": 2, "altura_andar": 2.8,
			"telhado": "duas_aguas", "inclinacao_telhado": 1.0, "balanco": 0.35, "chamine": 1, "portas": 1, "janelas": 0.7, "irregularidade": 0.7,
			"desgaste": 0.95, "complexidade": 1, "detalhes": 4, "paleta": "cinza_umido"},
	}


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


static func _construir(p: Dictionary) -> CasaObra:
	var o := CasaObra.new(normalizar(p))
	CasaPlanta.construir(o)
	CasaTelhado.preparar(o)
	CasaParede.construir(o)
	CasaTelhado.construir(o)
	CasaDetalhe.construir(o)
	CasaForma.empenar(o)
	ConstrucaoUtil.deformar(o.malhas(), func(q: Vector3) -> Vector3: return q - Vector3(0, ENTERRO, 0))
	CasaCor.pintar(o)
	return o


static func gerar(p: Dictionary) -> ArrayMesh:
	return _malha(_construir(p))


static func _malha(o: CasaObra) -> ArrayMesh:
	return MalhaProc.para_array_mesh_superficies({"pedra": o.pedra, "reboco": o.reboco, "madeira": o.madeira, "telha": o.telha}, VARIACAO_FACE)


## Colisor simplificado: casco convexo da planta (pontos já na posição certa) na altura das paredes do corpo principal.
static func colisor(p: Dictionary) -> Shape3D:
	return _colisor_de(_planta(p))


static func gerar_completo(p: Dictionary) -> Dictionary:
	var o := _construir(p)
	return {"malha": _malha(o), "colisor": _colisor_de(o)}


## Uma caixa por volume (mais justa que o casco): lista de {"forma", "transform"}.
static func colisores(p: Dictionary) -> Array:
	var o := _planta(p)
	var r := []
	for v in o.vols:
		var alt: float = v.n * v.h
		var f := CasaPlanta.fp(v, v.n - 1)
		var b := BoxShape3D.new()
		b.size = Vector3(maxf(f.size.x, v.x1 - v.x0), alt, f.size.y)
		r.append({"forma": b, "transform": Transform3D(Basis.IDENTITY, Vector3(f.get_center().x, alt * 0.5, f.get_center().y))})
	return r


static func _planta(p: Dictionary) -> CasaObra:
	var o := CasaObra.new(normalizar(p))
	CasaPlanta.construir(o)
	return o


static func _colisor_de(o: CasaObra) -> Shape3D:
	var pts := PackedVector3Array()
	var alt: float = (o.vols[0].n as int) * (o.vols[0].h as float)
	for v in o.vols:
		for f in [CasaPlanta.fp(v, 0), CasaPlanta.fp(v, v.n - 1)]:
			for y in [0.0, alt]:
				for c in [Vector2(f.position.x, f.position.y), Vector2(f.end.x, f.position.y), Vector2(f.end.x, f.end.y), Vector2(f.position.x, f.end.y)]:
					var q := Vector3(c.x, y, c.y)
					if not pts.has(q):
						pts.append(q)
	var forma := ConvexPolygonShape3D.new()
	forma.points = pts
	return forma
