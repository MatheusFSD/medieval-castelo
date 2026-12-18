class_name CasaPlanta
extends RefCounted
## Planta da casa: lista de VOLUMES retangulares alinhados aos eixos (corpo principal + ala, anexo ou torre).
## Volume = {id, x0, x1, z0, z1 (parede do térreo), n (andares), h (altura do andar), eixo ("x"|"z": direção
## da cumeeira), tel (tipo de telhado), incl (subida/avanço), bal (balanço por andar), pedra (todos os
## andares de pedra), alta (normal da face alta, só meia-água), y_alto (altura da borda alta, só anexo)}.
## O balanço (jetty) avança o andar de cima sobre a rua: +Z (frente) por inteiro, -Z (trás) por 60 %.

const LADOS := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]   # +Z, -Z, +X, -X


## Retângulo (x, z) das paredes do andar `f`, já com o balanço acumulado.
static func fp(v: Dictionary, f: int) -> Rect2:
	var b: float = v.bal * f
	return Rect2(v.x0, v.z0 - b * 0.6, v.x1 - v.x0, (v.z1 + b) - (v.z0 - b * 0.6))


static func _vol(id: int, x0: float, x1: float, z0: float, z1: float, n: int, h: float, eixo: String, tel: String,
		incl: float, bal := 0.0) -> Dictionary:
	return {"id": id, "x0": x0, "x1": x1, "z0": z0, "z1": z1, "n": n, "h": h, "eixo": eixo, "tel": tel, "incl": incl,
		"bal": bal, "pedra": false, "alta": Vector3.ZERO, "y_alto": 0.0}


static func construir(o: CasaObra) -> void:
	var q := o.p
	# A seed mexe nas proporções (±9 % da planta, ±10 % do telhado) e, no casebre, sorteia o telhado e se tem puxado.
	var rj := RuidoProc.rng(q.seed, 920)
	var w: float = float(q.largura) * (1.0 + rj.randf_range(-0.09, 0.09))
	var d: float = float(q.profundidade) * (1.0 + rj.randf_range(-0.09, 0.09))
	var n: int = 1 if (q.tipo == "casebre" or q.tipo == "capela") else int(q.andares)
	var tel: String = q.telhado
	var incl: float = float(q.inclinacao_telhado) * rj.randf_range(0.92, 1.1)
	var planta: String = q.planta
	if q.tipo == "casebre" and planta == "retangular":
		var r := rj.randf()
		if r < 0.3:
			tel = "meia_agua"
		elif r < 0.45:
			tel = "quatro_aguas"
		if rj.randf() < 0.4:
			planta = "com_anexo"
	var bal: float = q.balanco if n > 1 else 0.0
	var re := o.re
	var eixo := "x" if (w >= d or tel == "meia_agua") else "z"
	var v0 := _vol(0, -w * 0.5, w * 0.5, -d * 0.5, d * 0.5, n, o.h, eixo, tel, incl, bal)
	if tel == "meia_agua":
		v0.alta = Vector3(0, 0, -1)
	if q.tipo == "capela":
		v0.pedra = true
		v0["capela"] = true
	o.vols = [v0]
	var lado := 1.0 if re.randf() < 0.5 else -1.0
	match planta:
		"em_L":
			_ala(o, v0, lado)
		"com_anexo":
			_anexo(o, v0)
		"torreada":
			_torre(o, v0, lado)
	# Centra a planta em x/z.
	var caixa := Rect2(o.vols[0].x0, o.vols[0].z0, o.vols[0].x1 - o.vols[0].x0, o.vols[0].z1 - o.vols[0].z0)
	for v in o.vols:
		caixa = caixa.merge(Rect2(v.x0, v.z0, v.x1 - v.x0, v.z1 - v.z0))
	var c := caixa.get_center()
	for v in o.vols:
		v.x0 -= c.x
		v.x1 -= c.x
		v.z0 -= c.y
		v.z1 -= c.y


