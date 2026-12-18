# Prompt para o próximo chat — ambientar a Vila dos Casebres

Copie tudo que está entre as linhas de `---` para o chat novo.

---

Você é o executor de **"Cinza e Aço"**, jogo 3D de fantasia medieval sombria em **Godot 4.7.2**, em
`c:\Users\Matheus\medieval`. Câmera **isométrica ortográfica fixa** (olha do lado +X/+Z, giro de
45°, mostra ~26 x 26 m de chão), renderizador **GL Compatibility**, alvo **web**. Eu sou o game
designer e decido o design; você executa.

**Regras da casa, que não se negociam:**
- Código, comentários e identificadores em **pt-BR**, com as constantes reguláveis no topo do
  script. Comentário explica POR QUE, não O QUE.
- **Level design é à mão.** Nada de sorteio em tempo de jogo. O gerador procedural é a FERRAMENTA
  que fabrica a peça; a composição é uma tabela de coordenadas escritas.
- **Meça, não olhe.** Toda afirmação sobre a cena ("não tem z-fight", "está dentro do orçamento")
  tem que vir de um número que você imprimiu.

**Leia primeiro, nesta ordem:**
1. `docs/castelo.md` — seção **4 (Ambientação com assets)** e **4.5 (orçamento medido)**; a seção
   6 e a 8 contam a armadilha do z-fighting, não a repita.
2. O **cabeçalho de `scripts/cenario_castelo.gd`** — as regras de composição estão lá.
3. `scripts/castelo_mapa.gd` — é o documento de level design do castelo (41 setores).

## A TAREFA

Continuar enchendo os setores de assets, **começando pela Vila dos Casebres**. Hoje só os três
primeiros setores estão ambientados (ponte, barbacã, pátio de entrada), mais o campo de fora.

### A vila, com os números na mão

```
nome "vila"  rótulo "Vila dos Casebres"   estilo "rua"
centro x -52, z 68   w 56, d 48   ->  retângulo  x -80..-24   z 44..92
aberto: true     muros (8 m) a OESTE e NORTE; sul e leste levam parede de 5 m
nota do mapa: "labirinto de casebres a céu aberto; muitos inimigos fracos"
vãos:  leste  pos 0, larg 6  ->  x -24,  z 65..71   (vem do Pátio de Entrada)
       norte  pos 0, larg 6  ->  z 44,   x -55..-49 (vai para os Becos)
```

A parede tem 2 m e avança 1 m para dentro do retângulo: nenhuma peça pode ficar fora de
**x -78,5..-25,5 / z 45,5..90,5**. São ~2 x 2 telas de câmera — o jogador nunca vê a vila inteira
de uma vez, e é isso que permite o labirinto.

### O que já existe assado (medido agora, `assets/proc/casas/`)

```
casebre_01            494 tris   8,1 x 5,0 x 5,0 m
capela_01             556 tris   6,8 x 9,3 x 9,3 m
casa_larga_01       1.073 tris   9,8 x 9,6 x 7,9 m
casa_torre_01       1.082 tris   9,5 x 11,0 x 6,0 m
casa_abandonada_01  1.211 tris   8,5 x 9,1 x 8,3 m
casa_com_anexo_01   1.313 tris   9,4 x 9,7 x 10,6 m
casa_em_l_01        1.315 tris   9,9 x 9,7 x 10,0 m
casa_estreita_01    1.339 tris   6,0 x 11,6 x 9,2 m
ruina_02            1.384 tris  10,4 x 9,5 x 10,2 m
ruina_01            1.496 tris  12,1 x 9,8 x 9,6 m
```

Todas com colisor, pivô ~no centro em XZ, superfícies `pedra`/`reboco`/`madeira`/`telha`.
Há também `assets/proc/muralhas/` (muro_reto 344, muro_arruinado 532, torre_quadrada 370,
torre_redonda 282, portao 766), `objetos/` (34), `vegetacao/` (14) e `pedras/` (15).

## OS TRÊS PROBLEMAS QUE VÃO TE MORDER — resolva-os antes de escrever coordenada

