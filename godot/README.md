# Navio interativo · pintura de referência

## Testar no Godot 4

Importe `project.godot` e pressione **F5**. O passeio começa no cais.
Atravesse a passarela, vire à direita no convés e aponte para a porta
dupla da cabine. Pressione **E** para abrir e entre. A segunda porta,
no fundo da cabine, dá acesso ao depósito.

- **WASD** ou setas para andar e **mouse** para olhar.
- **E** para abrir ou fechar a porta em foco. Afaste-se da passagem para fechar.
- **R** para voltar ao cais. **Esc** libera o mouse e um clique retoma o passeio.

A cena independente de teste mantém o navio ancorado. O modelo está em
`assets/navio.glb`, com colisões simplificadas para as áreas percorríveis.
Em `navio_interativo.tscn`, os nós `PortaCabine` e `PortaDeposito` controlam as dobradiças.

## Editar no Blender

O arquivo `navio-pintado.blend`, entregue à parte, contém o casco recortado,
a cabine, o depósito, a passarela e os pivôs das três folhas de porta.
Na coleção **03 Portas com dobradiças**, selecione uma dobradiça e gire no eixo Z.
O quadro **1** mostra as portas fechadas e o quadro **30** mostra as portas abertas.

## Velas ao vento

No Godot, selecione **VentoDasVelas** para editar o vetor `vento_mundo`,
a intensidade e a velocidade das rajadas. O vetor usa as coordenadas do mundo.
A intensidade zero deixa o pano em repouso. No Blender, as propriedades
personalizadas da cena **Força do vento**, **Velocidade das rajadas** e
**Direção do vento** controlam a mesma deformação. Pressione **Espaço** na
linha do tempo para ver as velas reagirem.

## Jardim do convés

Atravesse a passarela e desça a escada lateral do convés superior.
No gramado central, as folhas têm volume próprio e as jardineiras
possuem colisão. O corredor entre elas liga as escadas à área do
mastro. O terraço acima da cabine tem mais duas tangerineiras.
Selecione **JardimDoConves** para localizar o modelo do jardim na cena.

## Observação submarina

No passeio pelo navio, pressione **V** para ativar a câmera submersa.
Use a roda do mouse para subir ou descer ao longo do talude. **V** ou
**Esc** retorna ao navio. A câmera chega a **94 m** de profundidade,
com o fundo a **100 m** no trecho mais profundo. A observação muda a
câmera; o personagem fica no local onde estava no convés.

## Estilo anime

O nó **PinturaAnime** aplica sombras em faixas sobre as cores e texturas
importadas do navio e do jardim. `tinta_anime.gdshader` controla as bandas
da luz e a linha sutil do casco e das velas.
O material do mar combina ondas de direções diferentes, reflexos suaves e espuma irregular junto ao casco.
A cor vai do turquesa perto do navio ao azul profundo no horizonte, com manchas
aleatórias de verde-água e de azul escuro, rede de luz branca, cristas brancas
e o caminho de sol com cintilações. Em `agua.gdshader`, ajuste `contraste`,
`brilho_da_rede`, `cristas_brancas` e `brilho_do_sol`.

O céu usa um panorama de nuvens com sombras azuladas e um horizonte luminoso.
Para ajustar as cores ou girar o panorama, selecione **Ambiente** e abra
**Environment → Sky → Sky Material → Shader Parameters**.
No Blender, a textura do panorama está empacotada na cena e pode ser editada
pelo material de **Mundo** no Editor de Sombreamento.

## Navegar com o Thousand Sunny

Entre na cabine e aproxime-se da mesa de navegação. Pressione **E** para
assumir o leme. A passarela é recolhida assim que o navio começa a andar.

- **W/S** sobem ou baixam as velas (recolhidas, meia vela, vela cheia e toda a força).
- **A/D** giram o leme. A curva fica mais fechada com mais velocidade.
- **Mouse** gira a câmera e a **roda** aproxima ou afasta.
- **E** larga o leme para andar pelo convés com o navio em movimento.
- Perto do porto, pare o navio e pressione **F** para atracar.
- **Foosha Village** é uma ilha a cerca de 400 m à frente da proa. O painel
  mostra a distância. Chegando ao cais da vila, reduza a vela e pressione
  **F** para desembarcar. Na volta, o navio continua ancorado na ilha.
