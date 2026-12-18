# Cinza e Aço

Jogo medieval com câmera isométrica, feito no **Godot 4.7** com combate de espada e escudo e um shader de tilt-shift. A história está em [docs/historia.md](docs/historia.md).

> **A cidadela** (a planta nova: três cinturões de muralha e um subterrâneo, 140 m de subida, 8 atalhos e 8
> mirantes; como refazê-la e como voltar ao castelo antigo) está em [docs/cidadela.md](docs/cidadela.md).
> **O castelo** (texturas geradas por fórmula, terreno de fora, ambientação com assets e o que está
> quebrado nele) tem documento próprio: [docs/castelo.md](docs/castelo.md).
> **A arquitetura nova do castelo** (abóbadas, portais, torres e materiais PBR gerados no Blender,
> e como refazê-la ou desligá-la) está em [docs/arquitetura.md](docs/arquitetura.md).

## Executar

Abra **Jogar.cmd**, ou importe **project.godot** no Godot 4.7 e pressione **F5**.

## Controles

| Entrada | Ação |
| --- | --- |
| WASD / setas | Andar para qualquer lado (os eixos seguem a tela: W sobe, S desce, A esquerda, D direita), sem mudar para onde ele olha |
| Shift | Correr, em qualquer direção (gasta resistência; se zerar, só anda até recuperar `FOLEGO_VOLTA`) |
| Mouse | Ele encara sempre o cursor, como em Hotline Miami: golpes, bloqueio e empurrão saem para lá, e a câmera se adianta um pouco nessa direção (`CAMERA_ADIANTA`) |
| Roda do mouse | Aproximar ou afastar o zoom (de perto, o personagem ocupa quase a tela toda; limites em `ZOOM_MIN` e `ZOOM_MAX`, `scripts/player.gd`) |
| Clique esquerdo | Golpe de espada (combo de três golpes) |
| Q | Golpe pesado (gasta mais resistência, causa mais dano) |
| Segurar botão direito | Erguer o escudo e bloquear |
| E | Empurrão de escudo (atordoa quem estiver à frente) |
| Espaço | Rolar (invulnerável no começo) |
| F | Comer uma ração (só com `FOME_ATIVA`) |
| Enter | Avançar textos / começar / recomeçar |
| Esc | Pausa |

**No castelo, em terceira pessoa** (`TERCEIRA_PESSOA` em `scripts/castelo.gd`): o mouse gira a câmera atrás do ombro (clique para prendê-lo na janela; Esc solta), WASD anda relativo à câmera, Aldric encara para onde a câmera olha e a roda aproxima ou afasta (`TP_*` no topo de `scripts/player.gd`). Com `TERCEIRA_PESSOA = false` volta a câmera isométrica e a tabela acima vale como sempre.

## Mecânicas

- **Espada e escudo.** Bloquear só funciona de frente. Com o escudo erguido, as pernas andam na direção do movimento e o tronco continua na mira: passo lateral para os lados (`Guarda_Esq`, `Guarda_Dir`), passo comum para a frente e de ré (`Guarda_Frente`), e nas diagonais a cintura gira e a coluna contra-gira (`_animar_passo_guarda` em `scripts/player.gd`). Segurar um golpe dá um tranco no escudo (`Guarda_Impacto`). O escudo absorve a maior parte do dano, mas cada golpe bloqueado gasta resistência. Resistência zerada quebra a guarda e atordoa Aldric.
- **Fome (DESLIGADA).** O sistema existe inteiro mas está dormente em `FOME_ATIVA = false` (topo de `scripts/game.gd`). Ligar devolve a barra na tela, a queda com o tempo, o dano com a fome em zero, as rações pela praça e a tecla F.
- **Morte e desmembramento.** O faminto morto vira corpo mole: a física o derruba no rumo do golpe, com mais força no golpe pesado (`IMPULSO_*` em `scripts/enemy.gd`). Ao morrer, pode perder a cabeça ou um braço, e o golpe pesado pode cortá-lo ao meio: a parte de cima voa e as pernas ficam em pé um instante antes de cair (só aí se usa a animação Death01). Uma poça se abre sob o corpo. Os pedaços quicam, deitam no chão e ficam lá, com jatos e manchas de sangue. As chances estão em `GORE_PESADO` e `GORE_COMUM` (`scripts/enemy.gd`).
- **Game feel.** Golpes que acertam causam pausa breve no tempo (hitstop), tremor de câmera, gotas de sangue e sons de impacto diferentes para carne e metal. Além disso, em cada acerto:
  - **O faminto não cai.** Ele PARA no lugar por ~0,1 s (0,16 s no pesado) com a animação congelada, pisca todo em branco e só então é empurrado um pouco para trás (~0,45 m, ~0,9 m no pesado) com uma reação curta (`Hit_Chest` / `Hit_Head`). A parada conta em tempo real, então se soma ao hitstop. Constantes `CONGELA_*`, `EMPURRAO_*` e `ATRITO_EMPURRAO` em `scripts/enemy.gd`. O branco é a emissão do material (ligada, preta, desde o início, para o primeiro flash não recompilar o shader).
  - **Número de dano** sobre a cabeça dele: surge com um "pop" de escala, salta e quica como uma bola e some. Cinza e pequeno no empurrão de escudo, creme no golpe comum, âmbar e maior no pesado, vermelho no golpe que derruba (`scripts/hud.gd`).
  - **Zoom e tremor.** A câmera dá um soco de aproximação (3,5 % no comum, 6 % no pesado, mais nos abates) que volta sozinho, e a tela treme. Tudo se ajusta em `scripts/game.gd`: `ZOOM_*`, `ZOOM_VOLTA` e `TREMOR_ESCALA` (metros de deslocamento da câmera por ponto de tremor).