**1. A janela pontilhada não vale para asset.** O que deixa ver dentro das salas é um `discard`
Bayer 4x4 em `shaders/castelo.gdshader` (linhas ~539-549), e ele só existe lá. Os assets usam
`StandardMaterial3D` (`BibliotecaProc.MATERIAIS` -> `LevelBuilder.material_fundido`), então
**casa não some**: qualquer casebre do lado +X/+Z do jogador tapa o jogador para sempre. Numa vila
feita de casas isso é o problema central, não um detalhe. Duas saídas, escolha e me diga qual:
  - (a) **Casa é pano de fundo**: só na beirada -X/-Z e do outro lado da parede do setor, e o
    labirinto de verdade se faz com muro/paliçada/cerca, que são baixos. Barato e seguro.
  - (b) **Portar a janela para os assets**: as globais `jogador_mundo` e `revelar_raio` já estão
    registradas em `scripts/castelo.gd:72-78`, então é copiar ~12 linhas para um shader de asset e
    trocar o material em `scripts/proc/biblioteca_proc.gd:91`. Dá vila de verdade e custa um
    `ShaderMaterial` por superfície. Se escolher esta, meça o custo por frame antes e depois.

**2. Orçamento de polígonos.** A cena hoje tem **46.981 triângulos** (cenário 35.875 · castelo
4.884 · terreno 4.506 · Aldric 1.716) e eu já reclamei do peso. Casa custa 494 a 1.496 tris: dez
casas são +11.000, um quarto de tudo o que existe. Antes de encher: me proponha um **teto para a
vila** e cumpra. Se precisar de casa barata, o caminho é assar variantes do preset `casebre`
(494 tris) e não usar `ruina` (1.496) mais de uma vez.

**3. Variedade.** Há **uma só variante por preset**, e fileira de casas iguais vira carimbo na
hora. Asse variantes novas antes de compor: linha nova em `TABELA` de `tools/assar_assets.gd`
(nome, preset, `{"seed": n, ...}`) e rode
`godot --headless --path . --script res://tools/assar_assets.gd`. O preset **`taverna`** existe em
`GeradorCasa.predefinicoes()` e nunca foi assado — numa vila, a taverna é marco de silhueta de
graça.

## Mais três coisas concretas

- **`casas` e `muralhas` não estão em `CenarioCastelo.CAT`.** Sem acrescentá-las, a peça não
  aparece (o construtor só avisa no `push_warning`). `CAT` é tabela à mão de propósito: renomear
  asset tem que quebrar alto.
- **O caminho tem que continuar andável.** Casa tem colisor. Do vão leste (x -24, z 65..71) até o
  vão norte (z 44, x -55..-49) precisa sobrar corredor; o beco apertado é o efeito que eu quero,
  mas 2 m de vão é beco e 0,8 m é parede. Confira por medida, não por captura.
- **A altura vem do SETOR** (`Setor.altura_em`), não de heightmap — no castelo há sala sobre sala.
  Fora de todo setor quem manda é `TerrenoCastelo.altura_em`. O nó de cada peça tem que começar
  com `Pedra_`: é o prefixo que a detecção de parede à frente do personagem procura.

## Como conferir (Godot que funciona nesta máquina)

```
G="/c/Users/Matheus/Desktop/Godot_v4.7.2-stable_win64_console.exe"   # o de Downloads é stub
"$G" --headless --path . --script res://tests/castelo_test.gd        # grafo, alcance, invasão
"$G" --headless --path . --script res://tests/coplanar_test.gd       # z-fighting por medida
"$G" --headless --path . --script res://tests/smoke_test.gd
"$G" --path . --script res://tests/capture_castelo.gd -- <pasta>     # foto de cada setor
```

As capturas precisam de janela. O aviso "ObjectDB instances were leaked" no fim é ruído do
`quit()`. **`coplanar_test.gd` não pode regredir**: hoje está em 739,8 m² com pior par de 3,84 m²,
e ele reprova se algum par isolado passar de 8 m².

## Ordem que eu quero

Vila primeiro. Depois, se eu aprovar: **Becos da Vila** (x -80..-32, z 20..44 — emboscada, estreito)
e **Praça de Mercado** (x -32..32, z -8..40 — a encruzilhada do mapa, arena de chefe, o lugar mais
importante do castelo). Não avance sozinho: termine a vila, me mostre capturas e os números de
triângulo, e espere.

Não mexa no piso, no blockout nem no shader do castelo além do que o item 1 pedir. Aquele chão já
me custou um dia de z-fighting e está resolvido.

---
