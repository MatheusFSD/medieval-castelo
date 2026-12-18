# Proposta: replanejar a planta do castelo

Estudo de planta, ainda não implementado. Os números estão numa grade de 4 m e servem de ponto de
partida para reescrever `scripts/castelo_mapa.gd`; não são definitivos. Os desenhos saem de
`tools/planta/planta.py` (`python3 tools/planta/planta.py` refaz tudo em `docs/planta/`).

---

## 1. O que está errado na planta de hoje

![planta atual](planta/planta_atual.svg)

A arquitetura nova vestiu bem as salas, mas a **planta** por baixo continua sendo a de um jogo
isométrico, desenhada para outro jeito de olhar.

1. **Não há muralha em volta do castelo.**
   - Só o leste (124 m) e o norte (112 m) têm adarve, o caminho no alto da muralha.
   - O oeste e o sul são apenas a parede de fora de cada sala: vila, becos, capela, pomar.
   - Por fora não se lê "muralha", e não há como andar em volta.
2. **O adarve norte passa por cima do Grande Salão.** O pé-direito do salão foi esmagado a 5,15 m,
   e o salão do rei virou um porão de colunas.
3. **A torre de menagem fica fora do anel**, 110 m ao norte da muralha.
   - O lugar mais importante do castelo não é protegido por nada.
   - Ele também não aparece do pátio, porque fica atrás do salão e na mesma altura dele.
4. **As torres são maciças.**
   - As duas da ponte não têm porta.
   - A "torre" da menagem é uma sequência de salas retangulares; de fora não é uma torre.
5. **É tudo plano até o salão.**
   - 25 dos 41 setores estão no nível 0.
   - Da ponte ao salão são 240 m sem subir um degrau.
   - Toda a subida do jogo (de +7 a +21) está concentrada nos quatro lances da torre, no fim.

A causa é uma só: o mapa foi medido para a câmera isométrica.
- A tela mostrava 26 × 26 m de chão.
- As paredes tinham 5 m para se ver por cima.
- O plano era chato para ler a planta de cima.

Em terceira pessoa conta o contrário: silhueta, desnível, linha de visão e o que aparece no
horizonte.

## 2. A ideia: três cercas numa colina

![planta proposta](planta/planta_proposta.svg)

O castelo passa a subir uma colina de sul para norte, em **três cercas** cada vez mais altas,
com a **torre de menagem no cume**, na beira de um penhasco.

| cerca | piso | o que tem |
| --- | --- | --- |
| **Burgo** (cerca de fora) | ±0 a +4 | ponte, barbacã, pátio de entrada, vila, becos, estábulos, cocheira, mercado, horta, capela |
| **Cerca do meio** | +8 | portão interno, pátio de armas, cozinha, armaria |
| **Paço** (cerca de cima) | +16 | grande salão, biblioteca, enfermaria, pomar (+12, num terraço no penhasco oeste) |
| **Torre de menagem** | +16 → +32 | torre, dois lances de escada, patamar, jardim alto (+24), antecâmara, **trono (+32)** |
| **Masmorra**, cavada na colina | −2 a −8 | escada, celas, tortura, criptas (sob a capela), e a subida em caracol até o pomar |

Referências de planta:
- **Carcassonne:** cerca dupla, torres a cada 40–60 m.
- **Château Gaillard:** a menagem na beira do penhasco, cercas encaixadas uma na outra.
- **Krak des Chevaliers:** a cerca de dentro mais alta que a de fora, e por isso visível de fora.
- **Dark Souls** (o Burgo dos Mortos-Vivos e a chegada a Anor Londo):
  - a muralha é o caminho;
  - as torres são portas;
  - o objetivo aparece no horizonte desde o primeiro passo.

![corte](planta/corte.svg)

O corte mostra a diferença:
- **hoje**, o trono fica a +21, atrás de 240 m planos;
- **na proposta**, cada cerca é um degrau de 4 a 8 m, vencido por um portão em rampa ou por uma
  escadaria, e o trono fica a +32, com a cobertura a +54.