- **Corpos sólidos.** Jogador e famintos colidem entre si (ninguém entra em ninguém); os famintos param a 1,35 m do alvo. Corpos mortos não bloqueiam o caminho.
- **Famintos.** Percebem o jogador quando o veem de perto (parede tapa a visão), vão até onde o viram por último, avisam antes de atacar (o braço sobe; dá para aproveitar com o escudo ou com o rolamento) e tombam com dois ou três golpes. No castelo estão na barbacã, no pátio de entrada e na vila (`scripts/famintos_castelo.gd`).
- **Camponês recolorível (linhagem).** O herói é um camponês medieval e cada um sai com pele, cabelo, corte, barba e roupas sorteados (`Aparencia.sortear()`); quando ele morre, o parente que assume "puxa a família" com `Aparencia.herdar(anterior)`: pele e cor de cabelo iguais ou um tom ao lado, roupa, barba e corte novos. São 10 cortes em 3D, com os pesos do sorteio em `CORTES` (`scripts/cabelo.gd`; ponha 0 para tirar um). Paletas (corantes da época: linho cru, garança, ísatis, gualda, nogueira) e chances (`ESTILOS_BARBA`: sem barba, bigode, cavanhaque ou cheia; `CHANCE_GRISALHO`, `CHANCE_FAIXAS_DA_CALCA`, `CHANCE_MESMA_PELE`, `CHANCE_MESMO_CABELO`) ficam no topo de `scripts/aparencia.gd`. Para um herdeiro, preencha `jogador.aparencia` antes de pôr o jogador na cena; vazio, ele sorteia.
- **Armadura (peças achadas).** O camponês entra sem armadura e veste o que encontra: cada peça caída no chão (`PecaArmadura`) gira, pulsa um brilho e mostra o nome; encostar nela veste (`jogador.vestir(item)`), e uma peça que ele já usa fica no chão. São 6 itens, de cima para baixo: elmo, peitoral, ombreiras (com os braçais do braço), braçadeiras (antebraço), coxotes e grevas (com as joelheiras). Cada um segura uma fração do dano, e as frações somam até `DEFESA_MAX` (`ITENS` e `DEFESA_MAX` no topo de `scripts/armadura.gd`; a armadura completa segura 50 %). **Teste:** a armadura completa está espalhada na ponte do castelo, na frente de onde o jogador nasce (`ARMADURA_DE_TESTE` e `ARMADURA_NA_PONTE` em `scripts/castelo.gd`).

## Estrutura

