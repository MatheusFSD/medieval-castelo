class_name ArvoreEsqueleto
extends RefCounted
## Esqueleto da árvore: ramificação RECURSIVA. Cada galho é uma polilinha curvada por fBm (e por tropismo:
## vivo sobe, morto pende, garra enrola a ponta) cujos filhos nascem de pontos da própria polilinha, girando
## ~137,5° (filotaxia) a cada filho, com abertura, comprimento e raio decrescentes (lei de Leonardo: o raio do
## filho é uma fração do raio do pai ali; filho sempre mais fino que o pai, então a base dele fica DENTRO do pai
## e não há fresta). Depois vêm as raízes (galhos que rastejam e entram no chão), torção, domain warping
## (RuidoProc.deformar) e o ajuste da envergadura.
## Cada galho: {pts, raios, nivel, pai, quebrado, raiz}. O índice 0 é sempre o tronco (ou a primeira haste).

const AUREO := 2.399963           # 137,5° em radianos
const O1 := Vector3(31.4, 17.1, 5.3)
const O2 := Vector3(7.7, 43.2, 23.9)

var q: Dictionary
var rng: RandomNumberGenerator
var ruido: FastNoiseLite
var cfg: Dictionary
var niveis: Array
var prof := 2                     # último nível gerado (complexidade)
var fator_det := 1.0
var az := 0.0                     # azimute acumulado da filotaxia
var az_sesgo := 0.0               # lado onde a copa pesa mais (a seed decide)
var galhos: Array = []


static func gerar(q_: Dictionary) -> Array:
	var e := ArvoreEsqueleto.new()
	e.q = q_
	e.rng = RuidoProc.rng(q_.seed, 1)
	e.ruido = RuidoProc.fbm(q_.seed, 2, 0.7, 3, 0.5)
	e.cfg = ArvoreConfig.de(q_)
	e.niveis = e.cfg.niveis
	e.prof = mini(e.niveis.size() - 1, 2 + int(q_.complexidade))
	e.fator_det = float(q_.detalhes) / 8.0
	e.az = e.rng.randf() * TAU
	e.az_sesgo = e.rng.randf() * TAU
	if q_.tipo != "toco":                       # o toco é só corpo curto (ArvoreToco) + raízes
		e._tronco()
	e._raizes()
	e._deformar()
	return e.galhos


func _tronco() -> void:
	var h: float = q.altura
	var inclina := deg_to_rad(float(q.inclinacao))
	if int(cfg.hastes) > 1:                    # arbusto: várias hastes abrindo em leque desde a base
		for k in int(cfg.hastes):
			var a := az + AUREO * k
			var tilt := rng.randf_range(float(cfg.tilt0), float(cfg.tilt1)) * (0.8 + float(q.irregularidade) * 0.4)
			var dir := Vector3(sin(a) * sin(tilt), cos(tilt), cos(a) * sin(tilt))
			var o := Vector3(sin(a), 0, cos(a)) * 0.04
			_galho(o + Vector3(0, -0.04, 0), dir, h * float(cfg.tronco_frac) * rng.randf_range(0.65, 1.0) / cos(tilt),
				float(q.espessura) * rng.randf_range(0.7, 1.0), 0, -1)
		return
	var dir := Vector3.UP.rotated(Vector3(cos(az_sesgo), 0, -sin(az_sesgo)), inclina)
	_galho(Vector3(0, -0.08, 0), dir, h * float(cfg.tronco_frac) / maxf(cos(inclina), 0.5), float(q.espessura), 0, -1,
		float(q.torcao) * 0.7)


