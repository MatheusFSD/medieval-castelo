class_name MuralhaPerfil
extends RefCounted
## O corpo da muralha é um LOFT: a seção padrão (MuralhaObra.perfil) copiada em ESTAÇÕES ao longo de um caminho (reto,
## ou em L com quina em meia-esquadria) e ligada por quadriláteros. Estação = {pos (chão, linha central), lat (vetor
## lateral para fora; (1,0,1) na quina), s (distância desde o início do trecho), m (máscara), dq (deslocamento por
## ponto do perfil), corte (altura máxima: brecha)}.
## CONEXÃO PERFEITA: a máscara m vai a 0 nas extremidades livres, e a deformação (irregularidade) é multiplicada por m,
## então a seção na extremidade é EXATAMENTE o perfil padrão, igual em todos os módulos e seeds.


static func estacao(o: MuralhaObra, pos: Vector3, lat: Vector3, s: float, dist_fim: float) -> Dictionary:
	var m := smoothstep(0.0, 2.2, dist_fim)
	var dq := []
	for j in o.perfil.size():
		dq.append(Vector2.ZERO)
	if m > 0.0 and o.irr > 0.0:
		var a: float = o.ruido.get_noise_2d(pos.x * 0.6, pos.z * 0.6)
		var b: float = o.ruido.get_noise_2d(pos.x * 0.6 + 41.0, pos.z * 0.6 - 17.0)
		var k: float = o.irr * m
		dq[2] = Vector2(-k * 0.07 * b, 0.0)
		dq[1] = dq[2] * 0.5
		dq[3] = Vector2(-k * 0.07 * b, k * 0.05 * b)
		dq[4] = Vector2(k * 0.05 * a, k * 0.05 * b)
		dq[5] = Vector2(k * 0.1 * a, k * 0.04 * a)
		dq[6] = Vector2(k * 0.12 * a, k * 0.04 * a)
		dq[7] = Vector2(k * 0.09 * b, 0.0)
		dq[8] = Vector2(k * 0.05 * b, 0.0)
		dq[9] = dq[8] * 0.5
	return {"pos": pos, "lat": lat, "s": s, "m": m, "dq": dq, "corte": 1e9}


## Trecho reto de `a` até `b` (mesma altura); `fim_a/fim_b`: a ponta é extremidade livre do módulo (máscara 0 ali).
## `brecha` = {c0, c1 (s da zona), centro, largura, alt}: estações mais densas e cortadas (reto_arruinado).
static func reta(o: MuralhaObra, a: Vector3, b: Vector3, lat: Vector3, fim_a: bool, fim_b: bool, brecha := {}) -> Array:
	var comp := a.distance_to(b)
	var dir := (b - a) / comp
	var ss := [0.0, comp]
	var n := maxi(1, roundi(comp / (1.3 - 0.25 * o.cpx)))
	for k in range(1, n):
		ss.append(comp * k / n)
	if not brecha.is_empty():
		var m := roundi((brecha.c1 - brecha.c0) / 0.5)
		for k in range(0, m + 1):
			ss.append(lerpf(brecha.c0, brecha.c1, float(k) / m))
	ss.sort()
	var r := []
	var ult := -1.0
	for s in ss:
		if s - ult < 0.12:
			continue
		ult = s
		var df := INF
		if fim_a:
			df = minf(df, s)
		if fim_b:
			df = minf(df, comp - s)
		var st := estacao(o, a + dir * s, lat, s, df)
		if not brecha.is_empty() and s >= brecha.c0 - 0.01 and s <= brecha.c1 + 0.01:
			var u: float = absf(s - brecha.centro) / (brecha.largura * 0.5)
			var jag: float = (o.tom(Vector3(s * 1.7, 3.0, a.z + a.x)) - 0.5) * 1.0
			st.corte = lerpf(1.3, brecha.alt, pow(clampf(u, 0.0, 1.0), 1.5)) + jag * (1.0 - 0.5 * u)
			if u > 0.97:
				st.corte = 1e9
		r.append(st)
	return r


static func ponto(o: MuralhaObra, st: Dictionary, j: int) -> Vector3:
	var pf: Vector2 = o.perfil[j]
	var dq: Vector2 = st.dq[j]
	var y := pf.y + dq.y
	if j > 0 and j < o.perfil.size() - 1:
		y = minf(y, st.corte)
	return (st.pos as Vector3) + (st.lat as Vector3) * (pf.x + dq.x) + Vector3(0, maxf(y, 0.0), 0)