- `scripts/game.gd` — autoload: controles, fome, hitstop, tremor, zoom de impacto, sinal `dano_causado` e sangue. Os números de combate e de game juice ficam no topo.
- `scripts/castelo.gd` — cena principal (`scenes/castelo.tscn`): monta o castelo, o terreno, o cenário, o jogador e a luz de cada setor.
- `scripts/main.gd` — a praça antiga (`scenes/main.tscn`), hoje só usada pelos testes: fluxo (título, praça, pausa, morte, portão, fim), ambiente e luzes.
- `scripts/player.gd` — Aldric: movimento, câmera, combo, bloqueio, empurrão, rolamento, vida e resistência.
- `scripts/corpo_heroi.gd` — o corpo do herói: modelo, esqueleto Mixamo e clipes. Todo nome de osso do herói mora aqui. Crie o modelo sempre por `CorpoHeroi.criar()` (o GLB vem sem `AnimationPlayer`).
- `scripts/cabelo.gd` + `shaders/cabelo.gdshader` — os cortes de cabelo: uma malha pendurada no osso da cabeça, com a cor da família. Careca e raspado não têm malha, só o couro cabeludo pintado pelo shader do corpo. Item de armadura com `cobre_cabelo` (o elmo) esconde a malha enquanto vestido.
- `scripts/aparencia.gd` + `shaders/personagem.gdshader` — aparência sorteada do camponês. A textura do herói não tem cor: `assets/characters/personagem_detalhe.png` (256 px, cinza; só luz e sombra: dobras, costuras, trama, rosto, fios de cabelo; 0,5 = neutro) e `personagem_regioes.png` (canal R = índice × 16: 0 pele, 1 cabelo e sobrancelhas, 2 camisa, 3 calça, 4 cinto, 5 sapato, 6 faixas da canela, 7 fivela, 8 barba do maxilar, 9 queixo/cavanhaque, 10 bigode). O shader pinta cada região com a cor sorteada (`cor * detalhe * 2`); um estilo de barba pinta as suas partes com a cor do cabelo e deixa as outras cor de pele (`PARTES_DO_ESTILO`). O rosto é pixel art pintada à mão (olhos, nariz, boca, vincos), com os tons pensados na tela (o shader multiplica em espaço linear, então "60 % do brilho" vira detalhe 0,5 × 0,6^2,2). O detalhe é lido com filtro *nearest* (pixels nítidos de perto, com mipmap de longe). O mapa de regiões é importado sem compressão e sem mipmap (um índice misturado inventaria uma região). Em volta do pescoço e nos ombros quem separa pele de camisa é a distância ao anel do pescoço no corpo em repouso, que o GLB traz em `UV2` e `CUSTOM0`: por isso `hero.glb` é importado com `force_disable_compression`.
- `scripts/armadura.gd` + `scripts/peca_armadura.gd` + `shaders/armadura.gdshader` — sistema de armadura. `assets/armor/armadura.glb` tem o esqueleto do herói e uma malha por placa (14 placas, 2.644 triângulos ao todo); vestir é pendurar as malhas do item no `Skeleton3D` do personagem (a pele liga os ossos pelo nome). Braços, pernas, elmo e ombreiras são placas rígidas, cada uma presa a um osso; o peitoral usa os pesos do tronco e dobra e torce junto com a coluna (inclusive na torção da cintura do andar com escudo). A textura segue o esquema do camponês: `armadura_detalhe.png` (cinza: martelado, rolo das bordas, rebites, lâminas, correias, riscos) e `armadura_regioes.png` (0 placa, 1 rebite/fivela, 2 couro, 3 forro acolchoado da borda), então um conjunto novo (ferro velho, bronze, enferrujado) é só outro jogo de cores em `ESTILOS`. As placas são cascas abertas e o shader desenha os dois lados (o de dentro mais escuro).
- `tools/armadura/` — gerador da armadura (Blender + numpy). `exportar_poses.gd` (Godot) grava os ossos em todas as poses dos clipes do jogo (562, com a torção da cintura); `amostrar_poses.py` deforma o corpo nelas; `construir_blend.py` ajusta cada placa para envolver o corpo em todas elas, gera malha, UV, textura e exporta para `assets/armor/`. O ajuste mede quanto o corpo atravessa cada placa: nas poses em que o personagem passa mais tempo (parado, andando, correndo, guarda) a folga é garantida; nas extremas e rápidas (rolar, morrer, levantar do chão, ser derrubado) o corpo pode encostar até 2 cm (`TOL_EXTREMO` em `geo.py`). Onde mexer: `pecas.py` (onde cada placa começa e acaba, folgas), `pintar.py` (rebites, correias, lâminas), `malha.py` (perfil do friso). Instruções no topo de cada script; `_cache/` guarda as poses e um `armadura.blend` para conferir no Blender.
- `scripts/enemy.gd` — famintos: patrulha com pausas, visão por raio, perseguição, aviso e golpe, atordoamento e morte. Usam o corpo do herói com a pintura de `Aparencia.sortear_faminto`. Dormem fora da tela (ver `atividade.gd`).
- `scripts/famintos_castelo.gd` — onde cada faminto do castelo espera, sala por sala. Para povoar outra, acrescente a lista dela.
- `scripts/atividade.gd` — desliga por inteiro (física, IA, animação, som e desenho) os famintos fora da tela e os acorda 3 m antes de aparecerem. Quem persegue continua até 14 m além da borda, sem animar os ossos; depois esquece e dorme.
- `scripts/level_builder.gd` — constrói a praça de Vaelmoor em código (muralhas, casas, torre, poço, barris, braseiros, portão). As peças estáticas são agrupadas por `LevelBuilder.Grupo`: uma casa (5 peças) vira UMA malha com 3 superfícies (granito, madeira, telha), as 36 ameias viram 2 malhas; a cor de cada peça vai nos vértices. As colisões continuam uma por peça. Cada colisão guarda o meta `visual` com a malha dela, que é o que o esmaecimento de oclusores esmaece.
- `scripts/terreno.gd` — chão com Perlin noise: três máscaras (grama, lama e relevo). A lama é o fundo de buracos escavados pela própria máscara da lama; colinas leves fora deles; plano junto a muros e construções; colisão = a malha. O chão é uma malha por bloco de 25 m (4 × 4) e a grama um `MultiMesh` por bloco de 16 m, para o motor descartar o que está fora da tela; quanto mais longe do jogador, menos tufos (`GRAMA_PERTO`, `GRAMA_MEDIO`, `atualizar_lod`). Coberturas por percentil (`COBERTURA_*`); relevo em `AMPLITUDE_RELEVO`, `PROFUNDIDADE_BURACO`, `FAIXA_PAREDE`. Shaders: `shaders/terreno.gdshader` e `shaders/grama.gdshader`.
- `scripts/body_parts.gd` — divide a malha do personagem por região (cabeça, braços, pernas, tronco) para o desmembramento; portado de `hard boyled`. Um faminto vivo é UMA malha com pele; a divisão em 7 regiões só acontece quando o primeiro membro é arrancado (`activate`), e `warm_up` a adianta durante o título.
- `scripts/gore.gd` — física dos pedaços arrancados, jatos, gotas, manchas e poças de sangue (trazido do "fall guys round 6"). Gotas e manchas são MultiMeshes (uma chamada de desenho cada, não importa quantas); a forma e a cor vêm de `shaders/gota_sangue.gdshader` e `shaders/mancha_sangue.gdshader`. Cada gota lança um raio só, ao nascer, para saber onde está a parede.
- `scripts/ragdoll.gd` — o corpo mole na morte (trazido do "fall guys round 6"): 11 corpos e juntas, no máximo 8 mortos com física ao mesmo tempo; depois de 5 s o corpo vira estátua. Usa a física Jolt (`project.godot`).
- `scripts/pausa.gd` — único nó do mundo que roda durante a pausa (detecta o Esc). O resto da cena fica pausável.
- `scripts/terreno_assado.gd` — recurso com o terreno pré-calculado (lido pelo jogo; gerado por `tools/assar_terreno.gd`).
- `scripts/hud.gd` — HUD (barras de vida e stamina, na praça e no castelo), números de dano sobre a cabeça dos famintos, caixa de texto com efeito de máquina de escrever e telas de título, morte e fim.
- Câmera isométrica em `scripts/player.gd`: ortográfica, giro de 45° e inclinação de 35,264° (`CAMERA_YAW`, `CAMERA_INCLINACAO`, `CAMERA_TAMANHO`). Paredes e casas que ficam entre a câmera e o personagem esmaecem.
- `shaders/tilt_shift.gdshader` — tilt-shift em tela cheia, com saturação de miniatura, tonalidade dividida, grão e vinheta leve.
- `tools/armas/modelar_armas.py` — modela a espada e o escudo de cavaleiro no Blender (784 e 990 triângulos), assa as texturas (cor, relevo, aspereza/metal) e exporta `assets/weapons/espada.glb` e `escudo.glb`. Cores do brasão, do aço e do couro ficam no topo. Rodar: `blender -b --factory-startup --python tools/armas/modelar_armas.py` (uns 3 min). A cena fica em `tools/armas/espada_escudo.blend`. Depois, rode o Godot com `--import`. O script das armas anteriores (escudo redondo) está em `tools/armas/antes/`.
- `tools/extract_clips.gd` — gera `assets/animations/combate_clips.res` a partir das bibliotecas UAL1 e UAL2.
- `tools/importar_mixamo.gd` — gera `assets/animations/espada_escudo.res`, as animações de espada e escudo do herói, a partir dos FBX do Mixamo em `tools/mixamo_espada_escudo/`. A tabela `CLIPES` diz que FBX vira que clipe, com recorte e ritmo; `MISTURAS` junta pernas de um com tronco de outro. O passo que cada golpe ou queda dá vira o metadado `avanco`, e o player anda o corpo por ele, com colisão. Para trocar um golpe, mude a tabela, rode a ferramenta e acerte a janela de acerto em `COMBO`/`PESADO` (`scripts/player.gd`).
- `tools/converter_clipes.gd` (com `tools/redirecionar.gd`) — passa esses clipes para o esqueleto Mixamo do herói (`combate_clips_mixamo.res`) e imprime as empunhaduras da espada e do escudo. Também gera `faminto_clips_mixamo.res`, com os clipes dos famintos. Rode de novo se `combate_clips.res` mudar.
- `tools/medir_web.js` e `tools/captura_web.js` — exportam e medem a versão web e salvam capturas dela (ver "Navegador").

