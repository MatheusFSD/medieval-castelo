# O Castelo — texturas por fórmula, terreno e ambientação

Documento de passagem. Quem ler isto deve conseguir continuar o castelo sem ter participado da
conversa em que ele foi feito: o que cada peça faz, por que está do jeito que está, o que já foi
tentado e não deu certo, e o que está quebrado agora.

> **Desde 12/2026 o castelo tem arquitetura de verdade por cima deste blockout** (abóbadas, portais,
> telhados, materiais PBR) e câmera em terceira pessoa: ver [arquitetura.md](arquitetura.md). Tudo
> o que este arquivo descreve continua valendo, e é exatamente o que volta com `ARQUITETURA = false`.

O resto do jogo (praça de Vaelmoor, combate, armadura) está no [README](../README.md). Este
arquivo é só do castelo, e das três coisas que nasceram com ele: **texturas geradas por fórmula**,
**terreno de fora** e **ambientação com assets**.

---

## 1. Mapa dos arquivos

| arquivo | o que é |
| --- | --- |
| `scripts/castelo_mapa.gd` | **O documento de level design.** 41 compartimentos: posição, tamanho, altura, estilo, vãos. Editar aqui muda o jogo. |
| `scripts/setor.gd` | Um compartimento. Alturas de parede, rampa, `aberto`, `muros`, `parapeito`, `beirada`. |
| `scripts/castelo_blockout.gd` | Transforma o mapa em malha: pisos, paredes, pernas, manchas de sangue. |
| `scripts/terreno_castelo.gd` | O chão de fora: campo, fosso e barranco. A forma vem do Blender (seção 3). |
| `scripts/cenario_castelo.gd` | Tabela de coordenadas dos objetos, escrita à mão. |
| `scripts/proc/estilo_castelo.gd` | **As receitas.** Que fórmula, que cor, quanto musgo, quanta umidade cada lugar usa. |
| `shaders/castelo.gdshader` | Onde tudo é desenhado. Toda a matemática está aqui. |
| `shaders/asset_janela.gdshader` | O material dos assets do castelo, com a mesma janela pontilhada (4.6). |
| `scripts/proc/reacao_difusao.gd` | Gray-Scott, que gera a colônia de musgo. |
| `scripts/castelo.gd` | Monta a cena: ambiente, luz, jogador, e chama os três construtores acima. |

Ordem de construção em `castelo.gd::_ready()`: blockout → **terreno** → cenário. O terreno vem no
meio porque é ele que diz em que altura uma árvore de fora pousa.

---

## 2. Texturas por fórmula

### 2.1 O princípio, que é a coisa mais importante deste arquivo

**Uma fórmula que sabe responder sozinha para qualquer ponto do mundo não precisa de ladrilho.**

Textura em imagem se repete a cada poucos metros, e o olho acha o passo. A saída não foi fazer
imagens maiores: foi **parar de usar imagem**. O shader recebe a posição no MUNDO e calcula ali
mesmo que pedra é aquela, que tom ela tem, onde está a junta. Consequências:

- não há emenda, porque não há borda de imagem;
- não há repetição, porque a fórmula nunca volta ao mesmo valor;
- duas salas vizinhas continuam a mesma alvenaria, porque leem a mesma função;
- nada fica cortado ao meio numa quina;
- e **faces coplanares de mesmo material viram o mesmo pixel** — isso vai importar na seção 5.

O castelo inteiro é uma alvenaria só. O que muda de sala para sala são os parâmetros da receita,
não a textura.

### 2.2 Os cinco modos

`EstiloCastelo.MODO` liga o nome da receita ao número que o shader entende:

| modo | nome | fórmula |
| --- | --- | --- |
| 1 | `lajota` | Voronoi F2−F1 — calçamento de pedra irregular |
| 2 | `alvenaria`, `silhar` | grade de fiadas com amarração |
| 3 | `rocha` | Voronoi com célula grande e junta funda |
| 4 | `reboco` | massa com remendos caídos, alvenaria por baixo |
| 5 | `terra` | Perlin fBm |

