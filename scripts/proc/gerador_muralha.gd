class_name GeradorMuralha
extends RefCounted
## Gerador procedural de MÓDULOS de muralha (low-poly, sombreamento plano, dark fantasy) que se conectam perfeitamente.
##
## CONVENÇÃO (vale para todos os módulos):
##  - O módulo corre ao longo de X, centrado na origem: x de -comprimento/2 a +comprimento/2. Base em y = 0, linha central em z = 0.
##  - Lado de FORA (inimigo) = +Z; lado da cidade = -Z. A altura total (`altura`, 5 m por padrão) é a do topo dos merlões.
##  - SEÇÃO PADRÃO (ver MuralhaObra): talude interno e externo, face, adarve (passarela) a altura-1,9, parapeito externo de 0,55 m
##    até altura-0,9 e merlões de 1,1 m por cima. Nas extremidades livres a seção é EXATAMENTE essa em TODO módulo: o ruído, a
##    irregularidade e o desgaste vão a zero por máscara suave, a seção passa pelo centro de um merlão (meio merlão em cada ponta) e
##    nada é sorteado ali. Dois módulos quaisquer, com quaisquer seeds, encostam sem fresta nem degrau (pontas em x = +-comprimento/2).
##  - `canto`: L de 90 graus, quina convexa em (+x, +z). Pontas livres: x = -comprimento/2 (normal -X, lado de fora +Z) e
##    z = -comprimento/2 (normal -Z, lado de fora +X). Um reto vizinho da ponta -Z entra com yaw +90 graus e centro em (0, 0, -comprimento/2 - c/2).
##  - `torre` / `torre_quadrada` (centradas em 0,0, mais altas que a muralha): tocos de muro padrão em -X e em +X (`ligacao`
##    "passagem") ou em -X e -Z ("canto", como o canto).
##  - `portao`: torre-portão com passagem em arco ao longo de Z (vão livre 5,2 m x 4,4 m); `comprimento` >= 12.
##  - `reto_arruinado`: brecha com perfil quebrado e entulho ao pé; `contraforte`: reto com dois contrafortes fora e escada de pedra dentro.
## Superfícies: "pedra" (+ "madeira", "telha", "ferro" só onde existem: torres com telhado, grade do portão).
## Uso: var p := GeradorMuralha.predefinicoes()["portao"]; p["seed"] = 3; var malha := GeradorMuralha.gerar(p)
## `colisores(p)` devolve as peças corretas; `colisor(p)` um envelope convexo simples.

const TIPOS := ["reto", "canto", "torre", "portao", "reto_arruinado", "torre_quadrada", "contraforte"]
const LIGACOES := ["passagem", "canto"]
const COBERTURAS := ["aberta", "conica"]
const VARIACAO_FACE := 0.05


static func esquema() -> Array[Dictionary]:
	var e: Array[Dictionary] = [
		{"nome": "seed", "rotulo": "Semente", "tipo": "int", "min": 0, "max": 999999, "passo": 1, "padrao": 1},
		{"nome": "tipo", "rotulo": "Tipo", "tipo": "opcao", "opcoes": TIPOS, "padrao": "reto"},
		{"nome": "comprimento", "rotulo": "Comprimento (múltiplos de 4 m)", "tipo": "float", "min": 4.0, "max": 24.0, "passo": 4.0, "padrao": 8.0},
		{"nome": "altura", "rotulo": "Altura (m)", "tipo": "float", "min": 3.0, "max": 9.0, "passo": 0.1, "padrao": 5.0},
		{"nome": "espessura", "rotulo": "Espessura (m)", "tipo": "float", "min": 1.0, "max": 2.6, "passo": 0.1, "padrao": 1.6},
		{"nome": "ameias", "rotulo": "Ameias (por 4 m)", "tipo": "int", "min": 1, "max": 3, "passo": 1, "padrao": 2},
		{"nome": "irregularidade", "rotulo": "Irregularidade", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.4},
		{"nome": "desgaste", "rotulo": "Desgaste", "tipo": "float", "min": 0.0, "max": 1.0, "passo": 0.01, "padrao": 0.3},
		{"nome": "complexidade", "rotulo": "Complexidade (estações / lados)", "tipo": "int", "min": 0, "max": 2, "passo": 1, "padrao": 1},
		{"nome": "detalhes", "rotulo": "Detalhes (blocos em relevo)", "tipo": "int", "min": 0, "max": 12, "passo": 1, "padrao": 6},
		{"nome": "paleta", "rotulo": "Paleta", "tipo": "opcao", "opcoes": MuralhaObra.nomes_paleta(), "padrao": "cinza_frio"},
		{"nome": "ligacao", "rotulo": "Ligação da torre", "tipo": "opcao", "opcoes": LIGACOES, "padrao": "passagem"},
		{"nome": "cobertura", "rotulo": "Cobertura da torre", "tipo": "opcao", "opcoes": COBERTURAS, "padrao": "aberta"},
		{"nome": "grade", "rotulo": "Grade levadiça (portão)", "tipo": "int", "min": 0, "max": 1, "passo": 1, "padrao": 0},
	]
	return e