## Origem dos recursos

- **Animações do herói:** pacote "Sword And Shield" do Mixamo (Adobe), 43 FBX em `tools/mixamo_espada_escudo/`: parado (com três variações), corrida, guarda, passos laterais, combo, golpe pesado, trancos e três mortes. O pacote não tem caminhada, rolamento nem empurrão de escudo: esses vêm da biblioteca abaixo.
- **Animações (famintos, e o que falta ao herói):** Universal Animation Library 1 e 2 (Quaternius, CC0), arquivos sem root motion, em `assets/animations/source/`. Clipes de espada (`Sword_Regular_A/B/C`, `Sword_Heavy_Combo`), escudo (`Idle_Shield_Loop`, `Shield_OneShot`, `Shield_Dash`), reações e morte.
- **Personagens:** `hero.glb` serve ao camponês e aos famintos. `enemy_a` e `enemy_b` (modelos antigos, de `Documents\hard boyled`) não são mais usados e ficam fora do export web.
- **Herói (camponês):** corpo (`hero.glb`) e cortes de cabelo (`cabelos.glb`) de `Documents\fall guys round 6`: o Character_01 no esqueleto Mixamo, 1.426 triângulos, mãos com dedos. A UV dele foi projetada do herói anterior daqui, então os mapas da roupa de camponês servem sem mudança. O herói anterior (esqueleto RioRig) está em `tools/heroi/hero_riorig.glb`, e os scripts e a armadura de antes da troca em `tools/heroi/antes_mixamo/`.
- **Armadura:** gerada por script (`tools/armadura/`) a partir do corpo do herói e das animações do jogo; textura pintada por código em pixel art.
- **Espada e escudo:** modelados por script no Blender, sem textura externa. Espada de cavaleiro (lâmina com canal, guarda curva, cabo enrolado em couro, pomo em roda com latão) e escudo heater de tábuas, com aro de aço, brasão pintado e gasto, e correias atrás.
- **Áudio:** efeitos de impacto, passos, golpes e morte da biblioteca de sons do projeto `hard boyled`.
- **Fontes:** Bungee (títulos) e VT323 (texto), ambas sob licença OFL.
- **Texturas:** pedra, madeira, telha e cimento da pasta `assets/environment`, usadas como pedra e madeira medievais.

