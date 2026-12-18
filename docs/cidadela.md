# Cinza e Aço — a cidadela

A planta antiga (41 salas num tabuleiro quase plano) foi substituída por uma **cidadela de montanha**: três
cinturões de muralha e um nível subterrâneo, subindo 140 m de uma ponte sobre um desfiladeiro até o terraço da
Torre de Menagem. Os **41 ids continuam lá, com o mesmo nome, a mesma função e o mesmo traço** (ambiente, cor,
rótulo, nota, inimigos e cenário vêm do setor antigo de mesmo nome). Personagens, inimigos, armas, animações,
mobília, combate, linhagem, morte, IA, controle e câmera não foram tocados. Só mudou onde as coisas ficam.

![aérea](cidadela/renders/01_aerea.png)

| | |
|---|---|
| ![frente](cidadela/renders/02_frente.png) | ![lado](cidadela/renders/03_lado.png) |
| ![corte](cidadela/renders/04_corte.png) | ![do norte](cidadela/renders/13_aerea_norte.png) |
| ![entrada](cidadela/renders/05_entrada_ponte.png) | ![do adarve](cidadela/renders/10_do_adarve.png) |
| ![da menagem](cidadela/renders/11_da_menagem.png) | ![mercado](cidadela/renders/12_nivel_olhos_mercado.png) |

Planta, corte e grafo gerados: [planta.svg](cidadela/planta.svg), [corte.svg](cidadela/corte.svg),
[grafo.svg](cidadela/grafo.svg). Renders de validação (Blender, argila) em [cidadela/renders/](cidadela/renders/).

## Ligar, desligar, refazer

| O quê | Como |
|---|---|
| Voltar ao castelo antigo | `scripts/castelo_mapa.gd` → `CIDADELA := false`. Planta, terreno, arquitetura (`assets/arquitetura`), cenário e famintos voltam a ser os de antes; os testes do castelo antigo passam nesse modo. |
| Refazer a planta, a terra e as muralhas | `python3 tools/cidadela/cidadela.py` (~13 s). Escreve `assets/cidadela/cidadela.json`, `terreno_2m.bin`, `terreno_1m.bin`, `tools/cidadela/relatorio.json` e os SVGs. |
| Refazer a malha da terra | `python3 tools/cidadela/malha_terreno.py` (~1,5 s) → `tools/cidadela/_terreno_malha.npz` (ignorado pelo git) |
| Refazer o programa para o Blender | `godot --headless --path . --script res://tools/arquitetura/exportar_programa.gd` |
| Refazer a arquitetura e a terra em 3D | No Blender (MCP): `exec` de `tools/arquitetura/castelo.py` com `EXECUTAR=False` e `PASTA_SAIDA=assets/cidadela/arquitetura`, depois `exec` de `tools/cidadela/massas.py` no mesmo `globals` (~30 s). Exporta `assets/cidadela/arquitetura/setores/*.glb`, `colisoes.json`, `assets/cidadela/terreno/terreno.glb` e `tools/cidadela/resumo_blender.json`. |
| Depois de tudo | `godot --headless --path . --import` |

Os atalhos começam fechados; `ATALHOS_ABERTOS` em `scripts/castelo.gd` abre todos (para testar).

## A subida

| Cota | Onde | Cinturão |
|---|---|---|
| 0 m | Ponte do Desfiladeiro (o jogador nasce na ponta sul), barbacã, pátio de entrada, estábulos, cocheira | 1 |
| 0 – 14 m | vila (rampa), becos, mercado, horta | 1 |
| 6 – 16 m | criptas, celas, tortura (escavadas sob o cinturão 2) | subterrâneo |
| 14 – 32 m | escadaria do mercado, Belvedere, escadaria do portão, portão interno | 1 → 2 |
| 32 m | pátio de armas, capela e terraço, salão, cozinha, enfermaria, biblioteca, armaria | 2 |
| 48 m | pomar (saída dos condenados) | 2 |
| 12 → 86 m | a Grande Muralha (leste): adarves em rampa e torres, da cocheira à esquina nordeste | 1 |
| 86 → 114 m | torre de base, escadas, patamar, antecâmara, **trono** (114 m) | 3 |
| 100 m | Jardim Suspenso | 3 |
| 140 m | Alto da Menagem (escada helicoidal de 4 voltas a partir do patamar) | 3 |

