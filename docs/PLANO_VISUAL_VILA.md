# Plano visual da Vila Foosha (NPR / cel-shading)

Tudo é gerado por script: rode de novo os geradores no Blender 5.3 e abra o Godot 4.5 para reimportar.

```bash
blender -b --factory-startup -P tools/blender/gerar_foosha.py
```

```bash
blender -b --factory-startup -P tools/blender/gerar_arvores.py
```

## 1. Arquitetura e silhueta das casas (`gerar_foosha.py`)

| O quê | Onde no script | Medidas |
|---|---|---|
| Beirais laterais e frontais | `house()` → `half = w/2 + .47`, `span = d + .80` | 47 cm nos lados, 40 cm nas empenas |
| Caibros aparentes sob o beiral | `house()` → bloco "Caibros aparentes" | 1 caibro a cada ~1,1 m, 12×16 cm |
| Vigas de canto | `house()` (já existentes) | 24×20 cm |
| Molduras 3D salientes nas janelas | `window()` | saltam 13 cm da parede |
| Venezianas abertas (3 cores) | `window(..., shutter)` | viradas 10° para fora |
| Floreiras com flores | `window(..., flowers=True)` | 75% das janelas do térreo |
| Portal fundo + degrau + marquise | `house_details()` | marquise de 1 m com mãos-francesas |
| Chaminés variadas (3 modelos) | `house()` → `tipo = soma(nome) % 3` | pedra, tijolo redondo com chapéu, dupla com potes |
| Rodapé de pedras irregulares | `house_details()` | pedras de 22 a 42 cm, apoiadas no chão real (`chao()`) |
| Arbustos encostados nas paredes | `house_details()` | 3 a 6 por casa, metade com flores |
| Varal de roupas | `house_details()` | nos fundos de 1 a cada 3 casas |

Os detalhes usam um sorteio próprio (`detalhes = random.Random(77)`), então mexer neles não muda o resto da vila.

## 2. Adereços modulares (coleção "07 · Adereços")

As funções `barril`, `caixote`, `pedra`, `tufo` (mato alto), `placa`, `lampiao` e `banco` estão em `gerar_foosha.py`.

- **Ao longo das estradas:** a cada ~4,5 m, a 3–3,8 m do eixo, sorteia mato, pedra com mato, banco ou placa. Uma área só recebe adereço se `livre()` (longe de casas e fora do mar) e `road_distance() > 2.6` (fora da pista).
- **Lampiões:** um a cada ~16 m. As posições vão para `assets/foosha/lampioes.json`, e o Godot acende uma `OmniLight3D` em cada um à noite. O vidro do lampião usa a cor "glass", que o shader da vila faz brilhar.
- **Fachadas e cais:** barris e caixotes empilhados.
- **Barcos atracados:** os botes do cais já existiam e foram mantidos.
- **Colisão:** a malha `Adereços-col` ganha colisão automática pelo sufixo `-col` do importador do Godot. O mato alto fica sem colisão.
- **Pintura e contorno:** todos os adereços usam a mesma pintura por vértice. Por isso recebem o shader toon e o contorno da vila sem configuração extra.

## 3. Iluminação e sombras

- **Hora inicial:** o jogo começa às 16h30 (`Relogio.hora`). O sol baixo e alaranjado deixa sombras longas.
- **Sombras na vila:**
  - `SHADOW_PARALLEL_4_SPLITS`, com distância de 180 m e `blend_splits` para não haver cortes entre as faixas;
  - o fade começa em 75%.
  - A cena do navio mantém a configuração própria.
- **Sombra azulada:**
  - O `light()` de `solo_foosha.gdshader` e de `folhagem_anime.gdshader` troca a sombra pelo `tom_da_sombra` (azul-arroxeado) numa faixa dura.
  - A luz ambiente do `Relogio` é azulada.
  - Por isso nenhuma sombra fica preta ou cinza.

## 4. Copas anime (`gerar_arvores.py` + `folhagem_anime.gdshader`)

### Blender

1. **Textura de folhas** (`textura_folhas`): atlas 2×2 de tufos com ~70 folhas pintadas em três tons chapados, com a luz no alto e traço na borda. A textura é em tons de cinza; quem dá a cor é o shader.
2. **Tufos:** ~18 por árvore, nas pontas dos galhos, cada um com 24 cartões de 1 a 1,5 m espalhados pela superfície de uma esfera.
3. **Normais personalizadas:** cada vértice recebe 80% da normal do elipsoide liso que envolve a copa e 20% da normal do próprio tufo (`normals_split_custom_set`). É o mesmo efeito do modificador *Data Transfer* com uma esfera, só que feito em código.
4. **Exportação:**
   - formato glTF/GLB, com as normais exportadas (padrão);
   - superfície 0 = casca e superfície 1 = folhas, já que o `arvores.gd` troca os materiais por índice.

### Godot

- **Degradê vertical:**
  - `cor_base`: esmeralda azulado;
  - `cor_meio`;
  - `cor_topo`: verde-limão;
  - a altura vai de `base_da_copa` a `topo_da_copa`.
- **Luz:** toon em duas faixas com `tom_da_sombra`, mais translucidez (`BACKLIGHT`).
- **Vento:** balanço lento da copa inteira (`vento`, `rajada`) mais um tremor das folhas. Cresce com a altura ao quadrado, então o tronco fica parado.

## Para modelar à mão (sem o script)

1. **Escala e eixos:** 1 unidade = 1 m, Z para cima.
2. **Materiais:**
   - pinte com cor por vértice (atributo "Pintura") e use um único material;
   - no Godot, `foosha_village.gd` aplica `solo_foosha.gdshader` e o contorno (`contorno.gdshader`, como next pass).
3. **Colisão:** termine o nome do objeto com `-col`.
4. **Faces:** normais para fora, sem faces duplicadas. O contorno de casco invertido precisa de normais coerentes.
5. **Cores das janelas:** use exatamente a cor "glass" (`#528997`) para as janelas acenderem à noite.
6. **Exportação:** `File › Export › glTF 2.0`, formato GLB:
   - Include: *Selected Objects*;
   - Data: *Normals*, *Vertex Colors (Active)*;
   - sem animações.