## Validação

Execute com o Godot 4.7 em modo headless:

```
godot --headless --path . --script res://tests/smoke_test.gd
godot --headless --path . --script res://tests/combate_test.gd
godot --headless --path . --script res://tests/empurrao_test.gd
godot --headless --path . --script res://tests/juice_test.gd
godot --headless --path . --script res://tests/cadaver_test.gd
godot --headless --path . --script res://tests/pernas_test.gd
godot --headless --path . --script res://tests/mira_test.gd
godot --headless --fixed-fps 60 --path . --script res://tests/famintos_castelo_test.gd
godot --headless --path . --script res://tests/pausa_test.gd
godot --headless --path . --script res://tests/colisao_test.gd
godot --headless --path . --script res://tests/terreno_test.gd
godot --headless --path . --script res://tests/relevo_test.gd
godot --headless --path . --script res://tests/assado_test.gd
godot --headless --path . --script res://tests/otimizacao_test.gd
godot --headless --path . --script res://tests/aparencia_test.gd
godot --headless --path . --script res://tests/armadura_test.gd
```

- `armadura_test.gd` confere as texturas da armadura, que toda placa do GLB existe com pele ligada aos ossos do herói (pelo nome e na pose de repouso dele), que vestir pendura as placas no esqueleto do jogador e não veste duas vezes, que tirar as remove, que a defesa soma e reduz o dano, e que a peça do chão some ao ser vestida (e fica, se for repetida).
- `capture_armadura.gd` (com janela) salva o mesmo camponês vestindo aos poucos, a armadura completa congelada em poses de corrida, ataque e rolamento, e as seis peças como ficam no chão (`armadura_iso.png`, `armadura_perto.png`, `armadura_costas.png`).

- `aparencia_test.gd` confere as duas texturas do camponês (regiões com índice exato, sem compressão nem mipmap), o sorteio só com cores das paletas, cada estilo de barba pintando só as suas partes e na proporção dos pesos, o herdeiro puxando a família e o material só no corpo (espada e escudo intactos).
- `capture_aparencia.gd` (com janela) salva uma fila de 6 camponeses sorteados e uma família (o primeiro e 5 herdeiros), mais closes dos rostos da família (`aparencia_rostos_0..2.png`).

- `smoke_test.gd` confere ossos, clipes, espada e escudo presos às mãos, o número de famintos, o estado de ataque e a redução de dano pelo escudo.
- `combate_test.gd` confere que o golpe acerta só o inimigo à frente, que a morte o tira do grupo e que o portão abre com a praça vazia.
- `otimizacao_test.gd` confere as otimizações por frame: malhas do cenário agrupadas (e o esmaecimento delas), corpos dos famintos divididos só no gore, famintos fora da tela dormindo e acordando (com histerese), sangue em MultiMesh e grama/chão em blocos com nível de detalhe.
- `capture_visual.gd` (com janela, não headless) salva capturas da tela em uma pasta indicada após `--`.
- `capture_terreno.gd` (com janela) salva capturas do terreno e **falha** se ligar a grama não aumentar os triângulos desenhados.
- `benchmark.gd` (com janela) mede o tempo por frame, a CPU de processo/física e as contagens do motor em 3 pontos do mapa, com opções `--sem-sombra`, `--sem-luzes`, `--sem-tiltshift` e `--sombra=N`.