## Ala em L: perpendicular ao corpo principal, rente a uma das pontas, avançando para a frente (eixo x)
## ou para o lado (eixo z); a cumeeira da ala cruza a do corpo (vales de verdade).
static func _ala(o: CasaObra, v0: Dictionary, lado: float) -> void:
	var re := o.re
	var larg_ala := clampf(minf(v0.x1 - v0.x0, v0.z1 - v0.z0) * re.randf_range(0.78, 0.95), 3.2, 5.2)
	var comp := re.randf_range(2.4, 3.6)
	var n_ala := maxi(1, v0.n - (1 if (v0.n >= 2 and re.randf() < 0.4) else 0))
	var tel: String = "duas_aguas" if v0.tel == "meia_agua" else v0.tel
	var v1: Dictionary
	if v0.eixo == "x":
		var xa: float = v0.x1 if lado > 0.0 else v0.x0 + larg_ala
		var z0a: float = v0.z0 + (v0.z1 - v0.z0) * re.randf_range(0.2, 0.4)
		v1 = _vol(1, xa - larg_ala, xa, z0a, v0.z1 + comp, n_ala, v0.h, "z", tel, v0.incl, v0.bal)
	else:
		var fracao: float = (v0.x1 - v0.x0) * re.randf_range(0.2, 0.4)
		var xa: float = (v0.x0 + fracao) if lado > 0.0 else (v0.x0 - comp)
		var xb: float = (v0.x1 + comp) if lado > 0.0 else (v0.x1 - fracao)
		v1 = _vol(1, xa, xb, v0.z1 - larg_ala, v0.z1, n_ala, v0.h, "x", tel, v0.incl, v0.bal)
	o.vols.append(v1)


## Puxado (anexo) de meia-água encostado numa parede do corpo principal, com a borda alta sob o andar de cima.
static func _anexo(o: CasaObra, v0: Dictionary) -> void:
	var re := o.re
	var prof := re.randf_range(2.2, 3.0)
	var h_a: float = o.h * 0.88
	var v1: Dictionary
	var lado_a := re.randi_range(0, 2)
	if lado_a == 2:                     # nos fundos
		var la: float = (v0.x1 - v0.x0) * re.randf_range(0.5, 0.85)
		var xa: float = v0.x0 + re.randf() * ((v0.x1 - v0.x0) - la)
		v1 = _vol(1, xa, xa + la, v0.z0 - prof, v0.z0, 1, h_a, "x", "meia_agua", 0.5)
		v1.alta = Vector3(0, 0, 1)
	else:                               # na lateral (+x ou -x)
		var la: float = (v0.z1 - v0.z0) * re.randf_range(0.55, 0.9)
		var za: float = v0.z0 + re.randf() * ((v0.z1 - v0.z0) - la)
		var sx := 1.0 if lado_a == 0 else -1.0
		v1 = _vol(1, v0.x1 if sx > 0.0 else v0.x0 - prof, v0.x1 + prof if sx > 0.0 else v0.x0, za, za + la, 1, h_a, "z", "meia_agua", 0.5)
		v1.alta = Vector3(-sx, 0, 0)
	v1.y_alto = o.h - 0.04
	o.vols.append(v1)


## Torre quadrada de pedra num canto, mais alta que o corpo, com telhado piramidal.
static func _torre(o: CasaObra, v0: Dictionary, lado: float) -> void:
	var re := o.re
	var lado_t := re.randf_range(3.0, 3.6)
	var tras := re.randf() < 0.35
	var x0t: float = (v0.x1 - 0.9) if lado > 0.0 else (v0.x0 + 0.9 - lado_t)
	var z1t: float = (v0.z0 + lado_t - 0.9) if tras else (v0.z1 + 0.7)
	var v1 := _vol(1, x0t, x0t + lado_t, z1t - lado_t, z1t, v0.n + 1, o.h, "x", "quatro_aguas", 1.6)
	v1.pedra = true
	o.vols.append(v1)
