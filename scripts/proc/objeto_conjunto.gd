class_name ObjetoConjunto
extends RefCounted
## Conjuntos de partes de um objeto ({superfície: Malha}) e colisores simples: caixa envolvente, assentar no chão,
## transformar todas as partes juntas e os pontos de colisores convexos (caixa/prisma) já na posição certa.


## Caixa envolvente de todas as partes de um dicionário {chave: Malha}.
static func limites(partes: Dictionary) -> AABB:
	var caixa_ := AABB()
	var primeiro := true
	for chave in partes:
		var m: MalhaProc.Malha = partes[chave]
		if m == null or m.v.is_empty():
			continue
		caixa_ = m.aabb() if primeiro else caixa_.merge(m.aabb())
		primeiro = false
	return caixa_


## Desloca todas as partes por `d`.
static func deslocar(partes: Dictionary, d: Vector3) -> void:
	for chave in partes:
		var m: MalhaProc.Malha = partes[chave]
		for k in m.v.size():
			m.v[k] += d


## Assenta o conjunto: a base mais baixa vai para y = -enterro (e centra em x/z se `centrar`; com `so_xz` o y
## não muda). Devolve o deslocamento aplicado (para mover o colisor igual).
static func assentar(partes: Dictionary, enterro := 0.0, centrar := true, so_xz := false) -> Vector3:
	var c := limites(partes)
	var d := Vector3(0, 0.0 if so_xz else -enterro - c.position.y, 0)
	if centrar:
		d.x = -(c.position.x + c.size.x * 0.5)
		d.z = -(c.position.z + c.size.z * 0.5)
	deslocar(partes, d)
	return d


## Aplica uma Transform3D a todas as partes.
static func transformar_partes(partes: Dictionary, xf_: Transform3D) -> void:
	for chave in partes:
		(partes[chave] as MalhaProc.Malha).transformar(xf_)


## Funde todas as partes numa malha só (para colisor/medidas).
static func fundir_partes(partes: Dictionary) -> MalhaProc.Malha:
	return MalhaProc.fundir(partes.values())


# ---------- colisores (pontos já na posição certa: o shape é centrado na origem do asset) ----------

static func pontos_caixa(centro: Vector3, tam: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for sx in [-0.5, 0.5]:
		for sy in [-0.5, 0.5]:
			for sz in [-0.5, 0.5]:
				pts.append(centro + Vector3(sx, sy, sz) * tam)
	return pts


## Prisma de `lados` lados entre `base` e `topo` (pontos: permite inclinar), raio `raio`.
static func pontos_cilindro(base: Vector3, topo: Vector3, raio: float, lados := 8) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for k in lados:
		var ang := TAU * float(k) / float(lados)
		var d := Vector3(cos(ang), 0, sin(ang)) * raio
		pts.append(base + d)
		pts.append(topo + d)
	return pts


static func colisor_de(pts: PackedVector3Array) -> ConvexPolygonShape3D:
	var f := ConvexPolygonShape3D.new()
	f.points = pts
	return f


static func colisor_caixa(centro: Vector3, tam: Vector3) -> ConvexPolygonShape3D:
	return colisor_de(pontos_caixa(centro, tam))


static func colisor_cilindro(base: Vector3, topo: Vector3, raio: float, lados := 8) -> ConvexPolygonShape3D:
	return colisor_de(pontos_cilindro(base, topo, raio, lados))
