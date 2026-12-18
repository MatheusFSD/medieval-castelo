class_name TexturaSujeira
extends RefCounted
## O que faz a parede parecer habitada por coisa ruim: musgo, umidade escorrida, fuligem e sangue.
## Entra DEPOIS do padrão de pedra (TexturaProc.gerar), na mesma imagem.
##
## Convenção: na PAREDE, v = 0 da imagem cai no PÉ e v = 1 no alto. Isso é a projeção triplanar do
## Godot, que usa o Y do mundo (cresce para cima) como coordenada vertical da textura — o contrário
## do eixo da imagem. Por isso o degradê usa `vi = 1 - v`: musgo e umidade sobem do chão. Por isso a umidade e o musgo crescem com v
## (sobem do chão) e a fuligem desce do teto. Com projeção triplanar no espaço do mundo isso vale
## para qualquer parede, sem UV na malha.
##
## Tudo determinístico pela semente, e as máscaras vêm de ruído ladrilhável: a emenda não aparece.

## Aplica os acabamentos pedidos em `p`:
##   musgo, umidade, fuligem (0..1 = quanto)   sangue (0..1 = quantidade de respingos)
##   gradiente: true numa PAREDE (a umidade sobe do pé, a fuligem desce do teto); false num CHÃO,
##   onde esse degradê vertical viraria uma faixa visível a cada ladrilho.
##   cor_musgo, cor_umido, cor_sangue, seed
static func aplicar(img: Image, p: Dictionary) -> void:
	var tam := img.get_width()
	var s: int = p.get("seed", 1)
	var musgo: float = p.get("musgo", 0.0)
	var umidade: float = p.get("umidade", 0.0)
	var fuligem: float = p.get("fuligem", 0.0)
	var sangue: float = p.get("sangue", 0.0)
	var cor_musgo: Color = p.get("cor_musgo", Color(0.20, 0.26, 0.13))
	var cor_umido: Color = p.get("cor_umido", Color(0.16, 0.17, 0.16))
	var cor_fuligem: Color = p.get("cor_fuligem", Color(0.10, 0.09, 0.08))
	var gradiente: bool = p.get("gradiente", true)

	var m_musgo := TexturaProc.ruido(s + 101, 0.02, 3, tam)
	var m_escorre := TexturaProc.ruido(s + 137, 0.055, 2, tam)   # faixas verticais: a água desce
	var m_fino := TexturaProc.ruido(s + 163, 0.09, 3, tam)

	for y in tam:
		# vi = 0 no alto da parede, 1 rente ao chão (ver a convenção no topo do arquivo)
		var v := 1.0 - float(y) / tam
		for x in tam:
			var c := img.get_pixel(x, y)
			# Umidade: escorre de cima para baixo, encharca o pé da parede
			if umidade > 0.0:
				var faixa: float = TexturaProc.em(m_escorre, x, y / 6, tam) if gradiente else TexturaProc.em(m_escorre, x, y, tam)
				var sobe := smoothstep(0.35, 1.0, v) if gradiente else 0.55
				var g := sobe * umidade * (0.45 + 0.55 * faixa)
				c = c.lerp(cor_umido, clampf(g, 0.0, 0.85))
			# Musgo: só onde a parede fica úmida, em manchas, mais forte rente ao chão
			if musgo > 0.0:
				var perto_do_chao := smoothstep(0.15, 1.0, v) if gradiente else 0.55
				var mm := TexturaProc.em(m_musgo, x, y, tam) * (0.45 + 0.85 * perto_do_chao)
				var g2 := smoothstep(0.34, 0.68, mm) * musgo
				c = c.lerp(cor_musgo * (0.7 + 0.6 * TexturaProc.em(m_fino, x, y, tam)), clampf(g2, 0.0, 0.9))
			# Fuligem: desce do teto (tocha, fogo), o contrário da umidade
			if fuligem > 0.0:
				var desce := smoothstep(0.55, 0.0, v) if gradiente else 0.45
				var f := desce * fuligem * (0.4 + 0.6 * TexturaProc.em(m_fino, x, y / 3, tam))
				c = c.lerp(cor_fuligem, clampf(f, 0.0, 0.9))
			img.set_pixel(x, y, c)
	if sangue > 0.0:
		_sangue(img, s, sangue, p.get("cor_sangue", Color(0.17, 0.035, 0.03)))