Da ponte, a menagem aparece por cima de tudo. É o "lá é onde você vai".

## 3. A muralha

- **Um anel contínuo de cerca de 1,1 km, todo andável.**
  - Fica a +8 no sul.
  - No leste sobe a colina junto com o castelo, até +16; é um adarve em rampa, como a muralha de
    Conwy.
  - No norte chega a +24, onde encontra o patamar da menagem.
  - O oeste desce do pomar (+12) até +8.
- **Oito torres, todas ocas.** Cada uma tem:
  - porta para o adarve dos dois lados;
  - escada em caracol até o pátio;
  - telhado ameado onde se pode subir.
  - Uma torre nunca é parede: é cruzamento.
- **A parte de fora existe.**
  - A muralha cai no fosso com talude: de fora tem de 14 a 18 m, de dentro 8.
  - As torres saem para fora da linha do muro. Do adarve de uma torre se vê a face externa do pano
    seguinte, com seteiras, mata-cães e o fosso embaixo.
  - É assim que a muralha passa a ler como muralha.
- **Duas cercas internas.**
  - A do meio é vencida pelo portão interno.
  - A do paço é vencida pela nova escadaria monumental, entre o pátio de armas e o salão.
  - Cada cerca é mais alta que a de fora; do burgo se vê o paço por cima do muro.

## 4. Mirantes

Cada mirante fica na **entrada de uma área nova**, e de cada um se vê o que já foi percorrido e o
que ainda falta.

| # | onde | altura | o que se vê |
| --- | --- | --- | --- |
| 1 | Ponte (chegada) | 0 | o castelo inteiro em degraus, a menagem no alto |
| 2 | Teto da barbacã | +12 | o burgo: telhados da vila, o mercado, o portão do meio |
| 3 | Torre SE | +14 | o fosso por fora e a muralha leste subindo a colina |
| 4 | Alto da escadaria do paço | +16 | de costas para o salão: pátio de armas, mercado, barbacã, ponte |
| 5 | Pomar morto (terraço no penhasco) | +12 | a vila lá embaixo, o campo de fora, o jardim suspenso lá em cima |
| 6 | Jardim alto | +24 | o panorama: as três cercas, o anel da muralha, o campo |
| 7 | Varanda do trono | +32 | tudo o que foi percorrido, da ponte até aqui |

O tratamento de cada mirante:
- um parapeito baixo, que deixa ver;
- uma moldura (arco ou ameia) que enquadra a vista;
- pouca névoa naquele ponto;
- um lugar parado, sem faminto, onde o jogador quer ficar olhando.

## 5. As salas: as mesmas 41, do tamanho que cada uma precisa

Nenhum dos 41 lugares sai e nenhum muda de nome ou de função. Mudam o tamanho e o nível. O espaço
foi dividido pelo uso: a vila é maior que a biblioteca, e o mercado é a maior praça.

| lugar | hoje (m) | proposta (m) | nível hoje → proposta |
| --- | --- | --- | --- |
| Vila dos Casebres | 56 × 48 | 100 × 68 | 0 → 0 |
| Praça do Mercado | 64 × 48 | 96 × 64 | 0 → +4 |
| Pátio de Armas | 56 × 40 | 88 × 56 | 0 → +8 |
| Grande Salão | 48 × 40 (pé 5,15) | 64 × 68 (pé 16) | 0 → +16 |
| Salão do Trono | 56 × 48 (pé 14) | 88 × 60 (pé 22) | +21 → +32 |
| Capela | 28 × 32 | 44 × 64 | 0 → +4 |
| Enfermaria | 36 × 32 | 52 × 56 | 0 → +16 |
| Biblioteca | 32 × 32 | 48 × 50 | 0 → +16 |
| Jardim Alto | 40 × 40 | 64 × 56 | +14 → +24 |
| Pomar Morto | 40 × 32 | 52 × 60 | 0 → +12 |