> **Limite do modo headless:** o renderizador é um dummy. Ele não conta chamadas de desenho nem devolve os dados de um `MultiMesh` (`get_instance_transform` volta tudo na origem). Testes de grama e de sangue devem ler os dados que o jogo guarda (`Terreno._buffer_grama`), e o que só uma tela real prova fica em `capture_terreno.gd`. Em scripts de teste, não use tipos de classes do jogo que dependem do autoload `Jogo` (`Faminto`, `Jogador`, `Atividade`): use variáveis sem tipo.

## Limitações conhecidas

- O herói já veste roupa de camponês (textura recolorível), mas a malha continua a do pacote moderno: a silhueta é a mesma para toda a linhagem.
- Armadura: depois da troca do corpo do herói ela foi reajustada, mas o peitoral ficou com o peito bicudo (o laço de `ajustar_simulando`, em `tools/armadura/geo.py`, encolhe demais para desviar do braço).
- Armadura: em golpes largos, rolamentos e na morte, um pedaço do corpo ou de outra placa ainda pode passar alguns centímetros por dentro de uma ombreira ou de um coxote. Nas poses de parado, andando e correndo, o braço caído pode encostar até ~1,5 cm na lateral do peitoral. Ainda não existe a troca de herdeiro, então nada decide o que acontece com a armadura quando o camponês morre.
- Apenas um capítulo (a praça) está jogável. A história tem os capítulos seguintes como rascunho.
- O tilt-shift é uma aproximação em tela (desfoque e saturação por faixa a partir do centro, onde fica o personagem), não um desfoque por profundidade.
- A espada fica presa ao osso da mão e o escudo ao do antebraço (o pulso dobra sem empurrar o cotovelo pela tábua). As posições estão em `EMPUNHADURA_ESPADA` e `EMPUNHADURA_ESCUDO` de `scripts/player.gd`.

## Navegador (exportação web)

O preset **Web** está em `export_presets.cfg` (build em `build/web/`). Ele deixa de fora o que o jogo não usa em tempo de execução: `assets/animations/source/*` (as bibliotecas UAL de origem, 15 MB, só servem para gerar os clipes), `tests/`, `tools/`, `docs/` e o README.

**Terreno assado.** Calcular o terreno no carregamento era o que mais pesava no navegador. Agora `tools/assar_terreno.gd` calcula tudo uma vez e grava `assets/terreno/praca.res` (≈ 200 KB: grade de alturas, planura, limiares e os dados de cada tufo de grama); o jogo só lê o arquivo. As máscaras de ruído continuam sendo geradas em código nativo (poucos ms).

> **Armadilha já vivida:** a ferramenta roda em `--headless`, onde o renderizador é um dummy que **não guarda os dados das instâncias de um MultiMesh**. Gravar o MultiMesh ali produz um arquivo com todos os tufos na origem (a grama some, sem erro nenhum). Por isso o arquivo guarda o buffer dos tufos como dado próprio (`TerrenoAssado.grama_buffer`), e o jogo recusa um arquivo sem ele. A prova de que a grama aparece só vem de uma janela real: `godot --path . --script res://tests/capture_terreno.gd -- <pasta>` falha se ligar a grama não aumentar os triângulos desenhados.

**Sempre que mudar** uma semente ou constante de `scripts/terreno.gd`, ou qualquer construção em `scripts/level_builder.gd`, **reasse**:

```
godot --headless --path . --script res://tools/assar_terreno.gd
```

Se esquecer, o jogo compara um hash, avisa no console ("Terreno assado desatualizado") e gera do zero: fica lento, mas correto. `tests/assado_test.gd` confere que o arquivo é idêntico ao cálculo do zero.

**Medir.** `node tools/medir_web.js` exporta, mede o tamanho (bruto, gzip e brotli) e roda o jogo num Chrome sem janela, lendo do console quanto a cena leva para montar em WebAssembly, além de chamadas de desenho e triângulos por frame (`--rodadas=3` repete a medição). O Chrome sem janela renderiza por software: os tempos de carregamento valem, o FPS não. Em builds web e com `--medida` o jogo imprime essas linhas `[medida]` no console.

**Luzes.** Só o sol projeta sombra (uma cascata ortogonal, mapa de 2048). Os braseiros são omni sem sombra: cada omni com sombra redesenha a cena 6 vezes.

## Assets procedurais

Os modelos do cenário (pedras, árvores, objetos, casas e muralhas) são **gerados por algoritmo**, mas
só uma vez, como ferramenta de criação: cada variante aprovada é gravada em `assets/proc/<categoria>/<nome>.res`
e o jogo apenas lê o arquivo. **Nada é gerado em tempo de execução nem no carregamento**, como já acontecia
com o terreno assado.