- O mar tem um marulho de ondas longas (função `marulho()` em `agua.gdshader`).
  O navio mede essas ondas na proa, na popa e nas bordas (`altura_do_marulho()`
  em `navegacao.gd`) e sobe, desce e balança junto com elas, aderna nas
  curvas e levanta borrifos na proa e nas laterais quando corre ou mergulha. Quem está no convés acompanha o movimento.

O navio fica na origem da cena e o mundo se move ao redor dele.
`navegacao.gd` desloca o mar (`origem_mar` e `rumo_mar` em `agua.gdshader`),
gira o céu, o sol e o vento e move o nó **Porto**, que guarda o cais e o
fundo do mar. O parâmetro `rastro` controla a espuma atrás da popa.

## Foosha Village

No cais do Thousand Sunny, pressione **F** para viajar a Foosha Village.
A estrada liga o cais às casas, aos pastos e aos moinhos. Para voltar,
pressione **F** junto ao ponto de chegada no cais da vila.

Abra [foosha_village.tscn](foosha_village.tscn) com **F6** para testar
o mapa diretamente. O arquivo [foosha-village.blend](../blender/foosha-village.blend)
contém o cenário por coleções e duas câmeras, uma na estrada e outra sobre o porto.
O exportador [gerar_foosha.py](../tools/blender/gerar_foosha.py) recria o cenário
a partir do código e gera o GLB usado pelo Godot.

### Árvores

As árvores da vila são geradas por [gerar_arvores.py](../tools/blender/gerar_arvores.py):
tronco com raízes, galhos em três níveis, casca texturizada e copas de
cartões com folhas recortadas. `arvores.gd` planta as quatro variações nas
posições de `assets/foosha/arvores.json`, com colisão nos troncos.

### Grama

O terreno usa a textura pintada `assets/foosha/grama.png`, gerada por
[gerar_grama.py](../tools/blender/gerar_grama.py). O tom do mapa (prados mais
claros ou mais escuros) tinge a textura. `escala_grama` controla o tamanho.

### Luffy em Foosha Village

Na vila, **WASD** move o Luffy e o **mouse** controla a câmera em terceira
pessoa. Segure **Shift** para correr. A caminhada, a corrida e o repouso
alternam conforme a velocidade.

O [GLB do Luffy](assets/luffy-novo.glb) inclui o rig Mixamo de 65 ossos, os
sete clipes do modelo recebido, as ações adaptadas e os alvos para piscada,
boca e respiração. A [cena editável](../blender/luffy-novo.blend) contém
o rig, as texturas empacotadas e as ações para edição no Blender.

### Grama de Foosha Village

As lâminas da relva usam cores por vértice e se curvam em rajadas, com as
raízes fixas. No Blender, pressione **Espaço** para ver o vento animado.
No Godot, o shader `assets/foosha/relva.gdshader` controla a flexão.

[Imagem da relva](../docs/relva-na-estrada.png) · [Vídeo do vento](../docs/relva-ao-vento.mp4)

## Dia e noite

O autoload `relogio.gd` (nó **Relogio**) guarda a hora entre as cenas e move
o sol e a lua, a luz ambiente, a névoa e o brilho. Um dia completo dura
16 minutos (`minutos_por_dia`). Segure **T** para acelerar o tempo e pressione **F12** para salvar um print (pasta `prints` dos dados do usuário do Godot, o caminho aparece na tela); o
relógio aparece no canto superior direito, junto com a maré e o estado do mar.

A **maré** sobe e desce cerca de 0,9 m duas vezes por dia (`amplitude_da_mare`).
O **estado do mar** muda devagar ao acaso entre calmaria, mar normal e mar
agitado: as ondas, as cristas brancas e o balanço do navio acompanham.

Os shaders leem as variáveis globais de `project.godot` (`noite`,
`crepusculo`, `luz_do_dia`, `direcao_do_sol`, `direcao_da_lua`...).
O céu desenha o pôr do sol, as estrelas que cintilam, a Via Láctea, a lua
com halo e nuvens prateadas pelo luar. O mar ganha o caminho de luar, e as
janelas e os lampiões de Foosha Village acendem à noite (grupo `acende_a_noite`).

## Água NPR (profundidade e espuma)