**Voronoi F2−F1** (`calcada()`): para o ponto, acha as duas sementes mais próximas; `d2 − d1` é
zero exatamente na fronteira entre duas células e cresce para dentro. É a junta. Cada célula tem
um tom tirado de um hash do seu índice, e sai pedra irregular encaixada, que é o que calçamento é.

**Fiada com amarração** (`alvenaria()`): a altura divide em fiadas, cada fiada ímpar desloca meio
tijolo, e a largura varia por fiada. Para a fiada não ficar reta de régua, a coordenada passa por
`onda()`, um ruído 1D suave — é **domain warping** barato, e é ele que faz a pedra parecer cortada
à mão.

**Perlin fBm** (`perlin_d`, `fbm_d`): terra batida. Várias oitavas somadas, cada uma com o dobro da
frequência e metade da amplitude.

**Hash sem trigonometria** (`embaralha()`): o `fract(sin(dot(...)) * 43758.5)` de sempre tem
precisão ruim em GPU móvel e custa um `sin`. A versão aqui é só multiplicação e `fract`.

### 2.3 Relevo sem normal map — o truque que vale copiar

Não existe normal map em lugar nenhum deste jogo. A normal sai **da derivada analítica da própria
fórmula**, calculada no mesmo pixel que calculou a cor.

- Voronoi: a derivada de `d2 − d1` é `s1/d1 − s2/d2`, onde `s` é o vetor do ponto à semente. Sai de
  graça, porque esses vetores já foram calculados para achar a distância.
- Alvenaria: o campo é um `min` de duas rampas lineares, então o gradiente é alinhado aos eixos.
- Perlin: a formulação do Inigo Quilez devolve valor e derivada juntos (`perlin_d` retorna
  `vec3(valor, dx, dy)`).

`perfil(aresta, bisel)` é a derivada do `smoothstep` do bisel multiplicada por `relevo` — ou seja,
**a inclinação da superfície** naquele ponto. Some os perfis, monte a normal, pronto.

Por que isto é melhor que um normal map: não ocupa memória, não precisa ser assado, não volta a
ter emenda, e acompanha de graça qualquer mudança de parâmetro.

> **Armadilha de unidade, que me custou uma rodada:** `relevo` está em METROS, mas as derivadas da
> Voronoi saem em unidades de PEDRA. Multiplicar direto dá pedras de um metro de altura. Passe
> `esc = relevo / pedra_tam` para a função da calçada e mantenha tudo em metros na alvenaria.

### 2.4 Musgo por reação-difusão

`scripts/proc/reacao_difusao.gd` roda **Gray-Scott** e grava `assets/proc/texturas/colonia.png`
(160×160, 3000 passos, ~36 s). É a única textura de superfície que sobrou assada, e ela não é uma
textura de pedra: é uma **colônia**, com forma própria de coisa que cresceu.

Três coisas que eu errei antes de acertar, e que vão poupar tempo:

1. **O corpo da colônia é `1 − u`, não `v`.** `v` é a FRENTE da reação: dá anéis e vermes, não
   manchas. Li `v` primeiro e saiu um desenho de labirinto.
2. **O regime importa mais que o número de passos.** "coral" dá vermes; "mitose" dá bolinhas de
   bolinha de gude. O que parece liquens é F = 0.018, k = 0.051 (receita `liquen`).
3. **Vizinhança periódica** no laplaciano → a imagem é ladrilhável por construção, sem costura.

No shader o musgo entra em duas camadas: uma máscara larga diz ONDE pode haver colônia, e a
colônia diz QUE FORMA ela tem. Ele se agarra no pé da parede, nas frestas entre pedras e por baixo
do que escorre — que é onde musgo cresce de verdade.

### 2.5 Água parada por conjunto de nível

A poça não é uma mancha pintada: é **o conjunto de nível de um campo de drenagem**.

O `fbm_d` já devolve, de graça, a soma parcial das duas primeiras oitavas (`out vec3 baixo`). Essa
parcial é o caimento largo do chão — o campo de drenagem. Onde ele está abaixo de `poca_nivel`, há
água; onde está acima, não há. Daí sai sozinho que a água ocupa as baixadas e contorna as cristas,
que é o que água faz.

Em cima disso:

- **lâmina ≠ profundidade.** Separe as duas, ou uma poça rasa reflete como uma funda.
- **a linha d'água é um corte, não um degradê.** Com `smoothstep` ela vira névoa; com
  `fwidth(fundura)` ela fica nítida em qualquer distância.
- **nata** = warping iterado, só dentro da poça.
- **sedimento** = sujeira deslocada ao longo do gradiente do campo, morro abaixo. De graça: o
  gradiente já estava calculado.
- o reflexo do céu entra por `EMISSION` com Fresnel, não por `ALBEDO`.

### 2.6 A cor do vértice é um pacote de dados

O blockout não manda cor pelo vértice: manda **informação**.

| canal | significado |
| --- | --- |
| **R** | 0 = esta face é um corte de planta baixa (topo de parede, pintado de preto) |
| **G** | 1 = chão aberto; 0 = chão rente à parede (é o que faz a sujeira de canto) |
| **B** | **degradê da beirada**: 1 aceso, 0 = a cor do fundo da tela (`cor_apaga`). Só o terreno usa; o blockout manda 1,0. |
| **A** | altura acima do chão daquele ponto ÷ `ALTURA_REF` (9 m) |

O canal A é o que faz o degradê de umidade e musgo subir do pé da parede sem repetir, porque ele
vem da altura do MUNDO e não de uma UV.

O **corte de planta** (R) é o topo das paredes pintado de preto, como o corte de uma planta de
arquiteto. Resolveu o problema de os tijolos não se encontrarem no topo e virou linguagem visual.

### 2.7 Antialiasing e distância

Tudo que é borda usa `fwidth()` para saber de quantos pixels é aquela aresta e suavizar na medida
certa. Sem isso, junta de pedra vista de longe cintila. Com isso, ela some sozinha quando fica
menor que um pixel.

---

## 3. Terreno de fora

É uma **casca**, não um nível: sem setor, sem porta, fora do grafo do mapa. Só o campo da entrada é
de pisar. **A forma é modelada no Blender**, não gerada no jogo.

| arquivo | o que é |
| --- | --- |
| `tools/terreno/modelar_terreno.py` | **O modelo.** Roda dentro do Blender. Larguras, alturas, margem, pedras: constantes no topo. |
| `tools/terreno/terreno_castelo.blend` | O resultado, com o castelo em cinza de referência. |
| `tools/terreno/exportar_castelo.gd` | Leva a planta do castelo para o Blender. **Rode se o MAPA mudar.** |
| `tools/terreno/fotografar.py` | Foto na câmera do jogo, sem sair do Blender (com ou sem arame). |
| `assets/terreno/terreno_castelo.glb` | O que o jogo carrega. |
| `scripts/terreno_castelo.gd` | Material, colisão, `altura_em` e o `enterro` dos setores. |

### O desenho

- **O fosso dá a volta no castelo inteiro, com os dois lados.** Tem ~20 m de boca na ponte e 7 m de
  fundo. Do outro lado há terra até 66 m da muralha, porque do alto da torre a câmera chega lá.
- **Os vãos entre as salas têm chão de terra** (o `MIOLO` no modelador). Antes ficavam vazios de
  propósito, e o que aparecia neles era a cor de fundo da tela.
- **A ponte pousa em terra nas duas pontas:** 5 m ao norte, 10 m ao sul. Antes o fosso tinha 35 m e a
  ponte 36, e a ponta dela caía bem na beirada. Arcos e pilares de pedra a seguram por baixo.
- **Os últimos 8 m da ponte não têm guarda-corpo**, porque já estão sobre a margem.
- **Não se cai no fosso.** A `Barreira` (só colisão) segue o lábio da margem. Antes dava para cair, e
  não havia como sair.
- **A masmorra está enterrada:** a terra encosta nas paredes dela, apagada.

### O que aprendi fazendo, em ordem de utilidade

**1. Malha que segue a forma ganha de grade.** A grade de 3,5 m gastava o mesmo em todo lugar e fazia
dente de serra no barranco, que corria atravessado a ela. Agora a malha nasce das linhas da forma
(pé da muralha, lábio, prateleira, pé do barranco) e a triangulação só liga uma na outra: **3.595
triângulos contra 4.506** na mesma área, com a entrada bem mais detalhada. Com os vãos e a margem de
fora, que a grade não cobria, são 4.443.