## Respingos de sangue velho: uma mancha de contorno irregular e os escorridos que ela deixou ao
## secar descendo. Quantidade e tamanho saem da semente, então duas paredes nunca ficam iguais.
static func _sangue(img: Image, s: int, quanto: float, cor: Color) -> void:
	var tam := img.get_width()
	var ruido_borda := TexturaProc.ruido(s + 211, 0.08, 2, tam)
	var quantos := int(round(lerpf(1.0, 9.0, clampf(quanto, 0.0, 1.0))))
	for k in quantos:
		var cx := TexturaProc.dado(k, 1, s) * tam
		var cy := TexturaProc.dado(k, 2, s) * tam
		var raio := lerpf(0.05, 0.17, TexturaProc.dado(k, 3, s)) * tam * (0.6 + 0.6 * quanto)
		var forca := 0.55 + 0.45 * TexturaProc.dado(k, 4, s)
		# A mancha
		var r_int := int(ceil(raio)) + 2
		for dy in range(-r_int, r_int + 1):
			for dx in range(-r_int, r_int + 1):
				var x := posmod(int(cx) + dx, tam)
				var y := posmod(int(cy) + dy, tam)
				var d := Vector2(dx, dy).length()
				# Contorno irregular: o raio varia com o ruído, nada de círculo perfeito
				var rr := raio * (0.55 + 0.75 * TexturaProc.em(ruido_borda, x, y, tam))
				if d > rr:
					continue
				var a := forca * (1.0 - smoothstep(rr * 0.55, rr, d))
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(cor, clampf(a, 0.0, 1.0)))
		# Os escorridos: duas ou três linhas finas descendo da mancha
		for g in 3:
			if TexturaProc.dado(k, 10 + g, s) > 0.55:
				continue
			var gx := posmod(int(cx + (TexturaProc.dado(k, 20 + g, s) - 0.5) * raio * 1.4), tam)
			var comp := int(raio * lerpf(1.2, 4.0, TexturaProc.dado(k, 30 + g, s)))
			var larg := maxi(1, int(raio * 0.1))
			for t in comp:
				var y := posmod(int(cy) + int(raio * 0.5) + t, tam)
				var a := forca * 0.8 * (1.0 - float(t) / comp)
				for w in range(-larg, larg + 1):
					var x := posmod(gx + w, tam)
					var af := a * (1.0 - absf(float(w)) / (larg + 1))
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(cor, clampf(af, 0.0, 1.0)))


