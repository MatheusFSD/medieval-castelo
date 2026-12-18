class_name MuralhaPortao
extends RefCounted
## Torre-portão: bloco de pedra mais alto e mais espesso que a muralha, com passagem em arco (poliedro de poucos
## segmentos) ao longo de Z. O vão livre tem 5,2 m de largura x 4,4 m de altura (o arco só começa ACIMA de 4,4 m,
## então um retângulo 5 x 4,4 cabe inteiro). Coroamento de ameias, mata-cães (galeria saliente com furos) sobre o arco de
## fora e, opcional, grade levadiça de ferro erguida pela metade. Tocos de muro padrão ligam às pontas de x = +-comp/2.

const LARG := 8.4            # largura (x) do bloco
const Z_FORA := 2.4          # face externa (+Z)
const Z_DENTRO := -2.0       # face interna (-Z)
const VAO := 5.2             # largura livre
const VAO_ALT := 4.4         # altura livre

## Pontos do arco (x, y) do vão, da esquerda para a direita, partindo e chegando no chão.
const ARCO := [Vector2(-2.6, 0.0), Vector2(-2.6, 4.4), Vector2(-2.05, 4.85), Vector2(-1.1, 5.2), Vector2(0.0, 5.3),
	Vector2(1.1, 5.2), Vector2(2.05, 4.85), Vector2(2.6, 4.4), Vector2(2.6, 0.0)]


static func altura(o: MuralhaObra) -> float:
	return o.alt + 3.0


static func construir(o: MuralhaObra) -> void:
	MuralhaModulo.tocos(o, "passagem", LARG * 0.5 - 0.3, 0.0)
	var hg := altura(o)
	var y_pt := hg - o.merl_h
	var cp: Color = o.cor("pedra", 0.05)
	var arco := []
	for q in ARCO:
		arco.append(q)
	# Faces de fora e de dentro com a abertura em arco.
	ConstrucaoUtil.parede_arco(o.pedra, Vector3(-LARG * 0.5, 0, Z_FORA), Vector3(1, 0, 0), Vector3(0, 0, 1), LARG, y_pt,
		_arco_u(LARG * 0.5), cp)
	ConstrucaoUtil.parede_arco(o.pedra, Vector3(LARG * 0.5, 0, Z_DENTRO), Vector3(-1, 0, 0), Vector3(0, 0, -1), LARG, y_pt,
		_arco_u(LARG * 0.5), cp.darkened(0.05))
	# Laterais do bloco (x = +-LARG/2).
	for lado in [-1.0, 1.0]:
		var x: float = lado * LARG * 0.5
		ConstrucaoUtil.quad(o.pedra, Vector3(x, 0, Z_DENTRO), Vector3(x, 0, Z_FORA), Vector3(x, y_pt, Z_FORA), Vector3(x, y_pt, Z_DENTRO),
			cp.darkened(0.1), Vector3(lado, 0, 0))
	# Passagem: o contorno do vão extrudado em Z, voltado para dentro do vão.
	var cen := Vector3(0, 2.4, 0)
	for k in ARCO.size() - 1:
		var a: Vector2 = ARCO[k]
		var b: Vector2 = ARCO[k + 1]
		var meio := Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0.0)
		ConstrucaoUtil.quad(o.pedra, Vector3(a.x, a.y, Z_DENTRO), Vector3(b.x, b.y, Z_DENTRO), Vector3(b.x, b.y, Z_FORA), Vector3(a.x, a.y, Z_FORA),
			cp.darkened(0.3), cen - meio)
	# Coroamento: piso, face interna do parapeito, topo e merlões.
	var y_f := y_pt - 1.0
	var e := 0.5
	ConstrucaoUtil.quad(o.pedra, Vector3(-LARG * 0.5 + e, y_f, Z_DENTRO + e), Vector3(LARG * 0.5 - e, y_f, Z_DENTRO + e), Vector3(LARG * 0.5 - e, y_f, Z_FORA - e),
		Vector3(-LARG * 0.5 + e, y_f, Z_FORA - e), cp.darkened(0.3), Vector3.UP)
	var lados := [[Vector3(0, 0, 1), Z_FORA, LARG], [Vector3(0, 0, -1), Z_DENTRO, LARG], [Vector3(1, 0, 0), LARG * 0.5, Z_FORA - Z_DENTRO],
		[Vector3(-1, 0, 0), -LARG * 0.5, Z_FORA - Z_DENTRO]]
	for ld in lados:
		_parapeito(o, ld[0], ld[1], ld[2], y_f, y_pt, cp)
	_relevo(o, y_pt, cp)
	_guaritas(o, y_pt, cp)
	if o.p.tipo == "portao":
		_mata_caes(o, y_pt, cp)
		if int(o.p.grade) > 0:
			_grade(o)


