"""Gera a textura de grama pintada de Foosha Village (repetível sem emenda).

Na raiz do projeto: blender -b --factory-startup -P tools/blender/gerar_grama.py

Milhares de lâminas pontudas, inclinadas na mesma direção, desenhadas de
trás para a frente: base escura, ponta clara e um realce na borda iluminada.
Saída: godot/assets/foosha/grama.png
"""
import math
import random
from pathlib import Path

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SAIDA = ROOT / "godot/assets/foosha/grama.png"
TAMANHO = 1024

rng = random.Random(23)
img = np.zeros((TAMANHO, TAMANHO, 3))
img[:] = (0.10, 0.30, 0.04)                       # fundo: sombra entre as folhas

escuro = np.array([0.13, 0.36, 0.05])
medio = np.array([0.30, 0.58, 0.10])
claro = np.array([0.55, 0.78, 0.18])
brilho = np.array([0.72, 0.88, 0.32])


def lamina(cx, cy, comp, larg, ang, curva, tom):
    """Desenha uma lâmina; repete nas bordas para a textura emendar."""
    caixa = int(comp + larg) + 4
    for ox in (-TAMANHO, 0, TAMANHO):
        for oy in (-TAMANHO, 0, TAMANHO):
            x0, y0 = cx + ox, cy + oy
            xa, xb = max(int(x0 - caixa), 0), min(int(x0 + caixa), TAMANHO)
            ya, yb = max(int(y0 - caixa), 0), min(int(y0 + caixa), TAMANHO)
            if xa >= xb or ya >= yb:
                continue
            yy, xx = np.mgrid[ya:yb, xa:xb].astype(float)
            dx, dy = xx - x0, yy - y0
            # Eixo da lâmina (da base para a ponta) e distância lateral.
            u = (dx * math.cos(ang) + dy * math.sin(ang)) / comp
            v = -dx * math.sin(ang) + dy * math.cos(ang)
            v = v - curva * comp * np.clip(u, 0, 1) ** 2        # curvatura
            meia = larg * (1 - np.clip(u, 0, 1)) ** 0.9 * np.clip(u * 6, 0, 1) ** 0.3
            dentro = (u > 0) & (u < 1) & (np.abs(v) < meia)
            if not dentro.any():
                continue
            t = np.clip(u, 0, 1)
            cor = escuro + (medio - escuro) * np.clip(t * 1.6, 0, 1)[..., None]
            cor = cor + (claro - cor) * np.clip((t - 0.45) * 1.8, 0, 1)[..., None]
            lado = v / (meia + 1e-6)                            # -1 sombra, +1 luz
            cor = cor + (brilho - cor) * (np.clip(lado - 0.35, 0, 1) * 0.9 * t)[..., None]
            cor = cor * (0.78 + 0.22 * np.clip(lado * 0.5 + 0.5, 0, 1))[..., None]
            nervura = np.exp(-(v / (meia * 0.12 + 0.6)) ** 2) * 0.10 * t
            cor = (cor * tom + nervura[..., None])
            bloco = img[ya:yb, xa:xb]
            bloco[dentro] = np.clip(cor[dentro], 0, 1)


# Camadas de trás para a frente, as últimas mais claras e maiores.
camadas = 7
for camada in range(camadas):
    frente = camada / (camadas - 1)
    for _ in range(420):
        cx, cy = rng.uniform(0, TAMANHO), rng.uniform(0, TAMANHO)
        comp = rng.uniform(70, 150) * (0.8 + 0.4 * frente)
        larg = rng.uniform(9, 17) * (0.85 + 0.3 * frente)
        ang = math.radians(rng.uniform(-128, -100))             # pontas para cima-direita
        curva = rng.uniform(-0.08, 0.25)
        tom = rng.uniform(0.78, 1.05) * (0.80 + 0.25 * frente)
        lamina(cx, cy, comp, larg, ang, curva, tom)

imagem = bpy.data.images.new("grama", TAMANHO, TAMANHO, alpha=False)
rgba = np.concatenate([img, np.ones((TAMANHO, TAMANHO, 1))], -1)
imagem.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())
imagem.filepath_raw = str(SAIDA)
imagem.file_format = "PNG"
imagem.save()
print("Grama salva em", SAIDA, flush=True)