static func predefinicoes() -> Dictionary:
	return {
		"muro_reto": {"seed": 1, "tipo": "reto", "comprimento": 8.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.4,
			"desgaste": 0.3, "complexidade": 1, "detalhes": 6, "paleta": "cinza_frio"},
		"muro_reto_longo": {"seed": 1, "tipo": "reto", "comprimento": 16.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.5,
			"desgaste": 0.4, "complexidade": 1, "detalhes": 8, "paleta": "esverdeada"},
		"muro_arruinado": {"seed": 1, "tipo": "reto_arruinado", "comprimento": 8.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.6,
			"desgaste": 0.85, "complexidade": 1, "detalhes": 6, "paleta": "enegrecida"},
		"canto": {"seed": 1, "tipo": "canto", "comprimento": 8.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.4,
			"desgaste": 0.3, "complexidade": 1, "detalhes": 6, "paleta": "cinza_frio"},
		"torre_redonda": {"seed": 1, "tipo": "torre", "comprimento": 8.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.4,
			"desgaste": 0.35, "complexidade": 1, "detalhes": 6, "paleta": "cinza_frio", "ligacao": "passagem", "cobertura": "conica"},
		"torre_quadrada": {"seed": 1, "tipo": "torre_quadrada", "comprimento": 8.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.4,
			"desgaste": 0.3, "complexidade": 1, "detalhes": 6, "paleta": "esverdeada", "ligacao": "canto", "cobertura": "aberta"},
		"portao": {"seed": 1, "tipo": "portao", "comprimento": 12.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.35,
			"desgaste": 0.3, "complexidade": 1, "detalhes": 6, "paleta": "cinza_frio", "grade": 0},
		"portao_com_grade": {"seed": 1, "tipo": "portao", "comprimento": 12.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.4,
			"desgaste": 0.5, "complexidade": 1, "detalhes": 6, "paleta": "esverdeada", "grade": 1},
		"contraforte": {"seed": 1, "tipo": "contraforte", "comprimento": 8.0, "altura": 5.0, "espessura": 1.6, "ameias": 2, "irregularidade": 0.45,
			"desgaste": 0.4, "complexidade": 1, "detalhes": 6, "paleta": "enegrecida"},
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
	var c := maxf(4.0, roundf(float(q.comprimento) / 4.0) * 4.0)
	match q.tipo:
		"canto":
			c = maxf(c, 8.0)
		"torre", "torre_quadrada":
			c = maxf(c, 8.0)
		"portao":
			c = maxf(c, 12.0)
		"reto_arruinado", "contraforte":
			c = maxf(c, 8.0)            # a brecha e a escada precisam de espaço longe das pontas
	q.comprimento = c
	return q


static func _construir(p: Dictionary) -> MuralhaObra:
	var o := MuralhaObra.new(normalizar(p))
	match o.p.tipo:
		"canto":
			MuralhaModulo.canto(o)
		"torre", "torre_quadrada":
			var dm := MuralhaTorre.dim(o)
			MuralhaModulo.tocos(o, o.p.ligacao, 1.0, float(dm.apotema) + 0.38 + 0.7 - 1.0)
			MuralhaTorre.construir(o)
		"portao":
			MuralhaPortao.construir(o)
		_:
			MuralhaModulo.reto(o)
	MuralhaPerfil.pintar(o)
	return o


static func gerar(p: Dictionary) -> ArrayMesh:
	return _malha(_construir(p))


static func _malha(o: MuralhaObra) -> ArrayMesh:
	return MalhaProc.para_array_mesh_superficies({"pedra": o.pedra, "madeira": o.madeira, "telha": o.telha, "ferro": o.ferro}, VARIACAO_FACE)


static func gerar_completo(p: Dictionary) -> Dictionary:
	var o := _construir(p)
	return {"malha": _malha(o), "colisor": _hull(_pontos(colisores(p)))}


## Envelope convexo simples de todas as peças (ConvexPolygonShape3D com pontos já na posição certa).
static func colisor(p: Dictionary) -> Shape3D:
	return _hull(_pontos(colisores(p)))


## Peças de colisão corretas: lista de {"forma": Shape3D, "transform": Transform3D}. Os pontos já estão na posição
## do módulo (transform = identidade). Portão: dois pilares + lintel (o vão fica livre) + os tocos de muro.
static func colisores(p: Dictionary) -> Array:
	var o := MuralhaObra.new(normalizar(p))
	var la := o.comp * 0.5
	var pe := o.t + o.to
	var pecas := []
	match o.p.tipo:
		"canto":
			pecas.append(_caixa(-la, o.t + o.to, -pe, pe, o.alt))
			pecas.append(_caixa(-pe, pe, -la, o.t, o.alt))
		"torre", "torre_quadrada":
			var dm := MuralhaTorre.dim(o)
			var rr: float = dm.raio + 0.5
			var ps := PackedVector3Array()
			for k in int(dm.n):
				var a: float = float(dm.fase) + TAU * k / int(dm.n)
				ps.append(Vector3(cos(a) * rr, 0, sin(a) * rr))
				ps.append(Vector3(cos(a) * (rr - 0.4), dm.ht, sin(a) * (rr - 0.4)))
			pecas.append(_forma(ps))
			pecas.append(_caixa(-la, -1.0, -pe, pe, o.alt))
			if o.p.ligacao == "canto":
				pecas.append(_caixa(-pe, pe, -la, -1.0, o.alt))
			else:
				pecas.append(_caixa(1.0, la, -pe, pe, o.alt))
		"portao":
			var hg := MuralhaPortao.altura(o)
			var w := MuralhaPortao.LARG * 0.5
			pecas.append(_caixa(-w, -MuralhaPortao.VAO * 0.5, MuralhaPortao.Z_DENTRO, MuralhaPortao.Z_FORA, hg))
			pecas.append(_caixa(MuralhaPortao.VAO * 0.5, w, MuralhaPortao.Z_DENTRO, MuralhaPortao.Z_FORA, hg))
			pecas.append(_caixa(-MuralhaPortao.VAO * 0.5, MuralhaPortao.VAO * 0.5, MuralhaPortao.Z_DENTRO, MuralhaPortao.Z_FORA, hg, MuralhaPortao.VAO_ALT))
			pecas.append(_caixa(-la, -w, -pe, pe, o.alt))
			pecas.append(_caixa(w, la, -pe, pe, o.alt))
		_:
			pecas.append(_caixa(-la, la, -pe, pe, o.alt))
	return pecas


static func _caixa(x0: float, x1: float, z0: float, z1: float, y1: float, y0 := 0.0) -> Dictionary:
	return _forma(PackedVector3Array([Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1),
		Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1)]))


static func _forma(pts: PackedVector3Array) -> Dictionary:
	var f := ConvexPolygonShape3D.new()
	f.points = pts
	return {"forma": f, "transform": Transform3D.IDENTITY}


static func _pontos(pecas: Array) -> PackedVector3Array:
	var r := PackedVector3Array()
	for pc in pecas:
		r.append_array((pc.forma as ConvexPolygonShape3D).points)
	return r


static func _hull(pts: PackedVector3Array) -> Shape3D:
	var f := ConvexPolygonShape3D.new()
	f.points = pts
	return f