## Guaritas (bartizans) de canto, em balanço sobre mísulas cônicas, com telhadinho: a seed escolhe nenhuma, as duas de
## fora ou as quatro (muda a silhueta do portão).
static func _guaritas(o: MuralhaObra, y_pt: float, cp: Color) -> void:
	var r := RuidoProc.rng(o.p.seed, 811).randf()
	if r < 0.3:
		return
	var cantos := [Vector2(-1, Z_FORA), Vector2(1, Z_FORA)]
	if r > 0.7:
		cantos.append_array([Vector2(-1, Z_DENTRO), Vector2(1, Z_DENTRO)])
	for c in cantos:
		var cx: float = c.x * (LARG * 0.5 - 0.25)
		var cz: float = c.y - signf(c.y - (Z_FORA + Z_DENTRO) * 0.5) * 0.25
		ConstrucaoUtil.cilindro(o.pedra, Vector3(cx, y_pt - 2.3, cz), 0.3, 0.95, 1.2, 8, cp.darkened(0.08), false, 0.2)
		ConstrucaoUtil.cilindro(o.pedra, Vector3(cx, y_pt - 1.1, cz), 0.95, 0.95, 2.3, 8, cp.lightened(0.03), false, 0.2)
		ConstrucaoUtil.cilindro(o.telha, Vector3(cx, y_pt + 1.2, cz), 1.2, 0.0, 1.1, 8, o.cor("telha", 0.08), false, 0.2)


## Silhares salientes nas duas faces do bloco e nas laterais (fora do vão), em número controlado por `detalhes`.
static func _relevo(o: MuralhaObra, y_pt: float, cp: Color) -> void:
	var feitos := 0
	var tent := 0
	while feitos < o.det * 3 and tent < 120:
		tent += 1
		var face := o.re.randi() % 3
		var w := o.re.randf_range(0.5, 1.2)
		var hc := o.re.randf_range(0.25, 0.45)
		var y := o.re.randf_range(0.5, y_pt - 0.7)
		var rel := o.re.randf_range(0.03, 0.07)
		var p0: Vector3
		var p1: Vector3
		var n: Vector3
		if face < 2:
			var x := o.re.randf_range(-LARG * 0.5 + w, LARG * 0.5 - w)
			if absf(x) < 2.6 + w * 0.5 + 0.2 and y < 5.8:
				continue
			n = Vector3(0, 0, 1) if face == 0 else Vector3(0, 0, -1)
			var z := Z_FORA if face == 0 else Z_DENTRO
			p0 = Vector3(x - w * 0.5, y, z)
			p1 = Vector3(x + w * 0.5, y, z)
		else:
			var z := o.re.randf_range(Z_DENTRO + w, Z_FORA - w)
			var lado := 1.0 if o.re.randf() < 0.5 else -1.0
			n = Vector3(lado, 0, 0)
			p0 = Vector3(lado * LARG * 0.5, y, z - w * 0.5)
			p1 = Vector3(lado * LARG * 0.5, y, z + w * 0.5)
		ConstrucaoUtil.viga(o.pedra, p0, p1, n, hc, rel, ConstrucaoUtil.variar(cp, o.rc, 0.14).lightened(0.04), true, true)
		feitos += 1


## Abertura em arco medida a partir da borda esquerda da face (u = x + LARG/2).
static func _arco_u(meia: float) -> Array:
	var r := []
	for q in ARCO:
		r.append(Vector2((q as Vector2).x + meia, (q as Vector2).y))
	return r