**Volumes.** A casca da menagem vai em degraus: o corpo baixo (telhado de pedra a 16 m sobre a sala mais alta
dele) e o donjon em volta do terraço, até 140 m, com quatro torreões. O ponto mais alto é o telhado do Salão do
Trono (157 m). Torres das muralhas: mediana de 30, 35 e 39 m nos anéis 1, 2 e 3. Campanário da capela: 44 m acima
do piso dela.

## Mapa: 60 setores

Os 41 ids e mais 19 setores novos, que fazem as ligações verticais e as vistas: `mirante_desfiladeiro`,
`rampa_carrocas`, `escadaria_1`, `patamar_escadaria`, `escadaria_2`, `terraco_capela`, `sacristia`, `ossario`
(poço helicoidal), `adarve_leste_sul`, `torre_sudeste`, `adarve_leste_centro`, `torre_leste`, `torre_nordeste`,
`escada_menagem` (helicoidal), `terraco_menagem`, `rampa_poterna`, `escada_penitentes`, `passadico_armaria`,
`escada_horta`.

**Rota pretendida** (`ROTA` em `cidadela.py`): ponte → barbacã → pátio → vila → becos → mercado → Belvedere →
portão interno → pátio de armas → capela → sacristia → cozinha → salão (enfermaria e biblioteca) → armaria →
masmorra → celas → tortura → saída dos condenados → pomar → escada do adarve → Grande Muralha → adarve norte →
torre de base → patamar → antecâmara → trono.

## Atalhos (8, todos fechados no começo)

Cada um é uma grade de ferro (`scripts/cidadela/portao_atalho.gd`) que só abre do lado de onde se chega pela
rota longa. Q = 1 − T_depois / T_antes, com o tempo do caminho mais curto antes e depois de abrir.

| Atalho | Abre de | Leva a | Q |
|---|---|---|---|
| escada_horta | Grande Muralha (sul) | horta | 0,92 |
| passadico_armaria | Torre do Meio | armaria | 0,86 |
| c_atalho (helicoidal) | Grande Muralha | cocheira | 0,85 |
| c_pomar | pomar | biblioteca | 0,72 |
| ossario (helicoidal) | criptas | cozinha | 0,61 |
| escada_penitentes | terraço da capela | becos | 0,54 |
| rampa_carrocas | horta | estábulos | 0,44 |
| rampa_poterna | armaria | horta | 0,38 |

Laços (`grafo.svg`): 10 ciclos independentes no grafo de portas, 2 sem atalho (o laço de baixo pela rua de
degraus `c_mercado` e o de capela, sacristia, cozinha e salão).

## Mirantes (8)

Q_vista = 0,35·min(1, log₁₀(1 + área vista)/6,3) + 0,35·marcos vistos/marcos + 0,15·planos de profundidade/3 + 0,15·min(1, céu/0,5), com o viewshed varrendo 180 azimutes até 2,4 km.

| Mirante | Setor | Q | Marcos à vista |
|---|---|---|---|
| Muralha Inferior | adarve_leste_sul | 0,73 | menagem, campanário, portão, Grande Muralha, jardim, salão, trono |
| Alto da Menagem | terraco_menagem | 0,72 | menagem, Grande Muralha, jardim, trono |
| Balcão do Desfiladeiro | mirante_desfiladeiro | 0,72 | 7 |
| Ponte do Desfiladeiro | ponte | 0,70 | 7 |
| Jardim Suspenso | jardim_alto | 0,68 | menagem, campanário, Grande Muralha, ruína, trono |
| Torre da Muralha | torre_leste | 0,66 | 5 |
| Belvedere da Escadaria | patamar_escadaria | 0,53 | 4 |
| Terraço da Capela | terraco_capela | 0,52 | campanário, portão, ruína |

O viewshed só conta o relevo, não a arquitetura. Por isso os renders conferiram as vistas, e três delas
estavam tapadas e foram corrigidas:
- Dentro de `RAIO_MURO_BAIXO` (45 m) de um mirante, o muro e a torre descem abaixo do piso dele.
- A casca da menagem ganhou degraus.
- A mureta de rampa longa vai em degraus. Antes, um adarve de 22 m de subida tinha muros de 23 m dos dois lados.