## Um DECALQUE solto (RGBA, fundo transparente): a mancha que se espalha pelo chão ou escorre pela
## parede. Vai em quadrados avulsos, não na textura ladrilhada — sangue no padrão que se repete a
## cada 2 m vira papel de parede, e é exatamente o que não se quer numa sala de tortura.
## Uma mancha solta, para ir em quadrado avulso no chão ou na parede. `tipo`:
##   poca       respingo: mancha irregular com pingos soltos em volta
##   arrasto    o que fica quando se arrasta um corpo: faixa comprida, pesada no começo, riscada
##              em vários sulcos paralelos que afinam até sumir
##   escorrido  o que desce pela parede: uma mancha em cima e fios correndo para baixo, cada um
##              com o seu alcance, terminando em gota
## Sangue seco é QUASE PRETO AMARRONZADO, não vermelho: a cor vem de fora, em `cor`.
static func decalque(p: Dictionary) -> Image:
	var tam: int = p.get("tam", 128)
	var s: int = p.get("seed", 1)
	var cor: Color = p.get("cor", Color(0.135, 0.068, 0.052))
	var tipo: String = p.get("tipo", "poca")
	var borda := TexturaProc.ruido(s + 307, 0.045, 3, tam)
	var fino := TexturaProc.ruido(s + 311, 0.12, 2, tam)
	var img := Image.create_empty(tam, tam, false, Image.FORMAT_RGBA8)
	# Os sulcos do arrasto / os fios do escorrido: posição, largura e alcance de cada um
	var fios := []
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	for _i in 7:
		fios.append({"c": rng.randf_range(0.18, 0.82), "l": rng.randf_range(0.012, 0.055),
			"alc": rng.randf_range(0.35, 1.0), "atraso": rng.randf_range(0.0, 0.22)})
	for y in tam:
		for x in tam:
			var u := float(x) / tam
			var v := float(y) / tam
			var g := TexturaProc.em(fino, x, y, tam)
			var a := 0.0
			match tipo:
				"arrasto":
					# Ao longo de u: pesado no começo, some no fim
					var corpo := (1.0 - smoothstep(0.02, 0.26, u)) * 						(1.0 - smoothstep(0.30, 0.42, absf(v - 0.5) * 2.0))
					a = corpo * (0.75 + 0.45 * g)
					for f in fios:
						var t: float = (u - float(f.atraso)) / maxf(float(f.alc), 0.05)
						if t < 0.0 or t > 1.0:
							continue
						var onda: float = (TexturaProc.em(borda, x, y, tam) - 0.5) * 0.06
						var larg: float = float(f.l) * (1.0 - 0.55 * t)
						var risco := 1.0 - smoothstep(larg * 0.45, larg, absf(v - float(f.c) - onda))
						a = maxf(a, risco * (1.0 - smoothstep(0.35, 1.0, t)) * (0.6 + 0.5 * g))
				"escorrido":
					# A mancha de onde tudo sai fica no ALTO da imagem (v pequeno)
					var fonte := (1.0 - smoothstep(0.03, 0.17, v)) * 						(1.0 - smoothstep(0.26, 0.46, absf(u - 0.5) * 2.0))
					a = fonte * (0.8 + 0.4 * g)
					for f in fios:
						var t: float = (v - float(f.atraso)) / maxf(float(f.alc), 0.05)
						if t < 0.0 or t > 1.0:
							continue
						var onda: float = (TexturaProc.em(borda, x, y, tam) - 0.5) * 0.05
						var larg: float = float(f.l) * (1.0 - 0.35 * t)
						var fio := 1.0 - smoothstep(larg * 0.45, larg, absf(u - float(f.c) - onda))
						# A ponta do fio engrossa: é a gota que fica pendurada
						var gota := 1.0 - smoothstep(0.0, 0.10, absf(t - 0.92))
						var grosso: float = larg * (1.0 + 1.6 * gota)
						fio = maxf(fio, 1.0 - smoothstep(grosso * 0.45, grosso, absf(u - float(f.c) - onda)))
						a = maxf(a, fio * (1.0 - smoothstep(0.80, 1.0, t)) * (0.6 + 0.5 * g))
				_:
					var d := Vector2(x, y) - Vector2(tam, tam) * 0.5
					var dist := d.length()
					var raio := tam * 0.33
					var rr := raio * (0.45 + 1.0 * TexturaProc.em(borda, x, y, tam))
					a = (1.0 - smoothstep(rr * 0.35, rr, dist)) * (0.7 + 0.5 * g)
					# Respingos soltos em volta da mancha
					if a < 0.05 and dist < raio * 2.0 and g > 0.82:
						a = 0.55 * (1.0 - dist / (raio * 2.0))
			img.set_pixel(x, y, Color(cor.r, cor.g, cor.b, clampf(a, 0.0, 1.0)))
	return img
