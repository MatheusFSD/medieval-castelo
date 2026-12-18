class_name GeradorArvore
extends RefCounted
## Gerador procedural de árvores, arbustos e tocos (low-poly, sombreamento plano, clima Fear & Hunger).
##
## É FERRAMENTA DE CRIAÇÃO: o resultado aprovado é gravado em `.res` (BibliotecaProc).
## Uso:  var p := GeradorArvore.predefinicoes()["arvore_morta"]; p["seed"] = 7
##       var r := GeradorArvore.gerar_completo(p)   # {"malha": ArrayMesh, "colisor": Shape3D|null}
##
## Técnica: ramificação recursiva com filotaxia (ArvoreEsqueleto, receitas em ArvoreConfig) -> tubos de poucos
## lados + copas de blobs (ArvoreMalha). Superfícies: "madeira" e "folhagem". Colisor: só o tronco.
## Parâmetros além dos comuns: `espessura` (raio do tronco em m), `inclinacao` (graus), `torcao` (0..1: hélice do
## tronco + domain warping), `copa` (densidade 0..1), `raizes` (0..1). `largura`/`profundidade` = envergadura
## aproximada dos galhos; `complexidade` = profundidade da ramificação (2/3/4 níveis); `detalhes` = nº de galhos.

const TIPOS := ["arvore_saudavel", "arvore_morta", "arvore_retorcida", "arvore_enforcados", "arbusto", "arbusto_seco", "toco"]
const VARIACAO_FACE := 0.06


static func esquema() -> Array[Dictionary]:
	var e: Array[Dictionary] = [
		{"nome": "seed", "rotulo": "Semente", "tipo": "int", "min": 0, "max": 999999, "passo": 1, "padrao": 1},
		{"nome": "tipo", "rotulo": "Tipo", "tipo": "opcao", "opcoes": TIPOS, "padrao": "arvore_saudavel"},
		{"nome": "largura", "rotulo": "Largura da copa (m)", "tipo": "float", "min": 0.3, "max": 10.0, "passo": 0.05, "padrao": 5.0},
		{"nome": "altura", "rotulo": "Altura (m)", "tipo": "float", "min": 0.3, "max": 11.0, "passo": 0.05, "padrao": 7.0},
		{"nome": "profundidade", "rotulo": "Profundidade da copa (m)", "tipo": "float", "min": 0.3, "max": 10.0, "passo": 0.05, "padrao": 5.0},
		{"nome": "irregularidade", "rotulo": "Irregularidade", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.5},
		{"nome": "desgaste", "rotulo": "Desgaste (morta/quebrada)", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.15},
		{"nome": "complexidade", "rotulo": "Complexidade (níveis)", "tipo": "int", "min": 0, "max": 2, "passo": 1, "padrao": 1},
		{"nome": "detalhes", "rotulo": "Detalhes (galhos)", "tipo": "int", "min": 1, "max": 24, "passo": 1, "padrao": 8},
		{"nome": "paleta", "rotulo": "Paleta", "tipo": "opcao", "opcoes": ArvoreCor.nomes(), "padrao": "sombria"},
		{"nome": "espessura", "rotulo": "Raio do tronco (m)", "tipo": "float", "min": 0.02, "max": 0.8, "passo": 0.01, "padrao": 0.3},
		{"nome": "inclinacao", "rotulo": "Inclinação (°)", "tipo": "float", "min": 0.0, "max": 45.0, "passo": 0.5, "padrao": 4.0},
		{"nome": "torcao", "rotulo": "Torção", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.1},
		{"nome": "copa", "rotulo": "Copa (densidade)", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.85},
		{"nome": "raizes", "rotulo": "Raízes expostas", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.5},
	]
	return e