## Matemática (onde está cada coisa em `tools/cidadela/cidadela.py`)

| Item | Implementação |
|---|---|
| Relevo | 322 gaussianas por mínimos quadrados (σ 34 m) nos pontos de controle dos setores, mais fBm e montanhas *ridged* longe. Garganta, ravina oeste e vale leste cavados por *smooth-min*. Terraços por máscara: H = H·(1−m) + alvo·m. |
| Malha | RTIN com tolerância que cresce com a distância (0,15 m perto, 3,5 m a 900 m), sem rachaduras; 231 mil triângulos para 2 × 2 km (a grade cheia teria 2,1 milhões). Mais um anel de horizonte até 6 km. |
| Muralhas | r(θ) = R + Σ a_k cos(kθ + φ_k), por mínimos quadrados, de dentro para fora (anel 3 → 2 → 1, cada um envolvendo o de dentro). Douglas-Peucker; torres nas quinas acima de 18° e a cada 48 a 62 m de arco; recorte de Liang-Barsky onde um setor cruza (portões). Pedaços de até 12 m com o topo seguindo a terra. A Grande Muralha é emendada no anel 1. |
| Planta | Gramática de "tartaruga" (`filho`, `ligar`, `poco`) mais recozimento simulado (1400 iterações, T 8 → 0,05) sobre as folgas de `FOLGAS`. C = 0,05·sobreposição + 20·vão + 0,4·relações + 0,3·terreno + 5·rampas + 2·tempo, de 14,9 para 10,6. |
| Grafo | Dijkstra (tempo), A* 3D (rota mínima), BFS (profundidade), Tarjan (pontos de articulação), Kruskal (árvore e laços). |
| Escadas helicoidais | Regra de Blondel (2e + p ≈ 0,63 m), com o passo ajustado para o último degrau cair na porta de cima: c_atalho 1,25 voltas, 71 degraus; ossário 3,25 voltas, 153 degraus; menagem 4 voltas, 235 degraus. Espelho de 0,17 m, 2e + p = 0,667 a 0,676. |
| Névoa e planos | F(d) = 1 − e^(−ρd), com ρ = `NEVOA_CIDADELA` (0,0007) e perspectiva aérea `NEVOA_AEREA`. Quatro planos: perto, médio, longe e horizonte. |

## Tempo de uma partida

T = Σd / v_eff, com v_eff = 4,53 m/s (andar 3,8 e correr 5,4 m/s; a resistência sustenta 45 % do tempo correndo).

| Parcela | Minutos | Origem |
|---|---|---|
| Deslocamento pela rota (1400 m) | 6,2 | medido no grafo |
| Luta | 28,8 | orçamento: arena 75 s, emboscada 55 s, estreito 30 s, passagem 10 s, chefe 300 s por setor da rota |
| Exploração (desvios e mirantes) | 5,8 | desvios medidos no grafo + 25 s por mirante |
| Transições (portas e escadas) | 1,1 | 2 s por porta, 10 s por escada |
| **Total estimado** | **41,9** | |

Marcos de deslocamento puro: pátio de entrada 0,3; mercado 1,0; armaria 3,7; pomar 4,6; adarve norte 5,4;
patamar 5,8; trono 6,2. A rota mínima (A*, todos os atalhos abertos) leva 3,6 min. **Não é tempo medido jogando.**
Os 28,8 min de luta são um orçamento de projeto, e hoje só os primeiros setores têm famintos.

## Desempenho e memória (medido)

`tests/capture_fps_cidadela.gd`, com câmera em terceira pessoa em 11 pontos da rota. GTX 1650, GL Compatibility,
1280×720, sem vsync ([medicao_fps.txt](cidadela/medicao_fps.txt)):

- **4,7 ms em média (214 fps)**; o pior ponto é o pátio de entrada, com 5,8 ms (172 fps).
- De 266 mil a 460 mil triângulos e de 138 a 626 chamadas de desenho por quadro.
- A terra soma de 95 mil a 130 mil triângulos visíveis e quase nada de tempo.
- **Memória estática de 89 MB e de vídeo de 106 MB** (monitores do Godot). A memória do processo no sistema não
  foi medida.

LOD por distância por grupo de malha (`ALCANCE`): casca sempre visível, detalhe até 85 m, interior até 55 m.

## Testes

