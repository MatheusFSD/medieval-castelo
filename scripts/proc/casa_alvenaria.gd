class_name CasaAlvenaria
extends RefCounted
## Detalhes da parede de pedra (térreo e torres): embasamento saliente e úmido, cunhais alternados nos
## cantos (longo/curto, como pedra de canto de verdade) e alguns blocos salientes. É só relevo de poucos
## centímetros: a textura "pedra" faz o resto; `detalhes` controla quantos blocos.


static func detalhes(o: CasaObra, c: Dictionary, vaos: Array) -> void:
	var n: Vector3 = c.n
	var ls: float = c.L
	var hh: float = c.H
	var cp: Color = o.cor("pedra", 0.05)
	if c.f == 0:
		# Embasamento: faixa de 0,45 m saliente, interrompida pela porta.
		var tramos := [[0.0, ls]]
		for vao in vaos:
			if vao.v0 < 0.05:
				var novo := []
				for t in tramos:
					if vao.u0 - 0.1 > t[0] + 0.05:
						novo.append([t[0], minf(t[1], vao.u0 - 0.1)])
					if vao.u1 + 0.1 < t[1] - 0.05:
						novo.append([maxf(t[0], vao.u1 + 0.1), t[1]])
				tramos = novo
		for t in tramos:
			ConstrucaoUtil.viga(o.pedra, CasaVaos._p(c, t[0], 0.22), CasaVaos._p(c, t[1], 0.22), n, 0.44, 0.07, cp.darkened(0.22))
	# Cunhais: blocos de canto alternando largura entre as duas paredes que se encontram.
	var nb := 3 if hh < 3.2 else 4
	var bh := hh / nb
	for lado_canto in [0, 1]:
		if (lado_canto == 0 and not c.e_canto) or (lado_canto == 1 and not c.d_canto):
			continue
		for i in nb:
			var longo: bool = (i + int(c.lado) / 2) % 2 == 0
			var larg := 0.62 if longo else 0.34
			var uc := larg * 0.5 if lado_canto == 0 else ls - larg * 0.5
			var v0 := i * bh + (0.12 if i == 0 and c.f == 0 else 0.03)
			ConstrucaoUtil.viga(o.pedra, CasaVaos._p(c, uc, v0), CasaVaos._p(c, uc, (i + 1) * bh - 0.03), n, larg, 0.05,
				ConstrucaoUtil.variar(cp.lightened(0.14), o.rc, 0.06), false)
	# Blocos salientes soltos (fora dos vãos).
	var feitos := 0
	var tentativas := 0
	while feitos < int(o.det) and tentativas < 30:
		tentativas += 1
		var bw := o.re.randf_range(0.35, 0.7)
		var bhh := o.re.randf_range(0.18, 0.3)
		var uc := o.re.randf_range(bw * 0.5 + 0.1, ls - bw * 0.5 - 0.1)
		var vc := o.re.randf_range(0.3, hh - 0.35)
		var livre := true
		for vao in vaos:
			if uc + bw * 0.5 > vao.u0 - 0.15 and uc - bw * 0.5 < vao.u1 + 0.15 and vc + bhh * 0.5 > vao.v0 - 0.15 and vc - bhh * 0.5 < vao.v1 + 0.2:
				livre = false
		if livre:
			ConstrucaoUtil.viga(o.pedra, CasaVaos._p(c, uc - bw * 0.5, vc), CasaVaos._p(c, uc + bw * 0.5, vc), n, bhh, 0.04,
				ConstrucaoUtil.variar(cp, o.rc, 0.14), false)
			feitos += 1