**Geradores** (`scripts/proc/`, um arquivo por família de forma, todos determinísticos — mesma semente e
mesmos parâmetros dão sempre a mesma malha):

| Gerador | Técnica | Produz |
| --- | --- | --- |
| `gerador_pedra.gd` | icosfera + cortes de Voronoi + fBm radial + suavização | pedras, rochas, entulho, fragmentos de alvenaria |
| `gerador_arvore.gd` | ramificação recursiva (filotaxia de 137,5°, raio do filho fração do pai), curvatura por fBm, domain warping nas raízes | árvores vivas, mortas, retorcidas, arbustos, tocos |
| `gerador_objeto.gd` | modelagem paramétrica por família | barril, caixote, cerca, barricada, carroça, roda, poço, tábuas, viga, lápide, túmulo, forca, gaiola, estaca, pelourinho, pira |
| `gerador_casa.gd` | planta paramétrica, enxaimel, telhado com beiral e empenas, vãos com regras de proporção | casebre, casa estreita/larga/em L/com anexo, taverna, capela, abandonada, ruína |
| `gerador_muralha.gd` | módulos com SEÇÃO PADRÃO idêntica nas duas pontas (encaixam sem fresta), alvenaria em fiadas, fBm de desgaste | muro reto, arruinado, canto, torre redonda/quadrada, portão, contraforte |

Todos expõem a mesma interface (`esquema()`, `predefinicoes()`, `gerar_completo(p)`), então uma ferramenta
nova serve para todos. Os parâmetros comuns são semente, dimensões, irregularidade, desgaste, complexidade,
detalhes e paleta; o desgaste é estrutural, não só cor (telhas faltando, tábuas quebradas, muro em brecha).

**Visualizar e aprovar.** O visualizador monta o painel a partir do `esquema()` do gerador:

```
"%USERPROFILE%\Desktop\Godot_v4.7.2-stable_win64.exe" --path . res://tools/visualizador_assets.tscn
```

Escolha o gerador e a predefinição, mexa nos parâmetros, "Nova seed" até gostar, e "Salvar" grava em
`assets/proc/<categoria>/`. Arrastar gira a câmera, a roda dá zoom; dá para ver o colisor e a régua de 1,80 m.

**Assar a biblioteca.** A lista de variantes que o jogo usa está no topo de `tools/assar_assets.gd`
(nome, predefinição e o que muda). Depois de editá-la:

```
godot --headless --path . --script res://tools/assar_assets.gd
godot --headless --path . --script res://tools/assar_pedras.gd
```

**Colocar no mapa.** As posições são **fixas e escritas à mão** em `scripts/cenario_praca.gd`
(vegetação, cemitério, objetos e o bairro além do muro norte) e em `scripts/cenario_proc.gd` (pedras).
Cada linha é `{cat, a, x, z, giro, escala, afundar, pegada}`; `CenarioProc.construir()` lê as tabelas,
assenta cada peça no menor chão sob a sua pegada (nada flutua em declive) e compartilha malha e material
entre as colocações do mesmo asset. As pedras **não** entram em `_ocupados`: a assinatura do terreno não
muda e `assets/terreno/praca.res` continua valendo.

**Conferir.** `tests/cenario_pedras_test.gd` (headless) verifica as 111 colocações: nada dentro de
construção ou de poça, nada com colisão perto do início, dos famintos, da comida ou dos braseiros,
corredores livres, bases no chão e malhas/materiais compartilhados. Para olhar:

```
godot --path . --script res://tests/capture_assets.gd -- <saida> <gerador> 5    # folha de contato do gerador
godot --path . --script res://tests/capture_cenario.gd -- <saida>               # as peças dentro do jogo
```

## Blockout do castelo

`scenes/castelo.tscn` é o **greybox** do castelo do rei tirano — 41 compartimentos em caixas cinzas,
jogável da ponte ao trono. Pátios, ruas e o adarve são AO AR LIVRE (sol forte, parapeito no lugar de
parede, céu no fundo); a torre de menagem e a masmorra são fechadas. Mapa de 280 x 380 m em seis
níveis de altura (-8, -4, 0, +7, +14, +21). É ferramenta de level design: serve para ANDAR o mapa e julgar distância,
linha de visão e ritmo antes de existir arte. É a cena principal: abre no F5 e no `Jogar.cmd`. A praça antiga (`scenes/main.tscn`) ficou só para os testes.

```
Jogar_castelo.cmd
```

Teclas: **F1** câmera de cima (a planta inteira) · **F2** só o setor atual e os vizinhos ·
**F3** pula para o próximo setor.

**O desenho do mapa está em `scripts/castelo_mapa.gd`** — é esse arquivo que se edita para mover,
redimensionar ou ligar salas. Cada linha é um compartimento: centro, largura, profundidade, altura
do piso (ou rampa), cor do ambiente e os vãos nas paredes. Dois vãos no mesmo ponto formam a porta.