**2. A câmera diz onde gastar.** Ela olha sempre do +X/+Z: barranco virado para norte ou oeste fica
atrás da muralha e nunca aparece. Sai grosso. Ver `importancia()`.

**3. Só onda lisa vira bolo de noiva.** O barranco em camadas paralelas parecia muro de arrimo. O que o
fez virar rocha: dobra viva na planta (`1 - |ruído|`, que dá contraforte) e prateleira que some e volta.

**4. A rocha usa a receita de TERRA.** A receita `rocha` desenha pedra com junta, e num barranco alto
isso lê como alvenaria. Quem faz a rocha é a faceta da malha; a fórmula só dá o grão.

**5. A beirada some na cor do FUNDO, não no preto.** O canal B da cor do vértice leva o degradê. Contra
o cinza do dia, apagar até o preto deixava uma silhueta de ilha. `TerrenoCastelo.Nevoa` calcula a cor
que o fundo tem de fato na tela e a passa ao shader (`cor_apaga`); no fim, a malha se desfaz em
pontilhado.

**6. O exportador glTF do Blender 5.2 só manda a cor de vértice do PRIMEIRO material de cada malha.**
Nas outras superfícies ela chega branca, sem aviso. Por isso o terreno sai em uma peça por material.

**7. A terra tem que ficar plana no pé da parede.** As paredes avançam 1 m para fora do retângulo do
setor; se o chão descesse dali, abriria uma fresta por baixo da muralha inteira.

**8. O custo é POR PIXEL, não por triângulo.** Poça (ruído com derivada) num chão que ocupa a tela
inteira dobrava o quadro. O campo tem `umidade: 0`; água só no fosso.

### O fundo da tela escurece conforme se entra

`TerrenoCastelo.enterro(s)` mede, para cada setor, quantos metros o separam do primeiro chão de
fora (marcha em oito direções a partir do centro, usando o mapa da enchente). `castelo.gd` usa isso
para interpolar o fundo entre o cinza do dia e o breu das salas fechadas.

Um pátio no meio do castelo é a céu aberto e **mesmo assim não tem horizonte**: o que há além da
muralha dele é outra muralha. Pintar aquele fundo de cinza é dizer que há campo lá fora. De preto,
o jogador sente que foi se entranhando na terra. Custa zero, porque não há nada a desenhar.

Valores atuais: ponte/becos/cocheira 0,00 · pátio de entrada 0,16 · vila 0,22 · mercado 0,43 ·
horta 0,90 · pátio de armas 1,00.

---

## 4. Ambientação com assets

### 4.1 Onde estão os assets prontos

```
assets/proc/objetos/     34 .res   barril, caixote, cerca, guarda-corpo, barricada, carroça,
                                   roda, poço, tábuas, viga, lápide, túmulo, forca, gaiola,
                                   estaca, pelourinho, pira, braseiro, paliçada
assets/proc/vegetacao/   14 .res   árvore morta, retorcida, viva, dos enforcados, arbusto,
                                   arbusto seco, toco
assets/proc/pedras/      15 .res   pedra, fragmento, entulho, rocha
assets/proc/casas/       17 .res   casebre (7 variantes), taverna, casa estreita/larga/em L/com
                                   anexo/torre/abandonada, ruína (2), capela
assets/proc/muralhas/     5 .res   muro, muro arruinado, torre quadrada/redonda, portão
```

O jogo só **lê** esses arquivos. Nada é gerado em tempo de execução.

### 4.2 Como nasce um asset novo

1. **Escreva o gerador.** Em `scripts/proc/objeto_*.gd` (madeira, recipientes, carroça, poço,
   entulho, horror, lápide, braseiro, suplício). A função recebe `(q, rng)` e devolve
   `{"partes": P, "col": pontos, "enterro": float}`. `partes` é um dicionário de malhas por
   superfície (`madeira`, `ferro`, `pedra`, `brasa`), e as ferramentas de forma estão em
   `scripts/proc/forma_util.gd` (`tabua`, `viga`, `cilindro`, `solido`, `tubo`, `blob`).
