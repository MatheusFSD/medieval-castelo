class_name CasaForma
extends RefCounted
## Irregularidade da casa: UM campo contínuo de deslocamento aplicado a TODOS os vértices no fim (assim
## nunca abre fresta entre peças). A base (y = 0) não se mexe; o resto sai do prumo proporcional à altura
## (a casa inteira se inclina para um lado), as paredes empenam (barriga de ruído de baixa frequência) e o
## telhado afunda de leve. É plausível: nada passa de ~5 % da altura de inclinação.


static func empenar(o: CasaObra) -> void:
	var irr := o.irr
	if irr < 0.01:
		return
	var alto := 3.0
	for v in o.vols:
		alto = maxf(alto, CasaTelhado.y_cume(v))
	var semente: int = o.p.seed
	var rg := RuidoProc.rng(semente, 910)
	var ang := rg.randf() * TAU
	var incl := Vector2(cos(ang), sin(ang)) * irr * rg.randf_range(0.045, 0.085)
	var barriga := RuidoProc.fbm(semente, 911, 0.55, 2)
	var varia := RuidoProc.fbm(semente, 912, 0.12, 2)
	var afunda := RuidoProc.fbm(semente, 913, 0.25, 2)
	var y_beiral := 1e9
	for v in o.vols:
		y_beiral = minf(y_beiral, (v.g as Dictionary).ytop)
	ConstrucaoUtil.deformar(o.malhas(), func(p: Vector3) -> Vector3:
		var k := clampf(p.y / alto, 0.0, 1.0)
		var inclina := (0.7 + 0.6 * (0.5 + varia.get_noise_2d(p.x, p.z))) * p.y
		var dx := incl.x * inclina
		var dz := incl.y * inclina
		var b := irr * 0.16 * smoothstep(0.0, 0.4, k)
		dx += b * barriga.get_noise_3dv(p + Vector3(0, 0, 7.0))
		dz += b * barriga.get_noise_3dv(p + Vector3(13.0, 0, 0))
		var dy := -irr * 0.2 * (0.5 + 0.5 * afunda.get_noise_2d(p.x, p.z)) * smoothstep(y_beiral, y_beiral + 1.5, p.y)
		return Vector3(p.x + dx, p.y + dy, p.z + dz))
