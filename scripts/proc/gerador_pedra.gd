class_name GeradorPedra
extends RefCounted
## Gerador procedural de pedras, rochas, entulho e fragmentos de alvenaria (low-poly, sombreamento plano).
##
## É FERRAMENTA DE CRIAÇÃO: não roda no jogo nem no carregamento. O resultado aprovado é gravado em
## `.res` (BibliotecaProc) e o jogo só lê o arquivo, como o terreno assado.
##
## Uso:  var p := GeradorPedra.predefinicoes()["rocha_grande"]; p["seed"] = 7
##       var malha := GeradorPedra.gerar(p); var forma := GeradorPedra.colisor(p)
## O mesmo dicionário de parâmetros dá sempre a mesma malha. `esquema()` descreve os parâmetros para
## o visualizador montar a interface sem conhecer este gerador.
##
## Formas (ver PedraForma): pedra/rocha = icosfera + cortes de Voronoi + fBm; fragmento = bloco de
## alvenaria com cantos quebrados; entulho = várias peças fundidas numa malha só.
## Orçamento de triângulos: complexidade 0/1/2 = 20/80/320 (pedra e rocha); o entulho soma as peças.

const ALTURA_MIN_COLISOR := 0.35     # abaixo disto o personagem passa por cima: sem colisor
const TIPOS := ["pedra", "rocha", "entulho", "fragmento"]
const VARIACAO_FACE := 0.05           # brilho de cada face varia até ±5 %


static func esquema() -> Array[Dictionary]:
	var e: Array[Dictionary] = [
		{"nome": "seed", "rotulo": "Semente", "tipo": "int", "min": 0, "max": 999999, "passo": 1, "padrao": 1},
		{"nome": "tipo", "rotulo": "Tipo", "tipo": "opcao", "opcoes": TIPOS, "padrao": "pedra"},
		{"nome": "largura", "rotulo": "Largura (m)", "tipo": "float", "min": 0.1, "max": 6.0, "passo": 0.01, "padrao": 0.5},
		{"nome": "altura", "rotulo": "Altura (m)", "tipo": "float", "min": 0.05, "max": 4.0, "passo": 0.01, "padrao": 0.3},
		{"nome": "profundidade", "rotulo": "Profundidade (m)", "tipo": "float", "min": 0.1, "max": 6.0, "passo": 0.01, "padrao": 0.4},
		{"nome": "irregularidade", "rotulo": "Irregularidade", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.35},
		{"nome": "desgaste", "rotulo": "Desgaste", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.5},
		{"nome": "complexidade", "rotulo": "Complexidade", "tipo": "int", "min": 0, "max": 2, "passo": 1, "padrao": 1},
		{"nome": "detalhes", "rotulo": "Detalhes (cortes / peças)", "tipo": "int", "min": 1, "max": 24, "passo": 1, "padrao": 7},
		{"nome": "paleta", "rotulo": "Paleta", "tipo": "opcao", "opcoes": PedraCor.nomes(), "padrao": "granito"},
	]
	return e


static func predefinicoes() -> Dictionary:
	return {
		"pedra_pequena": {"seed": 1, "tipo": "pedra", "largura": 0.45, "altura": 0.3, "profundidade": 0.38,
			"irregularidade": 0.6, "desgaste": 0.55, "complexidade": 1, "detalhes": 5, "paleta": "granito"},
		"rocha_grande": {"seed": 1, "tipo": "rocha", "largura": 1.9, "altura": 1.3, "profundidade": 1.5,
			"irregularidade": 0.5, "desgaste": 0.3, "complexidade": 2, "detalhes": 12, "paleta": "granito"},
		"entulho": {"seed": 1, "tipo": "entulho", "largura": 2.4, "altura": 0.4, "profundidade": 2.2,
			"irregularidade": 0.4, "desgaste": 0.4, "complexidade": 1, "detalhes": 12, "paleta": "arenito_sujo"},
		"fragmento_construcao": {"seed": 1, "tipo": "fragmento", "largura": 0.8, "altura": 0.4, "profundidade": 0.45,
			"irregularidade": 0.25, "desgaste": 0.3, "complexidade": 1, "detalhes": 3, "paleta": "arenito_sujo"},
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


static func _malha(p: Dictionary) -> MalhaProc.Malha:
	var q := normalizar(p)
	match q.tipo:
		"fragmento":
			return PedraForma.fragmento(q)
		"entulho":
			return PedraForma.entulho(q)
		_:
			return PedraForma.rocha(q)


static func gerar(p: Dictionary) -> ArrayMesh:
	return MalhaProc.para_array_mesh(_malha(p), VARIACAO_FACE)


## Colisor simplificado: casco convexo de poucos pontos (os vértices mais extremos em 14 direções),
## ou null quando a peça é baixa demais para barrar o personagem.
static func colisor(p: Dictionary) -> Shape3D:
	return _colisor_de(_malha(p))


## Malha e colisor de uma vez só (a geração roda uma vez).
static func gerar_completo(p: Dictionary) -> Dictionary:
	var m := _malha(p)
	return {"malha": MalhaProc.para_array_mesh(m, VARIACAO_FACE), "colisor": _colisor_de(m)}


static func _colisor_de(m: MalhaProc.Malha) -> Shape3D:
	if m.aabb().size.y < ALTURA_MIN_COLISOR:
		return null
	var forma := ConvexPolygonShape3D.new()
	forma.points = MalhaProc.pontos_extremos(m, MalhaProc.direcoes_casco())
	return forma