## Um galho e, recursivamente, os filhos. Devolve o índice dele em `galhos`.
func _galho(p0: Vector3, dir: Vector3, comp: float, r0: float, nivel: int, pai: int, helice := 0.0) -> int:
	var L: Dictionary = niveis[nivel]
	var arvore := int(cfg.hastes) == 1
	var base_larga := nivel == 0 and arvore
	var nseg := clampi(roundi(comp / float(L.passo)), 2 if nivel <= 2 else 1, int(L.max_seg))
	var passos := PackedFloat32Array()
	if base_larga:                             # primeiro segmento curto: dá para o pé do tronco alargar de verdade
		var p1 := minf(0.45, comp * 0.12)
		passos.append(p1)
		for s in nseg - 1:
			passos.append((comp - p1) / float(nseg - 1))
	else:
		for s in nseg:
			passos.append(comp / float(nseg))
	var pts := PackedVector3Array([p0])
	var dist := PackedFloat32Array([0.0])
	var d := dir.normalized()
	var eixo := d.cross(Vector3.UP)
	eixo = (eixo if eixo.length() > 0.1 else Vector3.RIGHT).normalized().rotated(d, rng.randf() * TAU)
	var p := p0
	for s in nseg:
		var t := float(s) / float(nseg)
		var r := Vector3(ruido.get_noise_3dv(p), ruido.get_noise_3dv(p + O1), ruido.get_noise_3dv(p + O2))
		var zig: float = float(cfg.get("zig", 0.0)) * (0.0 if base_larga else 1.0)
		var ruim := RuidoProc.direcao_aleatoria(rng) * zig if zig > 0.0 else Vector3.ZERO     # cotovelos: sorteio por segmento
		d = (d + (r * float(L.curv) + Vector3.UP * float(L.trop) * 2.0 + ruim) * passos[s]).normalized()
		if float(L.garra) != 0.0 and t > 0.25:
			d = d.rotated(eixo, float(L.garra) * (0.5 + t))
		if helice != 0.0:
			d = d.rotated(Vector3.UP, helice)
		if nivel == 0 and arvore and d.y < 0.6:      # o tronco não deita
			d.y = 0.6
			d = d.normalized()
		p += d * passos[s]
		var piso := 0.3 if arvore else 0.04
		if (nivel > 0 or not arvore) and p.y < piso:      # galho não entra no chão: pousa nele
			p.y = piso
			d = Vector3(d.x, absf(d.y) * 0.2, d.z).normalized()
		pts.append(p)
		dist.append(dist[s] + passos[s])
	var raios := PackedFloat32Array()
	for j in pts.size():
		var rr := r0 * lerpf(float(L.rfim), 1.0, pow(maxf(1.0 - dist[j] / dist[dist.size() - 1], 0.0), float(L.afila)))
		if base_larga:
			rr *= 1.0 + 0.8 * exp(-maxf(pts[j].y, 0.0) / 0.55)
		raios.append(rr)
	var quebrado := false
	var des: float = q.desgaste
	var p_q := 0.0 if nivel == 0 else des * (0.35 if nivel == 1 else 0.6)
	if nivel == 0 and arvore and des > 0.55:
		p_q = (des - 0.4) * 0.8
	if nseg >= 3 and rng.randf() < p_q:        # galho partido: corta e deixa o toco com tampa
		var kc := rng.randi_range(maxi(2, int(nseg * 0.45)), nseg - 1)
		pts.resize(kc + 1)
		raios.resize(kc + 1)
		dist.resize(kc + 1)
		quebrado = true
	var g := {"pts": pts, "raios": raios, "nivel": nivel, "pai": pai, "quebrado": quebrado, "raiz": false}
	galhos.append(g)
	var idx := galhos.size() - 1
	if nivel + 1 <= prof and float(L.n) > 0.0:
		_filhos(idx, pts, raios, dist, L, nivel, quebrado)
	return idx