2. **Registre em `scripts/proc/gerador_objeto.gd`**: o nome em `TIPOS`, uma predefinição em
   `predefinicoes()` e um ramo em `_construir()`.
3. **Aprove variantes em `tools/assar_assets.gd`**, na `TABELA`: uma linha por variante, com a seed
   e os parâmetros trocados.
4. **Asse:** `godot --headless --path . --script res://tools/assar_assets.gd`. Imprime nome,
   triângulos, tamanho em metros e se saiu com colisor.
5. **Antes de assar, experimente** em `tools/visualizador_assets.tscn`, que salva no mesmo formato.

Para experimentar texturas e decalques, o caminho é `tools/assar_texturas.gd` (hoje só assa a
máscara, a colônia de musgo e as manchas de sangue — 5 imagens, ~36 s; já foram 93 imagens e 124 s,
e quase tudo virou fórmula).

### 4.3 Como se posiciona (e por quê é à mão)

`scripts/cenario_castelo.gd` é uma **tabela de coordenadas escritas à mão**. Level design é decisão,
não ruído: cada peça está numa coordenada, e mexer nela é mexer no jogo. O gerador procedural foi a
FERRAMENTA que fez as peças; a composição é manual.

```gdscript
{"a": "carroca_01", "x": 17.4, "z": 64.0, "g": 96},   # a = asset, g = giro em Y
{"a": "estaca_01", "x": -10.3, "z": 87.2, "g": 10, "t": 17, "y": -0.12},
```

`t` é o **tombo** (graus em Z) e é o que tira o ar de vitrine: coisa velha não fica em pé reta.

- `CAT` liga asset → pasta. É uma tabela e não um scan de pasta de propósito: se alguém renomear
  uma peça, o cenário tem que quebrar alto em vez de calar e deixar o buraco na cena. Asset novo
  tem que entrar aqui, senão não aparece (só um `push_warning`).
- **No casebre, a seed escolhe a forma**, não só o ruído: sorteia telhado (meia-água, quatro águas,
  duas águas) e se tem puxado. As variantes da vila foram escolhidas numa varredura de 40 seeds.
  O que paga triângulo é o `desgaste`: o mesmo casebre sai com 388 tris a 0,1 e 865 a 0,8.
- **A altura vem do SETOR**, não de um heightmap: no castelo há sala em cima de sala, e
  `Terreno.altura_em` devolveria zero para todas. Fora de setor, vem de `TerrenoCastelo.altura_em`.
- O nó recebe nome começando em `Pedra_` porque é o prefixo que a detecção de parede à frente do
  personagem procura.

### 4.4 As regras de composição

Estão no cabeçalho de `cenario_castelo.gd` e valem para tudo que vier depois:

- **Miolo livre, beirada cheia.** Anda-se no meio; o objeto conta história na borda. Entulho no
  meio da sala não é ambientação, é obstáculo.
- **Coisa alta vai no lado −X / −Z.** A câmera olha do +X/+Z: o que é alto desse lado tapa o
  jogador. Desde a vila a janela abre também os assets do castelo (4.6), então nada esconde Aldric
  para sempre — mas janela aberta é tela pontilhada. A regra continua valendo; a vila é a exceção
  que a janela tornou possível.
- **Um marco de silhueta por setor**, para o jogador saber onde está na quinta morte sem ler o
  nome: a gaiola na ponte, o fogo na barbacã, a árvore morta no pátio.
- **Nada sozinho.** Peça solta parece colocada; em grupo de três parece largada.
- **O objeto aponta a saída.** A carroça virada para os estábulos diz por onde se vai antes de o
  jogador ver a porta.
- **O vazio é um recurso.** A ponte é rala de propósito: é o contraste com a barbacã apertada que
  faz o pátio respirar depois.

### 4.5 Orçamento de polígonos (medido)

| | triângulos |
| --- | --- |
| cenário (objetos) | 43.203 |
| ↳ dos quais a vila | 8.912 (teto 9.000) |
| castelo (blockout, pernas e manchas) | 6.294 |
| terreno, com os vãos e os arcos da ponte | 4.443 (teto 4.500) |
| Aldric com armadura | 1.716 |
| **total** (sem os famintos) | **55.656** |