static func predefinicoes() -> Dictionary:
	return {
		"arvore_saudavel": {"seed": 1, "tipo": "arvore_saudavel", "largura": 5.0, "altura": 7.0, "profundidade": 5.0,
			"irregularidade": 0.5, "desgaste": 0.15, "complexidade": 1, "detalhes": 8, "paleta": "sombria",
			"espessura": 0.38, "inclinacao": 4.0, "torcao": 0.1, "copa": 0.85, "raizes": 0.5},
		"arvore_morta": {"seed": 1, "tipo": "arvore_morta", "largura": 4.8, "altura": 7.5, "profundidade": 4.8,
			"irregularidade": 0.6, "desgaste": 0.7, "complexidade": 2, "detalhes": 8, "paleta": "sombria",
			"espessura": 0.34, "inclinacao": 6.0, "torcao": 0.15, "copa": 0.0, "raizes": 0.5},
		"arvore_retorcida": {"seed": 1, "tipo": "arvore_retorcida", "largura": 4.5, "altura": 6.0, "profundidade": 4.5,
			"irregularidade": 0.8, "desgaste": 0.55, "complexidade": 1, "detalhes": 6, "paleta": "doente",
			"espessura": 0.4, "inclinacao": 16.0, "torcao": 0.85, "copa": 0.3, "raizes": 1.0},
		"arvore_enforcados": {"seed": 1, "tipo": "arvore_enforcados", "largura": 5.5, "altura": 6.8, "profundidade": 5.0,
			"irregularidade": 0.5, "desgaste": 0.8, "complexidade": 1, "detalhes": 5, "paleta": "sombria",
			"espessura": 0.34, "inclinacao": 3.0, "torcao": 0.2, "copa": 0.0, "raizes": 0.4},
		"arbusto": {"seed": 1, "tipo": "arbusto", "largura": 1.3, "altura": 1.0, "profundidade": 1.3,
			"irregularidade": 0.5, "desgaste": 0.2, "complexidade": 0, "detalhes": 6, "paleta": "sombria",
			"espessura": 0.03, "inclinacao": 0.0, "torcao": 0.0, "copa": 0.8, "raizes": 0.0},
		"arbusto_seco": {"seed": 1, "tipo": "arbusto_seco", "largura": 1.5, "altura": 1.2, "profundidade": 1.5,
			"irregularidade": 0.7, "desgaste": 0.7, "complexidade": 1, "detalhes": 6, "paleta": "sombria",
			"espessura": 0.05, "inclinacao": 0.0, "torcao": 0.0, "copa": 0.0, "raizes": 0.0},
		"toco": {"seed": 1, "tipo": "toco", "largura": 1.2, "altura": 0.7, "profundidade": 1.2,
			"irregularidade": 0.5, "desgaste": 0.7, "complexidade": 0, "detalhes": 5, "paleta": "sombria",
			"espessura": 0.4, "inclinacao": 0.0, "torcao": 0.3, "copa": 0.0, "raizes": 0.65},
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


## {"malha": Malha madeira, "folhagem": Malha, "galhos": esqueleto}
static func _montar(q: Dictionary) -> Dictionary:
	var galhos := ArvoreEsqueleto.gerar(q)
	var r := ArvoreMalha.construir(q, galhos)
	r["galhos"] = galhos
	return r


static func _para_mesh(r: Dictionary) -> ArrayMesh:
	return MalhaProc.para_array_mesh_superficies({"madeira": r.madeira, "folhagem": r.folhagem}, VARIACAO_FACE)


static func gerar(p: Dictionary) -> ArrayMesh:
	return _para_mesh(_montar(normalizar(p)))


## Colisor: só o tronco (prisma de 8 lados do chão até ~2 m, seguindo a inclinação), sem colisor nos arbustos.
static func colisor(p: Dictionary) -> Shape3D:
	var q := normalizar(p)
	return _colisor_de(q, _montar(q).galhos)


static func gerar_completo(p: Dictionary) -> Dictionary:
	var q := normalizar(p)
	var r := _montar(q)
	return {"malha": _para_mesh(r), "colisor": _colisor_de(q, r.galhos)}


static func _colisor_de(q: Dictionary, galhos: Array) -> Shape3D:
	var raio: float = q.espessura * 1.05
	match q.tipo:
		"arbusto", "arbusto_seco":
			return null
		"toco":
			if q.altura < 0.35:
				return null
			return ObjetoConjunto.colisor_cilindro(Vector3(0, 0, 0), Vector3(0, q.altura, 0), q.espessura * 1.1)
	var pts: PackedVector3Array = galhos[0].pts
	var topo := pts[pts.size() - 1]
	for k in range(1, pts.size()):             # ponto do tronco a 2 m de altura
		if pts[k].y >= 2.0:
			topo = pts[k - 1].lerp(pts[k], clampf((2.0 - pts[k - 1].y) / maxf(pts[k].y - pts[k - 1].y, 0.001), 0.0, 1.0))
			break
	return ObjetoConjunto.colisor_cilindro(Vector3(pts[0].x, 0, pts[0].z), topo, raio)