No total, o piso passa de 38,7 mil m² para 89 mil m² (× 2,3). A caixa do castelo vai de
280 × 392 m para cerca de 350 × 560 m. Da ponte ao trono são uns 650 m de percurso: 3 minutos
andando, 2 correndo.

**A ambientação que deu certo fica igual.**
- A luz de cada setor continua como está: o verde e o vermelho da enfermaria, as criptas.
- Ela mora em `CasteloMapa` e é independente da planta.

**Circulação nova** (não é sala, é caminho; contorno vermelho na planta):
- os três trechos de adarve que faltam: sul-oeste, sul-leste e oeste;
- a escadaria do paço;
- as oito torres.

Isso dá 4 setores + 8 torres além dos 41 lugares.

## 6. Percurso e atalhos

- **Caminho principal:** ponte → barbacã → pátio de entrada → vila → becos (sobem para +4) →
  mercado → portão interno (sobe para +8) → pátio de armas → escadaria (sobe para +16) → salão →
  torre → patamar → antecâmara → trono.
  - Biblioteca, enfermaria, capela, cozinha e armaria são desvios a partir dos pátios.
- **Atalhos**, que fecham o mapa em anéis como em Dark Souls:
  1. **Cocheira ↔ adarve leste** (já existe): a muralha devolve o jogador perto da entrada.
  2. **Masmorra → pomar → biblioteca** (já existe). Fica melhor: uma escada em caracol de 14 m dentro
     da rocha, saindo no terraço do penhasco.
  3. **Novo: o anel da muralha chega à menagem.** O adarve norte (+24) entra no patamar. Quem fez a
     muralha toda tem um segundo caminho até o trono, sem passar pelo salão.
  4. **Novo: cada torre liga o adarve ao pátio de baixo.** São pequenos atalhos em toda a volta.

## 7. O que custa (honestamente)

| frente | trabalho | quem faz |
| --- | --- | --- |
| Mapa | reescrever `castelo_mapa.gd` com as coordenadas novas; `castelo_test` confere portas e alcance | código |
| Terreno | a colina, o penhasco norte e o fosso em volta do anel novo (`tools/terreno`, Blender) | Blender |
| Arquitetura | regera sozinha a partir do mapa; módulos novos: torre oca com escada em caracol, muro de arrimo entre níveis, adarve em rampa, varanda/parapeito de mirante, coroa da menagem | Blender |
| Cenário | **o maior trabalho manual**: as posições dos objetos (`cenario_castelo.gd`) são escritas à mão e todas mudam de lugar | código |
| Famintos e armadura | lista de onde cada faminto espera e onde cada peça cai | código |
| Desempenho | os mirantes são, por definição, as piores vistas | código |

Sobre o desempenho:
- **LOD de longe.** Cada setor precisa de uma casca simplificada para além de uns 150 m, que não
  existe hoje.
- **Névoa.** Precisa ser ajustada para a silhueta da menagem ler de longe sem que o castelo inteiro
  entre na tela com todo o detalhe.
- **Meta mantida:** 200 mil triângulos visíveis no pior mirante.

Ordem sugerida, cada etapa jogável:
1. mapa novo em blockout, com testes;
2. colina e penhasco;
3. arquitetura e módulos novos;
4. cenário reposicionado;
5. mirantes e desempenho.

## 8. Decisões que são suas

1. **Circulação nova além dos 41 lugares** (4 setores + 8 torres). Recomendo que sim: sem ela não
   existe muralha contínua nem torre que se atravessa.
2. **Tamanho:** cerca de 350 × 560 m, com 2,3 vezes o piso de hoje.
3. **Entrada da menagem:** pelo salão (novo) e também pelo anel da muralha (o atalho 3).
4. **Ordem:** começar pelo mapa em blockout, que dá para jogar e testar antes de qualquer arte.