O cenário é 78 % da cena. Os mais caros: **árvore morta ~690 tris cada** (13 no campo ≈ 9.000) e
**guarda-corpo ~390 cada** (14 módulos = 5.436). Se for preciso cortar, é aí — não no chão.

**Teto por setor.** A vila tem teto de **9.000** e `tests/vila_test.gd` reprova se passar. Casa é
o item caro: a taverna sozinha custa 1.571, um casebre 290–516. Com 16 casebres e a taverna
sobraram ~1.100 para objetos — por isso a vila tem quatro, cada um onde conta alguma coisa.

### 4.6 A janela pontilhada vale para os assets do castelo

Até a vila, a janela em volta de Aldric só existia em `castelo.gdshader`: parede abria, árvore e
casa não. Numa vila de casas isso esconderia o jogador atrás de qualquer casebre do lado +X/+Z.

- `shaders/asset_janela.gdshader` é o `StandardMaterial3D` de `material_fundido` reescrito à mão
  (triplanar no mundo × cor de vértice sRGB, rugosidade fixa) com as mesmas linhas de janela do
  castelo. `BibliotecaProc.instanciar(asset, true)` usa ele; **só `CenarioCastelo` passa `true`**.
  A praça continua com o material antigo, porque lá quem resolve a oclusão é o esmaecimento por
  alfa de `player.gd`, que só sabe copiar `StandardMaterial3D`.
- **Medido.** Com Aldric longe (janela fechada), padrão × janela dá diferença média de 0,14–1,07/255
  e nenhum pixel acima de 3/255 no pátio e na barbacã — menos que o ruído entre duas rodadas do
  MESMO material (até 2,7/255). GPU: pátio 1,44–1,51 ms → 1,49–1,57; vila 1,16–1,37 → 1,11–1,25.
  Dentro do ruído.
- **Para medir cor, esconda o `CanvasLayer`.** O tilt-shift tem grão: duas fotos iguais diferem em
  ~4/255 em metade dos pixels, e uma comparação feita com ele ligado não prova nada.
- **Achado no caminho:** o esmaecimento de `player.gd` "restaurava" o material pondo `null` na
  superfície. Na praça o material mora na malha, e funcionava; nos assets do castelo ele mora na
  superfície, e a peça ficava SEM material para sempre — a árvore em que Aldric encostava uma vez
  virava branca. Agora ele guarda o que havia e devolve.

### 4.7 Casa encostada em casa — a armadilha da fresta

O colisor da casa é o casco convexo dos volumes, **sem o beiral**, e o beiral passa 0,2–0,5 m dele.
Somado à folga de 0,5 m até a face da parede, **toda casa encostada na muralha deixa 0,7–1,0 m** —
a cápsula (0,7 m) passa, o olho lê parede. E o casco do casebre com puxado **afina nas pontas**: a
junta entre dois deles, que no centro mede 0,5 m, abre 0,99 m na quina. Foi por uma dessas que a
primeira versão da vila deixava cortar o labirinto (percurso de 91 m caía para 74).

Regra: vão entre casas é **beco (≥ 2 m) ou fechado (< 0,7 m)**, e quem decide é o
`tests/vila_test.gd`, nunca a captura.

---

## 5. Blockout: o que o castelo tem de incomum

- **As paredes nascem das DIVISAS**, não dos retângulos. Duas salas vizinhas dividem uma parede de
  2 m, meia de cada lado, em vez de cada uma ter a sua (o que deixava a face de trás à vista).
- **Alturas por lado**, em `setor.gd`: padrão 5 m · `muros` 8 m (muralha) · `parapeito` 1,3 m
  (vê-se por cima) · `beirada` nada (o piso acaba — quem contém o jogador é o cenário).
- **Parede em até três faixas verticais** (inteira / meia / inteira) para encostar na vizinha sem
  deixar degrau quando as alturas diferem.