`tests/cidadela_test.gd` confere a cidadela:
- os 41 ids;
- o alcance a partir da ponte com os atalhos fechados, e cada atalho aberto de um lado que se alcança sem ele;
- de 8 a 12 atalhos, fechados, com Q ≥ 0,3;
- pelo menos 6 mirantes com Q ≥ 0,5;
- três anéis contínuos, contendo os cinturões;
- desnível entre 120 e 150 m (são 140);
- Blondel das helicoidais;
- tempo estimado entre 32 e 48 min;
- um portão por atalho na cena, fechado;
- muralhas com colisão, chão onde se nasce, terra que não fura piso nenhum;
- memória estática abaixo de 2 GB.

Na cidadela (18/12/2026) passam todos os testes da pasta `tests/`, menos três:
- `terreno_castelo_test` diz PULADO: é o fosso do castelo antigo, e passa no modo antigo.
- `colisao_test`, `empurrao_test` e `juice_test` reprovam. Os três usam `main.tscn`, o campo de testes, e nenhum
  script deles foi tocado aqui: a falha é anterior a esta reconstrução.

O `coplanar_test` tem limite próprio na cidadela, de 400 m² contra 300, porque a cena tem 1,7 vez os triângulos.
Hoje são 366 m², e o pior par tem 5,5 m².

Os testes adaptados leem as coordenadas da planta nova e continuam valendo no modo antigo:
- `castelo_rampa_test`: o raio nasce 3 m acima do piso, porque arco e passadiço não são chão.
- `vila_test`: o recorte vem do setor, e a altura é relativa ao piso da rampa.
- `famintos_castelo_test`: os pontos são remapeados.
- `capture_3p`: tem as tomadas da cidadela.

## Arquivos

| Arquivo | Papel |
|---|---|
| `tools/cidadela/cidadela.py` | planta, relevo, recozimento, muralhas, grafo, mirantes, tempo; gera os dados |
| `tools/cidadela/malha_terreno.py` | malha RTIN do relevo |
| `tools/cidadela/massas.py` | Blender: muralhas, torres, menagem, campanário, ponte de arcos, escadas helicoidais, terra |
| `scripts/castelo_mapa.gd` | `CIDADELA`, leitura do JSON, `remapear`/`remapear3` (planta antiga → nova) |
| `scripts/cidadela/terreno_cidadela.gd` | terra no jogo: malha, shader, `HeightMapShape3D`, `altura_em` |
| `scripts/cidadela/portao_atalho.gd` | as grades dos atalhos |
| `shaders/terreno_cidadela.gdshader` | rocha com estratos pela inclinação, terra e grama, fundo úmido da garganta |
| `scripts/castelo_blockout.gd` | parede em degraus nas rampas longas (`RAMPA_DEGRAUS_MIN`, `PASSO_DEGRAU_PAREDE`) |

## Limitações (o que falta ou não foi medido)

- **Tamanho.** A cidadela é comprida, e não 400 × 450 m: o anel 1 mede 238 × 743 m e o anel 2, 191 × 455 m, ao
  longo da crista. A terra tem 2 × 2 km.
- **Tempo.** O deslocamento é de 6,2 min, contra 8 pedidos, e a luta é orçada, não jogada: falta povoar os setores
  de combate além dos primeiros. Os 40 min não foram cronometrados.
- **Muralhas.** Só a Grande Muralha (leste) e o adarve norte são caminháveis. O resto dos anéis é cenário com
  colisão.
- **Alturas.** As muralhas ficam de 15 a 20, de 20 a 26 e de 22 a 26 m acima do chão mais alto de cada pedaço; na
  encosta, o lado de baixo fica mais alto (mediana de 22, 26 e 27 m). As torres têm mediana de 30, 35 e 39 m; a
  maior, numa encosta íngreme do anel 2, tem 69 m. O terraço da menagem fica 54 m acima do piso da torre de base
  (86 → 140 m) e a casca, 90 m acima da terra ao pé dela.
- **Blondel.** As escadas helicoidais dão 0,667 a 0,676, acima dos 0,63 nominais: o piso na linha de passo cresceu
  para o último degrau acertar a porta.
- **Mirantes.** O viewshed não vê a arquitetura; as vistas foram conferidas a olho nos renders.
- **Memória.** São monitores do Godot (estática e vídeo), não a memória do processo no sistema.
