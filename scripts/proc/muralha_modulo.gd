class_name MuralhaModulo
extends RefCounted
## Montagem dos módulos de muralha que são só corpo (loft): reto, reto_arruinado, contraforte e canto, mais os
## "tocos" de muro que ligam as torres e o portão aos vizinhos. Convenção dos eixos em GeradorMuralha (topo do arquivo).

const POLIA := 1.15           # folga entre o último merlão e o pilar de quina / a torre


## Módulo reto de -comp/2 a +comp/2 em X (também o contraforte e o reto_arruinado).
static func reto(o: MuralhaObra) -> void:
	var a := Vector3(-o.comp * 0.5, 0, 0)
	var b := Vector3(o.comp * 0.5, 0, 0)
	var lat := Vector3(0, 0, 1)
	var brecha := {}
	var evitar := []
	if o.p.tipo == "reto_arruinado":
		var larg := clampf(o.comp * 0.4, 3.2, 6.0)
		var margem := 1.6 + larg * 0.5
		var centro := o.comp * 0.5 + o.re.randf_range(-0.5, 0.5) * maxf(o.comp - 2.0 * margem, 0.0)
		brecha = {"c0": centro - larg * 0.5, "c1": centro + larg * 0.5, "centro": centro, "largura": larg, "alt": o.y_w + 0.9}
		evitar = [[brecha.c0 - 0.5, brecha.c1 + 0.5]]
	var ests := MuralhaPerfil.reta(o, a, b, lat, true, true, brecha)
	MuralhaPerfil.loft(o, ests)
	MuralhaAmeias.trecho(o, a, Vector3(1, 0, 0), lat, o.comp, true, true, 0.0, 0.0, evitar)
	MuralhaAlvenaria.relevo(o, ests, a, Vector3(1, 0, 0), lat, o.comp, true, true)
	if not brecha.is_empty():
		MuralhaAlvenaria.entulho(o, a, Vector3(1, 0, 0), lat, brecha.centro, brecha.largura)
	if o.p.tipo == "contraforte":
		_contrafortes(o)
		if o.cpx >= 1:
			_escada(o)


## Dois contrafortes (troncos de pirâmide) no lado de fora, longe das pontas.
static func _contrafortes(o: MuralhaObra) -> void:
	var cor := o.cor("pedra", 0.06).lightened(0.04)
	var perfil := PackedVector2Array([Vector2(o.t - 0.15, 0.0), Vector2(o.t + 1.05, 0.0), Vector2(o.t + 0.12, o.y_p - 0.3), Vector2(o.t - 0.15, o.y_p - 0.3)])
	for k in [-1.0, 1.0]:
		var xc: float = k * o.comp * 0.25
		# perfil em (z, y): x local = +Z mundo, y local = Y, z local (extrusão) = +X mundo
		ConstrucaoUtil.prisma(o.pedra, perfil, Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(1, 0, 0)), Vector3(xc, 0, 0)), 1.3, cor)


## Escada de pedra encostada na face interna, subindo até o adarve (cada degrau: tampo, espelho e lateral).
static func _escada(o: MuralhaObra) -> void:
	var passos := roundi(o.y_w / 0.2)
	var rs := o.y_w / passos
	var td := 0.3
	var x0 := -o.comp * 0.5 + 1.4
	var z0 := -o.t - o.ti * 0.4
	var z1 := z0 - 1.1
	var cor := o.cor("pedra", 0.05).darkened(0.05)
	for i in passos:
		var x := x0 + i * td
		var y := (i + 1) * rs
		ConstrucaoUtil.quad(o.pedra, Vector3(x, y, z0), Vector3(x + td, y, z0), Vector3(x + td, y, z1), Vector3(x, y, z1), cor.lightened(0.06), Vector3.UP)
		ConstrucaoUtil.quad(o.pedra, Vector3(x, y - rs, z0), Vector3(x, y - rs, z1), Vector3(x, y, z1), Vector3(x, y, z0), cor, Vector3(-1, 0, 0))
		ConstrucaoUtil.quad(o.pedra, Vector3(x, 0, z1), Vector3(x + td, 0, z1), Vector3(x + td, y, z1), Vector3(x, y, z1), cor.darkened(0.1), Vector3(0, 0, -1))
	var xf := x0 + passos * td
	ConstrucaoUtil.quad(o.pedra, Vector3(xf, 0, z1), Vector3(xf, 0, z0), Vector3(xf, o.y_w, z0), Vector3(xf, o.y_w, z1), cor, Vector3(1, 0, 0))