- **`FOLGA_QUINA = 4 cm`:** nas quinas, a ponta de uma parede avança para dentro da perpendicular.
  Avançando exatamente a espessura, ela cai no MESMO PLANO da face externa da outra. Parando 4 cm
  antes, ela morre dentro da pedra, onde ninguém vê.
- **Quina de pernas tem um dono só.** Entre dois setores de mesma cota cada um contava o outro como
  apoio e nenhum fechava a quina de fora: havia uma fenda de 7 m onde os dois adarves se encontram.
- **Pernas (`_saia`)** para o que está no alto: adarve (7 m), torre (7/14/21), jardim suspenso. O
  blockout só constrói do piso de cada setor para cima, então sem perna eles ficam pendurados. A
  planta é recortada pelos setores mais baixos antes de virar caixa — a torre APOIA no Grande Salão
  onde passa por cima dele, senão a perna atravessaria o teto e viraria uma coluna dentro do salão.

---

## 6. Como conferir — e a armadilha em que eu caí

**A regra: medir, não olhar.** Captura engana; número não. Todos os erros sérios desta fase foram
achados por um verificador descartável de dez linhas, não por inspeção visual.

Ferramentas permanentes:

```
tests/castelo_test.gd        grafo: todo vão tem par, tudo é alcançável, nada se invade
tests/castelo_rampa_test.gd  rampas transponíveis
tests/capture_castelo.gd     planta do mapa + uma foto por setor, na câmera do jogo
tests/terreno_castelo_test.gd fosso, ponte, campo: alcance (não se cai), peças no barranco e teto de tris
tests/capture_fundo.gd       quanto do fundo da tela aparece em cada setor (pinta de magenta e conta)
tests/capture_entrada.gd     entrada, fosso e campo (o campo não é setor, não sai na de cima)
tests/capture_fps.gd         ms por quadro em quatro lugares, com e sem terreno
tests/vila_test.gd           a vila por medida: rota, gargalo, frestas, limites e teto de tris
tests/capture_vila.gd        fotos de pontos escolhidos da vila e o par com/sem janela
```

`vila_test.gd` amostra os colisores de 10 em 10 cm e tira a largura de cada passagem de uma
transformada de distância exata. Três armadilhas em que ele mesmo caiu, e que valem para o
próximo verificador de becos:
1. **Busca binária no limiar acerta o VALOR do gargalo, não o LUGAR**: o caminho que ela devolve
   é um qualquer acima do limiar. O lugar sai de um Dijkstra de max-min que guarda a célula mais
   estreita de cada caminho.
2. **Folga local não é largura.** Perto da quina de uma casa solta a folga é pequena e do outro
   lado não há nada. A largura tem que ser medida de través, batendo dos DOIS lados.
3. **Canto não é passagem.** No canto de dentro entre duas peças a medida de través acha os dois
   lados perto; um vão de verdade tem chão livre ao longo dele por pelo menos meia largura.
Cada correção foi conferida abrindo de propósito uma junta de 1 m e vendo o teste acusar.

Binário que funciona nesta máquina:
`C:\Users\Matheus\Desktop\Godot_v4.7.2-stable_win64_console.exe`

Verificadores descartáveis que valeram a pena escrever (e que vale reescrever quando precisar):
detector de faces coplanares, conferidor de peça dentro de parede, varredura da beirada da ponte
(905 amostras de 10 em 10 cm para provar que não dá para cair), despejo de caixas de colisão.

### A armadilha — leia antes de escrever um detector de z-fighting

O verificador está hoje em `tests/coplanar_test.gd` e é permanente. Mas a primeira versão dele
tinha **três furos**, e por causa deles eu afirmei que o castelo estava limpo quando o chão inteiro
dos setores altos piscava:

1. **Lia as caixas de COLISÃO, não a malha desenhada.** Nem toda geometria visível tem colisor, e a
   colisão é uma aproximação. O detector certo percorre os triângulos do `ArrayMesh`.
2. **Pulava faces horizontais acima de 4,9 m**, porque os topos de parede são pretos dos dois lados
   e não denunciam a briga. Só que o adarve está a 7 m e a torre a 21 — ou seja, a regra tornava o
   detector cego exatamente onde o bug mora.