**Medida que dimensiona tudo:** a câmera ortográfica mostra cerca de **26 × 26 m de chão**
(`CAMERA_TAMANHO = 15` em `scripts/player.gd`). Sala apertada = 10 a 16 m; sala normal = 16 a 24 m;
pátio ou arena = 30 m ou mais, de propósito maior que a tela.

- `scripts/setor.gd` — um compartimento: retângulo, piso (plano ou em rampa), ambiente e vãos.
  Substitui a ideia de "o mapa é UM terreno": o castelo tem salas em alturas diferentes, o que um
  heightmap não faz. `Setor.em(...)` diz em que setor está um ponto.
- `scripts/castelo_blockout.gd` — transforma o mapa em caixas com colisão, uma malha por setor.
  As paredes leste e sul são muretas de 1,3 m e as outras duas inteiras: como a câmera olha do lado
  +X/+Z, vê-se dentro da sala sem precisar de teto nenhum.
### Ambientação por textura

As paredes e os pisos do castelo não são pintados à mão: as texturas saem de algoritmo
(`scripts/proc/textura_proc.gd` e `textura_sujeira.gd`), com a mesma matemática dos modelos.

- **Padrões:** alvenaria e silhar (fiadas em amarração, junta escura, tijolo faltando), rocha bruta
  (células de Voronoi), reboco com remendos caídos mostrando o tijolo, lajota e terra batida.
  Domain warping torce a fiada para a pedra parecer cortada à mão.
- **Sujeira:** musgo subindo do chão, umidade escorrida, fuligem descendo do teto e sangue. Numa
  PAREDE esses efeitos têm degradê vertical; num CHÃO não (ali o degradê viraria faixa visível a
  cada ladrilho).
- **Quatro variantes de cada superfície**, e o shader ALTERNA duas delas por uma máscara de ruído
  de escala muito maior que o ladrilho. A troca é dura, numa borda rasgada por ruído fino: misturar
  meio a meio duas pedras com desenho (paralelepípedo, tijolo) sobrepõe os dois padrões e parece
  uma textura fantasma por cima da outra (`shaders/castelo.gdshader`). É isso que mata a repetição:
  o padrão volta a cada 3 m, mas nunca com a mesma mistura, e sem criar emenda. Cada sala sorteia
  o seu par de variantes pelo nome, então duas salas vizinhas quase nunca usam a mesma pedra.
- **Sangue forte vai em DECALQUE**, não na textura: quadrados avulsos espalhados pelo chão da
  tortura, da enfermaria e da masmorra. Mancha dentro do padrão ladrilhado vira papel de parede.
- Tudo ladrilhável (`Noise.get_seamless_image`) e aplicado com projeção triplanar no espaço do
  mundo: a pedra corre de uma parede para a vizinha sem emenda e sem UV nenhuma na malha.

**A receita de cada lugar está em `scripts/proc/estilo_castelo.gd`** — 11 estilos (muralha, rua,
jardim, salão, torre, trono, serviço, masmorra, tortura, cripta, enfermaria), cada um com cor,
musgo, umidade, fuligem, sangue e a escala em metros do ladrilho. Mudar lá muda o clima; a
geometria não se mexe. Depois de editar:

```
godot --headless --path . --script res://tools/assar_texturas.gd
godot --headless --path . --import
```

### Paredes inteiras, com janela em volta do jogador

Todas as paredes são INTEIRAS — meia-parede cortada em planta baixa confunde a leitura do espaço.
Quem deixa ver dentro da sala é o shader: tudo que fica **entre a câmera e Aldric**, dentro de um
cilindro de 3,6 m em volta dele, some em **pontilhado** (Bayer 4x4). Não é transparência de verdade,
é descarte de pixel: não há ordenação nem custo de mistura, e o granulado combina com o jogo.

O shader lê duas globais (`jogador_mundo` e `revelar_raio`), registradas em código por
`scripts/castelo.gd` — não é preciso mexer no `project.godot`. O raio está em `REVELAR_RAIO`.

A geometria segue LOW-POLY de propósito: caixas, mais um embasamento no pé das paredes altas e o
escurecimento úmido na cor dos vértices. Quem faz o ambiente é a textura.

- `tests/castelo_rampa_test.gd` (headless) — dispara raios ao longo de cada rampa e confere que o
  chão existe, está na altura pretendida e não tem degrau. Rampa feita de degraus trava o
  personagem (CharacterBody3D escorrega em ladeira, mas não sobe degrau), e foi assim que as
  escadas do castelo ficaram intransponíveis uma vez.
- `tests/castelo_test.gd` (headless) — confere que todo vão tem par, que tudo é alcançável da
  entrada, que nenhum setor invade outro no mesmo nível e que nenhuma rampa é íngreme demais.
- `tests/capture_castelo.gd` — salva a planta e uma foto de cada setor
  (`godot --path . --script res://tests/capture_castelo.gd -- <saida>`).
