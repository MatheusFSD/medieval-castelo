class_name ObjetoBraseiro
extends RefCounted
## Braseiro de ferro: o tripé, o cesto de barras e a brasa dentro.
##
## É o objeto que estava faltando no castelo inteiro. Até aqui não havia UMA fonte de luz pontual:
## a masmorra, a sala de tortura e a barbacã eram escuras por igual, e sem poça de luz quente não
## existe o contraste de Fear & Hunger — existe só um lugar cinza. Todo o relevo que o shader
## calcula também não aparecia lá dentro, porque relevo precisa de luz com direção.
##
## A BRASA é uma superfície à parte ("brasa"), com emissão: ela acende sozinha, sem depender da
## luz do lugar. A OmniLight que a acompanha não vem na malha — quem põe o braseiro na cena é que
## pendura a luz (ver CenarioCastelo), porque luz é decisão de level design, não de modelo.
##
## Parâmetros: largura = boca do cesto, altura = até a borda, detalhes = nº de barras,
## complexidade 2 = argolas e corrente, desgaste = barras faltando, tripé torto, brasa apagada.

const PERNAS := 3


## Braseiro de pé sobre tripé. Base em y = 0.
static func braseiro(q: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var P := ObjetoCor.partes()
	var pal := ObjetoCor.paleta(q.paleta)
	var boca := (float(q.largura) + float(q.profundidade)) * 0.25     # raio da boca
	var h: float = q.altura
	var de: float = q.desgaste
	var ir: float = q.irregularidade
	var nb := clampi(int(q.detalhes), 7, 16)
	var fundo := h - boca * 0.95                                      # onde começa o cesto
	var cor_ferro := ObjetoCor.ferro(pal, rng, 0.35 + 0.45 * de)

	# --- tripé: três pernas abrindo para fora, com o pé virado ---------------------------------
	var giro0 := rng.randf() * TAU
	for k in PERNAS:
		var a := giro0 + TAU * float(k) / float(PERNAS) + rng.randf_range(-0.1, 0.1) * ir
		var torto := rng.randf_range(-0.09, 0.09) * ir
		var pe := Vector3(cos(a) * boca * 1.15, 0.0, sin(a) * boca * 1.15)
		var topo := Vector3(cos(a + torto) * boca * 0.82, fundo + 0.04, sin(a + torto) * boca * 0.82)
		FormaUtil.haste(P.ferro, pe, topo, 0.035, 0.028, 4, cor_ferro * 0.8, cor_ferro)
		# o pé em garra, apoiado no chão
		var garra := pe + Vector3(cos(a), 0.0, sin(a)) * 0.09
		FormaUtil.haste(P.ferro, pe + Vector3(0, 0.04, 0), garra, 0.03, 0.02, 4, cor_ferro * 0.7, cor_ferro * 0.9)

	# --- cesto: tronco de cone invertido feito de barras verticais ----------------------------
	var faltando := -1
	if de > 0.45 and rng.randf() < de:
		faltando = rng.randi() % nb
	for k in nb:
		if k == faltando:
			continue
		var a := giro0 + TAU * float(k) / float(nb)
		var a2 := a + rng.randf_range(-0.05, 0.05) * ir
		var baixo := Vector3(cos(a) * boca * 0.46, fundo, sin(a) * boca * 0.46)
		var cima := Vector3(cos(a2) * boca, h, sin(a2) * boca)
		var c := cor_ferro * rng.randf_range(0.82, 1.1)
		FormaUtil.haste(P.ferro, baixo, cima, 0.022, 0.019, 4, c * 0.85, c)
	# dois aros horizontais prendendo as barras, e o fundo chapado
	# Um aro no fundo e outro NA BORDA. Com o de cima no meio, as barras sobram para fora e o
	# braseiro vira coroa de espinhos em vez de cesto.
	for nivel in [0.0, 0.52, 1.0]:
		var y := lerpf(fundo, h, nivel)
		var r := lerpf(boca * 0.46, boca, nivel)
		var anel := FormaUtil.anel_poly(y, nb, r, r, giro0)
		for i in anel.size():
			FormaUtil.haste(P.ferro, anel[i], anel[(i + 1) % anel.size()], 0.021, 0.021, 4,
				cor_ferro * 0.85, cor_ferro * 1.05)
	FormaUtil.leque(P.ferro, Vector3(0, fundo - 0.012, 0),
		FormaUtil.anel_poly(fundo - 0.012, nb, boca * 0.47, boca * 0.47, giro0), cor_ferro * 0.6)

	# --- brasa: carvão dentro do cesto, mais aceso no meio -------------------------------------
	# `apagado` sobe com o desgaste: braseiro de corredor esquecido fica só com carvão frio.
	# O carvão se amontoa: no fundo do cesto ele não apareceria, porque as barras tapam. O monte
	# sobe quase até a borda, que é onde a luz tem como sair.
	var apagado := clampf(de * 0.75 - 0.22, 0.0, 0.85)
	var nc := clampi(nb + 4, 9, 20)
	var raio_monte := boca * 0.62
	for k in nc:
		var a := rng.randf() * TAU
		var t := sqrt(rng.randf())
		var rr := raio_monte * t
		var pico := pow(1.0 - t, 1.4) * boca * 0.52
		var centro := Vector3(cos(a) * rr, fundo + 0.05 + pico + rng.randf_range(-0.02, 0.03), sin(a) * rr)
		# o meio do monte queima mais que a borda: é lá que o ar não chega e a brasa segura
		var vivo := clampf((1.0 - t * 0.85) * rng.randf_range(0.65, 1.25) - apagado, 0.0, 1.0)
		var tam := Vector3(1, 0.62, 1) * rng.randf_range(0.07, 0.125)
		var destino: MalhaProc.Malha = P.brasa if vivo > 0.18 else P.pedra
		FormaUtil.blob(destino, centro, tam, ObjetoCor.brasa(vivo) * 0.7, ObjetoCor.brasa(vivo),
			{"rng": rng, "amp": 0.38, "achatar": 0.75})

	# --- argolas e corrente de pendurar (só na complexidade cheia) -----------------------------
	if int(q.complexidade) >= 2:
		for k in 2:
			var a := giro0 + PI * float(k) + 0.4
			var p := Vector3(cos(a) * boca * 1.04, h - 0.09, sin(a) * boca * 1.04)
			ObjetoHorror.argola(P.ferro, p, 0.07, 0.014, 7,
				Basis(Vector3.UP, a) * Basis(Vector3(1, 0, 0), PI * 0.5), cor_ferro)

	return {"partes": P, "enterro": 0.0,
		"col": ObjetoConjunto.pontos_cilindro(Vector3.ZERO, Vector3(0, h * 0.8, 0), boca * 0.9, 8)}