## Canto de 90 graus com a quina convexa em (+x, +z): braço A de -comp/2 até a quina em X, braço B da quina até
## z = -comp/2. As duas pontas livres (x = -comp/2 e z = -comp/2) têm a seção padrão; neste módulo o lado de fora
## de A é +Z e o de B é +X (um reto vizinho de B entra girado +90 graus em Y).
static func canto(o: MuralhaObra) -> void:
	var la := o.comp * 0.5
	var a0 := Vector3(-la, 0, 0)
	var a1 := Vector3(-1.3, 0, 0)
	var b0 := Vector3(0, 0, -1.3)
	var b1 := Vector3(0, 0, -la)
	var ests_a := MuralhaPerfil.reta(o, a0, a1, Vector3(0, 0, 1), true, false)
	var ests_b := MuralhaPerfil.reta(o, b0, b1, Vector3(1, 0, 0), false, true)
	var quina := MuralhaPerfil.estacao(o, Vector3.ZERO, Vector3(1, 0, 1), 0.0, INF)
	MuralhaPerfil.loft(o, ests_a + [quina] + ests_b)
	MuralhaAmeias.trecho(o, a0, Vector3(1, 0, 0), Vector3(0, 0, 1), la, true, false, 0.0, POLIA)
	MuralhaAmeias.trecho(o, Vector3.ZERO, Vector3(0, 0, -1), Vector3(1, 0, 0), la, false, true, POLIA, 0.0)
	var lado := 0.9
	var h := o.merl_h + 0.02
	var c := Vector3(o.t - lado * 0.5, o.y_p - 0.02 + h * 0.5, o.t - lado * 0.5)
	ConstrucaoUtil.caixa(o.pedra, Transform3D(Basis.IDENTITY, c), Vector3(lado, h, lado), o.cor("pedra", 0.08).lightened(0.05), ConstrucaoUtil.BAIXO)
	MuralhaAlvenaria.relevo(o, ests_a, a0, Vector3(1, 0, 0), Vector3(0, 0, 1), a0.distance_to(a1), true, false)
	MuralhaAlvenaria.relevo(o, ests_b, b0, Vector3(0, 0, -1), Vector3(1, 0, 0), b0.distance_to(b1), false, true)


## Tocos de muro que ligam a torre/portão aos vizinhos. `fim`: x (ou z) da ponta livre; `dentro`: até onde o toco entra.
## ligacao "passagem": toco em -X e em +X; "canto": toco em -X e em -Z (como o canto).
static func tocos(o: MuralhaObra, ligacao: String, dentro: float, folga: float) -> void:
	var la := o.comp * 0.5
	var specs := [[Vector3(-la, 0, 0), Vector3(-dentro, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]]
	if ligacao == "canto":
		specs.append([Vector3(0, 0, -dentro), Vector3(0, 0, -la), Vector3(0, 0, -1), Vector3(1, 0, 0)])
	else:
		specs.append([Vector3(dentro, 0, 0), Vector3(la, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)])
	for k in 2:
		var s: Array = specs[k]
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var comp := a.distance_to(b)
		var livre_a := k == 0
		var ests := MuralhaPerfil.reta(o, a, b, s[3], livre_a, not livre_a)
		MuralhaPerfil.loft(o, ests)
		MuralhaAmeias.trecho(o, a, s[2], s[3], comp, livre_a, not livre_a, 0.0 if livre_a else folga, folga if livre_a else 0.0)
		MuralhaAlvenaria.relevo(o, ests, a, s[2], s[3], comp, livre_a, not livre_a)