static func loft(o: MuralhaObra, ests: Array) -> void:
	var base: Color = o.pal.pedra
	for i in ests.size() - 1:
		var s0: Dictionary = ests[i]
		var s1: Dictionary = ests[i + 1]
		for e in o.perfil.size() - 1:
			var pa: Vector2 = o.perfil[e]
			var pb: Vector2 = o.perfil[e + 1]
			var hint: Vector3 = (s0.lat as Vector3) * (-(pb.y - pa.y)) + Vector3.UP * (pb.x - pa.x)
			ConstrucaoUtil.quad(o.pedra, ponto(o, s0, e), ponto(o, s0, e + 1), ponto(o, s1, e + 1), ponto(o, s1, e),
				ConstrucaoUtil.variar(base, o.rc, 0.05), hint)


## Posição lateral q da face externa (lado = 1) ou interna (-1) na altura y, interpolada entre estações (para
## apoiar os blocos em relevo exatamente na parede, mesmo com a irregularidade).
static func q_cara(o: MuralhaObra, ests: Array, s: float, y: float, lado: int) -> float:
	var i := 0
	while i < ests.size() - 2 and ests[i + 1].s < s:
		i += 1
	var s0: Dictionary = ests[i]
	var s1: Dictionary = ests[mini(i + 1, ests.size() - 1)]
	var f := clampf((s - s0.s) / maxf(s1.s - s0.s, 1e-4), 0.0, 1.0)
	var q0 := _q_em(o, s0, y, lado)
	var q1 := _q_em(o, s1, y, lado)
	return lerpf(q0, q1, f)


## Altura de corte (brecha) da muralha em `s`: o menor `corte` das duas estações vizinhas (1e9 = sem corte).
static func corte_em(ests: Array, s: float) -> float:
	var i := 0
	while i < ests.size() - 2 and ests[i + 1].s < s:
		i += 1
	return minf(ests[i].corte, ests[mini(i + 1, ests.size() - 1)].corte)


static func _q_em(o: MuralhaObra, st: Dictionary, y: float, lado: int) -> float:
	var idx: Array = [6, 7, 8, 9, 10] if lado > 0 else [0, 1, 2, 3]
	for k in idx.size() - 1:
		var pa := _pf(o, st, idx[k])
		var pb := _pf(o, st, idx[k + 1])
		if y >= minf(pa.y, pb.y) - 1e-4 and y <= maxf(pa.y, pb.y) + 1e-4 and absf(pa.y - pb.y) > 1e-4:
			return lerpf(pa.x, pb.x, (y - pa.y) / (pb.y - pa.y))
	return (o.t + 0.0) * lado


static func _pf(o: MuralhaObra, st: Dictionary, j: int) -> Vector2:
	var pf: Vector2 = o.perfil[j]
	var dq: Vector2 = st.dq[j]
	var y := pf.y + dq.y
	if j > 0 and j < o.perfil.size() - 1:
		y = minf(y, st.corte)
	return Vector2(pf.x + dq.x, y)


## Pintura por vértice: umidade e musgo na base, manchas de sujeira e escorridos escuros abaixo das ameias.
static func pintar(o: MuralhaObra) -> void:
	var ruido := RuidoProc.fbm(o.p.seed, 805, 0.9, 2)
	var umido: Color = o.pal.umido
	var forca := 0.6 + 0.35 * o.d
	ConstrucaoUtil.repintar([o.pedra], func(pos: Vector3, c: Color) -> Color:
		var manchas := 0.5 + 0.5 * ruido.get_noise_3dv(pos * 0.8)
		var k := 1.0 - (0.10 + 0.20 * o.d) * manchas
		var cor := Color(c.r * k, c.g * k, c.b * k)
		cor = cor.lerp(Color(c.r * umido.r * 2.6, c.g * umido.g * 2.6, c.b * umido.b * 2.6), (1.0 - smoothstep(0.1, 1.5, pos.y)) * forca)
		var topo := smoothstep(o.y_m - 0.3, o.y_p + 0.1, pos.y) * (1.0 - smoothstep(o.y_p + 0.1, o.y_p + 0.5, pos.y))
		var risco := 0.5 + 0.5 * ruido.get_noise_2d(pos.x * 2.1 + pos.z * 2.1, 3.0)
		return cor.darkened(topo * (0.15 + 0.35 * risco) * (0.6 + o.d)))