`agua.gdshader` lê a textura de profundidade (funciona no Compatibility e no Forward+):
- **Água rasa** (`cor_rasa`, `distancia_rasa`): fica turquesa clara perto da areia e das pedras.
- **Espuma de contato** (`espuma_borda`, `espuma_corte`, `linhas_*`): faixa branca em volta de estacas, costa e casco, com linhas que pulsam.
- **Disco do sol** (`disco_do_sol`): reflexo toon do sol na água.
- **Cáusticas** (`causticas`, `escala_causticas`): rede de luz celular na água rasa.
- **Faíscas** (`limiar_faiscas`, `intensidade_faiscas`): pontinhos duros de sol por micro-ondulação.

Terreno (`solo_foosha.gdshader`): a borda entre areia e grama é um corte anime com tufos (`corte_grama`, `ruido_tufos`), sem degradê borrado.

## Visual toon da vila

- `solo_foosha.gdshader`: sombra azul-arroxeada em faixa dura (`tom_da_sombra`, `limiar_da_sombra`), variação de tom no mundo contra repetição (`variacao_de_cor`) e luz de borda (`luz_de_borda`).
- `contorno.gdshader`: contorno anime (casco invertido) nas casas, cais e pedras, como next_pass; o terreno fica sem contorno.
- `Relogio`: saturação 1.1 de dia e contraste 1.06 no Environment.

## Vacas

`vacas.gd` espalha `assets/vaca.glb` pelos pastos (`assets/foosha/vacas.json`, escolhidos por `gerar_foosha.py`) e anima os ossos: cabeça baixa mastigando, às vezes levanta e olha em volta, rabo balançando.
O modelo original usava compressão meshopt, que o Godot não lê; foi descomprimido e reduzido para ~16 mil triângulos no Blender.

## Grama anime

- `relva.gdshader`: base com a cor média da grama do terreno (`cor_base`), degradê até `cor_ponta`, normal para cima (funde com o chão), luz toon com sombra azulada, sem especular.
- Vento: `vento_ruido.tres` (FastNoiseLite Simplex Smooth, seamless, freq. 0.015) no espaço do mundo; curva só nas pontas (altura²) e faixas claras (`cor_rajada`) quando a rajada passa.
- A grama não projeta sombra (`cast_shadow = OFF`), só recebe.
- Lâminas (`gerar_foosha.py`): mais largas, 4 segmentos e ponta arredondada; baixas no pasto aberto e mais altas na beira das estradas e das casas.

## Bar

`tools/blender/editar_bar.py` prepara o modelo do bar: fachada virada para -Y, ~14 m de largura, origem no chão, malha reduzida, alicerce de pedra com degraus e caixa de colisão (`Bar-colonly`). Saída: `assets/foosha/bar.glb` (cena editável em `blender/bar.blend`).
`gerar_foosha.py` escolhe um terreno livre na beira da estrada principal (`assets/foosha/bar.json`) e reserva a área; `bar.gd` coloca o bar e acende uma luz quente na porta à noite.

## Ilha expandida

`gerar_foosha.py` tem `E = 1.5`: estradas, casas, moinhos, cercas, costa, morros, árvores e pastos ficam 1,5x mais espaçados (os objetos mantêm o tamanho). O cais anda `CAIS = 36` m para a nova costa; `ilha_foosha.gd` (raio da costa e ancoradouro) e o ponto de chegada do visitante foram ajustados.
A grama virou MultiMesh (`grama.gd` + `assets/foosha/grama_tufos.bin`), o que tirou ~85 MB do `vila.glb`.

## Som do mar

`tools/audio/gerar_som_do_mar.py` sintetiza dois loops sem emenda em `assets/audio/` (`mar_aberto.wav`, `praia.wav`).
O autoload `SomDoMar` (`som_do_mar.gd`) toca os dois: no navio o marulho cresce com o mar agitado e a arrebentação cresce perto da costa de Foosha; na vila, as ondas da praia aumentam conforme o visitante se aproxima da costa.
Para trocar por gravações reais, substitua os dois `.wav` (mesmos nomes).

## Passos

`passos.gd` (filho do visitante, criado por `passeio.gd`) toca um passo a cada ~0,7 m (1,25 m correndo) e um som de aterrissagem depois de uma queda.
O chão vem de um raio para baixo: no terreno de Foosha, `assets/foosha/solo.bin` (gerado por `gerar_foosha.py`) diz se é grama, terra da estrada ou areia; convés, cais, casas e bar soam como madeira.
Sons sintetizados por `tools/audio/gerar_passos.py` (4 variações por chão, com altura sorteada para não repetir).