3. **Tirava a normal do WINDING**, e `Lote.caixa` grava a normal de cada face sem inverter a ordem
   dos vértices do lado negativo. Com isso o FUNDO de uma caixa caía no mesmo grupo que o TOPO de
   outra: falso positivo que me fez perseguir fantasma. A normal tem que vir de `ARRAY_NORMAL`.

Um detector útil não pode ter exceção nenhuma. **Filtre na LEITURA do resultado, nunca na coleta.**

### O que torna uma face coplanar inofensiva

Duas faces no mesmo plano só brigam de forma VISÍVEL se os dois lados pintarem pixels diferentes.
Como tudo aqui é calculado em coordenadas do mundo, **mesmo material = mesmo pixel = briga
invisível**. É por isso que as ~79 quinas coplanares que o castelo sempre teve nunca apareceram, e
é por isso que todas as pernas usam um material só (`muralha/parede`) — que, de quebra, é verdade
na pedra: a base de um castelo é uma massa única de alvenaria.

---

## 7. Em aberto

- ~~Z-fighting no adarve e nas torres~~ — **RESOLVIDO**, e a história está na seção 5.
- **O ramo da torre ainda flutuava** antes das pernas; com elas, ver o item acima.
- **O jogador nasce na ponte**, não no campo. Mudar é uma linha (`CasteloMapa.INICIO`).
- **Grama de verdade não existe** no campo — há musgo nas baixadas e moitas. O nível da praça tem
  tufo de grama em MultiMesh (`scripts/terreno.gd`), que dá para trazer.
- **O cenário é 80 % dos triângulos** (seção 4.5), e ninguém cortou nada ainda.
- **`CenarioCastelo` carrega cada peça com `CACHE_MODE_IGNORE`**: dois casebres iguais são duas
  cópias da malha na memória. Não muda triângulo na tela; muda memória e tempo de carga. A praça
  (`cenario_proc.gd`) já guarda um por nome — dá para fazer igual.
- **A vila tem só quatro objetos** (4.5). Se o teto subir, o que falta é beirada: lenha, barris e
  cercas encostados nas casas, que hoje estão nuas.

---

## 8. O z-fighting dos setores altos — como foi achado e resolvido

Fica registrado porque foram quatro causas encadeadas, e a última só apareceu depois de corrigir
as três primeiras. Medida inicial: **39.392 m² de plano disputado**. Final: **740 m², pior item
3,8 m²**, quase tudo fundo de parede enterrado sob o piso.

1. **A perna nascia em TODO setor.** A condição comparava a cota do piso com a base enterrada da
   perna (−1,6 m), então um setor de piso 0 passava no teste e ganhava uma caixa cujo topo caía
   exatamente em y = 0 — o plano da laje, no castelo inteiro. A comparação tem que ser com o CHÃO.
2. **A borda da LAJE acabava na linha da divisa**, no mesmo plano das faces de parede que nascem
   nessa linha. Em sala plana não briga (as alturas não se cruzam); numa RAMPA a laje é inclinada e
   varre a altura toda — metros de plano disputado, que é por que só as escadas apareciam.
   `RECUO_LAJE = 2 cm` tira a laje da linha.
3. **A perna era MACIÇA.** O topo dela ficava na cota do piso, sob o retângulo inteiro: o chão
   completo de cada setor alto disputando plano (o Salão do Trono sozinho dava 45 × 53 m). A perna
   virou ANEL — quem segura o miolo é a laje; a fundação só carrega as paredes.
4. **O anel não seguia o retângulo**, porque eu pus o retângulo do setor na lista de apoios e
   esqueci de pôr as bordas dele na lista de CORTES: sem corte na borda, o recorte não tinha onde
   seguir. E **vizinho de mesmo nível não contava como apoio** (o filtro era "piso < este"), então
   o anel avançava 1 m por baixo da laje do vizinho. Passou a ser "piso ≤ este".

O que tornou tudo isto difícil de ver: **face coplanar de mesmo material é invisível**, porque o
shader trabalha em coordenadas do mundo e as duas dão o mesmo pixel. O castelo sempre teve milhares
desses pares e ninguém nunca notou — o que ensina a não confiar em "nunca vi, então não tem".