func _filhos(idx: int, pts: PackedVector3Array, raios: PackedFloat32Array, dist: PackedFloat32Array,
		L: Dictionary, nivel: int, quebrado: bool) -> void:
	var ultimo := pts.size() - 1
	var jmax := ultimo if quebrado else ultimo - 1
	var jmin := mini(maxi(1, ceili(float(L.ini) * float(ultimo))), jmax)
	if jmax < 1:
		return
	var comp := dist[ultimo]
	var n_f := roundi(float(L.n) * (fator_det if nivel == 0 else pow(fator_det, 0.6)) * rng.randf_range(0.8, 1.25))
	n_f = clampi(n_f, 1, 14)
	var vazio := 0.12 * float(q.irregularidade) + 0.25 * float(q.desgaste)
	if int(L.fork) > 0 and not quebrado and ultimo >= 2:          # bifurcação na ponta: a ponta engrossa e se divide
		var tang := (pts[ultimo] - pts[ultimo - 1]).normalized()
		var ref := Vector3.UP if absf(tang.y) < 0.9 else Vector3.RIGHT
		var u := (ref - tang * ref.dot(tang)).normalized()
		var a0 := az
		for i in int(L.fork):
			var a := a0 + TAU * float(i) / float(L.fork) + rng.randf_range(-0.4, 0.4)
			var ang := float(L.fang) * rng.randf_range(0.8, 1.25)
			var dir_f := (tang * cos(ang) + (u * cos(a) + tang.cross(u) * sin(a)) * sin(ang)).normalized()
			var r_f := maxf(raios[ultimo] * 0.75, 0.012)
			_galho(pts[ultimo], dir_f, comp * rng.randf_range(0.5, 0.85), r_f, nivel + 1, idx)
		az += AUREO
	# galho "forca": o primeiro filho do tronco é um braço horizontal grosso (árvore dos enforcados)
	if nivel == 0 and bool(cfg.forca):
		var jf := clampi(roundi(0.7 * ultimo), 1, jmax)
		var tg := (pts[mini(jf + 1, ultimo)] - pts[jf - 1]).normalized()
		var lado := Vector3(cos(az_sesgo), 0, -sin(az_sesgo))
		_galho(pts[jf], (lado * 0.97 + Vector3(0, 0.18, 0) + tg * 0.1).normalized(), q.altura * 0.62,
			minf(raios[jf] * 0.62, raios[jf] * 0.7), 1, idx)
	for c in n_f:
		var f := (float(c) + rng.randf_range(0.1, 0.9)) / float(n_f)
		var j := clampi(jmin + int(f * float(jmax - jmin + 1)), jmin, jmax)
		az += AUREO + rng.randf_range(-0.35, 0.35)
		if n_f > 2 and rng.randf() < vazio:
			continue
		var tj := dist[j] / maxf(comp, 0.01)
		var tang := (pts[mini(j + 1, ultimo)] - pts[j - 1]).normalized()
		var ref := Vector3.UP if absf(tang.y) < 0.9 else Vector3.RIGHT
		var u := (ref - tang * ref.dot(tang)).normalized()
		var fora := u * cos(az) + tang.cross(u) * sin(az)
		var ang := lerpf(float(L.a1), float(L.a0), tj) * rng.randf_range(0.85, 1.15)
		var dir_f := (tang * cos(ang) + fora * sin(ang)).normalized()
		var c_f := comp * lerpf(float(L.c0), float(L.c1), rng.randf()) * lerpf(1.0, 0.55, tj)
		if nivel == 0:                         # a copa pesa mais de um lado (a seed decide)
			c_f *= 1.0 + 0.4 * float(q.irregularidade) * cos(az - az_sesgo)
		var r_f := minf(raios[j] * float(L.rf) * rng.randf_range(0.9, 1.08), raios[j] * 0.78)
		if r_f < 0.02 or c_f < 0.2:
			continue
		_galho(pts[j], dir_f, c_f, r_f, nivel + 1, idx)