## Parapeito de um lado do coroamento: face interna, topo e merlões. `n` = normal para fora, `c` = coordenada do plano.
static func _parapeito(o: MuralhaObra, n: Vector3, c: float, larg: float, y_f: float, y_pt: float, cp: Color) -> void:
	var t := Vector3(-n.z, 0, n.x)               # tangente (para a direita vista de fora)
	var centro := n * c + (Vector3(0, 0, (Z_FORA + Z_DENTRO) * 0.5) if absf(n.x) > 0.5 else Vector3.ZERO)
	var e := 0.5
	var dentro := centro - n * e
	var half := larg * 0.5
	ConstrucaoUtil.quad(o.pedra, dentro - t * (half - e) + Vector3(0, y_f, 0), dentro + t * (half - e) + Vector3(0, y_f, 0),
		dentro + t * (half - e) + Vector3(0, y_pt, 0), dentro - t * (half - e) + Vector3(0, y_pt, 0), cp.darkened(0.2), -n)
	ConstrucaoUtil.quad(o.pedra, centro - t * half + Vector3(0, y_pt, 0), centro + t * half + Vector3(0, y_pt, 0), dentro + t * half + Vector3(0, y_pt, 0),
		dentro - t * half + Vector3(0, y_pt, 0), cp.lightened(0.08), Vector3.UP)
	var amei: int = o.p.ameias
	if amei <= 0:
		return
	var cs := MuralhaAmeias.centros(o, -half + o.merl_w * 0.5, half - o.merl_w * 0.5)
	var h := o.merl_h + 0.02
	for k in cs.size():
		var topo := [0.0, 0.0, 0.0, 0.0]
		if o.d > 0.12 and o.re.randf() < 0.5 * o.d:
			if o.re.randf() < 0.3:
				continue
			var baixo := o.re.randf_range(0.2, 0.7) * h
			for i in 4:
				topo[i] = -baixo + o.re.randf_range(-0.12, 0.12)
		var pos := centro + t * float(cs[k]) - n * (e * 0.5) + Vector3(0, y_pt - 0.02 + h * 0.5, 0)
		ConstrucaoUtil.bloco(o.pedra, Transform3D(Basis(t, Vector3.UP, n), pos), Vector3(o.merl_w, h, e), o.cor("pedra", 0.08).lightened(0.05), topo)


## Mata-cães: galeria saliente sobre o arco externo, sustentada por mísulas, com furos escuros no piso.
static func _mata_caes(o: MuralhaObra, y_pt: float, cp: Color) -> void:
	var y1 := y_pt - 1.5
	var xf := Transform3D(Basis.IDENTITY, Vector3(0, y1 + 0.25, Z_FORA + 0.3))
	ConstrucaoUtil.caixa(o.pedra, xf, Vector3(5.8, 0.5, 0.6), cp.lightened(0.04), ConstrucaoUtil.BAIXO | ConstrucaoUtil.TRAS)
	for k in 5:
		var x := -2.4 + 1.2 * k
		ConstrucaoUtil.caixa(o.pedra, Transform3D(Basis.IDENTITY, Vector3(x, y1 - 0.45, Z_FORA + 0.22)), Vector3(0.45, 0.9, 0.44), cp.darkened(0.05),
			ConstrucaoUtil.BAIXO | ConstrucaoUtil.TRAS)
	for k in 3:
		var x := -1.7 + 1.7 * k
		var y := y1 + 0.505
		ConstrucaoUtil.quad(o.pedra, Vector3(x - 0.3, y, Z_FORA + 0.1), Vector3(x + 0.3, y, Z_FORA + 0.1), Vector3(x + 0.3, y, Z_FORA + 0.5),
			Vector3(x - 0.3, y, Z_FORA + 0.5), o.pal.vao, Vector3.UP)


## Grade levadiça de ferro, erguida pela metade (a parte de baixo fica a 2,3 m do chão).
static func _grade(o: MuralhaObra) -> void:
	var cf: Color = o.pal.ferro
	var z := 0.0
	var y0 := 2.3
	var y1 := 6.2
	for k in 14:
		var x := -2.45 + 5.05 * k / 13.0
		var tam := Vector3(0.09, y1 - y0, 0.09)
		var p := Vector3(x, (y0 + y1) * 0.5, z)
		ConstrucaoUtil.caixa(o.ferro, Transform3D(Basis.IDENTITY, p), tam, cf, ConstrucaoUtil.CIMA | ConstrucaoUtil.BAIXO)
	for y in [2.7, 3.7, 4.7]:
		ConstrucaoUtil.caixa(o.ferro, Transform3D(Basis.IDENTITY, Vector3(0, y, z)), Vector3(5.2, 0.1, 0.1), cf, ConstrucaoUtil.ESQUERDA | ConstrucaoUtil.DIREITA)
	for k in 14:
		var x := -2.45 + 5.05 * k / 13.0
		ConstrucaoUtil.quad(o.ferro, Vector3(x - 0.045, y0, 0.0), Vector3(x + 0.045, y0, 0.0), Vector3(x + 0.0, y0 - 0.22, 0.0), Vector3(x + 0.0, y0 - 0.22, 0.0), cf, Vector3(0, 0, 1))