## Raízes: galhos que saem do pé do tronco, rastejam rente ao chão (domain warping) e mergulham: a ponta
## fica sempre abaixo de y = 0.
func _raizes() -> void:
	if int(cfg.hastes) > 1:
		return
	var n := roundi(float(q.raizes) * 5.0)
	if n <= 0:
		return
	var r0: float = q.espessura
	var tronco_r := r0 * 1.8
	var a0 := rng.randf() * TAU
	var rz := RuidoProc.fbm(q.seed, 3, 0.9, 2, 0.5)
	for k in n:
		var phi := a0 + TAU * (float(k) + rng.randf_range(-0.25, 0.25)) / float(n)
		var largo := r0 * rng.randf_range(2.8, 4.8) * (0.7 + float(q.raizes) * 0.7) * float(cfg.get("raiz_escala", 1.0))
		var rr := r0 * rng.randf_range(0.42, 0.6) * float(cfg.get("raiz_grossura", 1.0))
		var arco := r0 * float(q.torcao) * rng.randf_range(0.5, 1.4)      # raiz que se arqueia fora do chão
		var pts := PackedVector3Array()
		var raios := PackedFloat32Array()
		var nseg := 4
		for s in nseg + 1:
			var f := float(s) / float(nseg)
			var rs := rr * pow(1.0 - f, 0.9)
			var y := lerpf(r0 * 0.9, rs * 0.35, smoothstep(0.0, 0.5, f)) + arco * sin(PI * f)
			y -= smoothstep(0.55, 1.0, f) * (rs * 3.2 + 0.1)
			var dist := tronco_r * 0.35 + largo * f
			var pt := Vector3(cos(phi) * dist, y, sin(phi) * dist)
			if s > 0:
				var w := RuidoProc.deformar(rz, pt, 0.28 * largo * f)
				pt = Vector3(w.x, pt.y + (w.y - pt.y) * 0.3, w.z)
			pts.append(pt)
			raios.append(rs)
		pts[nseg] = Vector3(pts[nseg].x, minf(pts[nseg].y, -rr * 0.6 - 0.05), pts[nseg].z)
		galhos.append({"pts": pts, "raios": raios, "nivel": 1, "pai": 0, "quebrado": false, "raiz": true})


## Torção em hélice, domain warping do esqueleto (retorcida) e ajuste de largura/profundidade da copa.
## Só mexe nos galhos aéreos; como cada ponto é deslocado por uma função da própria posição, o filho continua
## colado no pai.
func _deformar() -> void:
	var h: float = q.altura
	var torcao: float = q.torcao
	var rw := RuidoProc.fbm(q.seed, 4, 0.42, 2, 0.5)
	var amp := (1.1 * torcao + 0.25 * float(q.irregularidade)) * (h / 6.0)
	# largura/profundidade pedidas: mede a envergadura dos galhos acima de 30 % da altura e escala x/z
	var x0 := 0.0
	var x1 := 0.0
	var z0 := 0.0
	var z1 := 0.0
	for g in galhos:
		if g.raiz:
			continue
		for p in (g.pts as PackedVector3Array):
			if p.y > h * 0.3:
				x0 = minf(x0, p.x)
				x1 = maxf(x1, p.x)
				z0 = minf(z0, p.z)
				z1 = maxf(z1, p.z)
	var sx := clampf(float(q.largura) / maxf(x1 - x0, 0.5), 0.7, 1.45)
	var sz := clampf(float(q.profundidade) / maxf(z1 - z0, 0.5), 0.7, 1.45)
	for g in galhos:
		if g.raiz:
			continue
		var pts: PackedVector3Array = g.pts
		for k in pts.size():
			var p := pts[k]
			var peso := smoothstep(0.0, h * 0.55, p.y)
			if amp > 0.01:
				p = p.lerp(RuidoProc.deformar(rw, p, amp), peso)
			p.x *= lerpf(1.0, sx, smoothstep(h * 0.15, h * 0.6, p.y))
			p.z *= lerpf(1.0, sz, smoothstep(h * 0.15, h * 0.6, p.y))
			pts[k] = p
		g.pts = pts
