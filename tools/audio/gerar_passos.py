"""Sintetiza passos e aterrissagens por tipo de chão (só numpy).

  python3 tools/audio/gerar_passos.py

Saídas em godot/assets/audio/passos/: <chão>_<n>.wav (4 variações de passo)
e <chão>_queda.wav (aterrissagem), para madeira, terra, grama e areia.
"""
import wave
from pathlib import Path

import numpy as np

TAXA = 44100
OUT = Path(__file__).resolve().parents[2] / "godot/assets/audio/passos"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(11)


def banda(n, f1, f2):
    esp = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / TAXA)
    esp *= 1 / (1 + (f1 / np.maximum(f, 1)) ** 4) / (1 + (f / f2) ** 4)
    s = np.fft.irfft(esp, n)
    return s / (np.max(np.abs(s)) + 1e-9)


def env(n, ataque, queda, atraso=0.0):
    t = np.arange(n) / TAXA - atraso
    return np.clip(t / ataque, 0, 1) * np.exp(-np.clip(t, 0, None) / queda) * (t >= 0)


def salvar(nome, s, ganho=0.9):
    s = s / (np.max(np.abs(s)) + 1e-9) * ganho
    fade = np.minimum(1, (len(s) - np.arange(len(s))) / (0.01 * TAXA))
    with wave.open(str(OUT / nome), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(TAXA)
        w.writeframes((s * fade * 32767).astype("<i2").tobytes())


def madeira(forte=1.0):
    n = int(TAXA * (0.32 + 0.2 * forte))
    t = np.arange(n) / TAXA
    corpo = sum(np.sin(2 * np.pi * f * rng.uniform(.94, 1.06) * t) * a
                for f, a in [(118, 1), (241, .55), (390, .3)]) * env(n, .003, .07 * forte)
    batida = banda(n, 500, 3500) * env(n, .001, .012) * 0.8
    # Calcanhar e ponta do pé: duas batidas próximas.
    segunda = np.roll(corpo * .45 + batida * .5, int(TAXA * rng.uniform(.035, .06)))
    rangido = np.zeros(n)
    if rng.random() < .35:
        f0 = rng.uniform(380, 620)
        rangido = np.sin(2 * np.pi * (f0 * t + 40 * np.sin(2 * np.pi * 9 * t))) * env(n, .03, .12, .05) * .12
    return corpo + batida + segunda + rangido


def terra(forte=1.0):
    n = int(TAXA * (0.26 + 0.2 * forte))
    grao = banda(n, 600, 5000)
    graos = (rng.random(n) < 0.012).astype(float) * rng.uniform(.3, 1, n)
    cliques = np.convolve(graos, np.exp(-np.arange(80) / 12), "same") * banda(n, 1500, 8000)
    baque = banda(n, 60, 400) * env(n, .002, .03 * forte) * 1.2
    return (grao * .55 + cliques * 1.4) * env(n, .004, .07 * forte) + baque


def grama(forte=1.0):
    n = int(TAXA * (0.3 + 0.2 * forte))
    folhas = banda(n, 1800, 9000) * env(n, .03, .09 * forte)
    estalos = (rng.random(n) < 0.004).astype(float)
    estalos = np.convolve(estalos, np.exp(-np.arange(40) / 6), "same") * banda(n, 2500, 9000) * env(n, .01, .1)
    baque = banda(n, 50, 250) * env(n, .004, .03 * forte) * .8
    return folhas * .7 + estalos * .6 + baque


def areia(forte=1.0):
    n = int(TAXA * (0.3 + 0.2 * forte))
    chiado = banda(n, 300, 3500) * env(n, .012, .08 * forte)
    graos = (rng.random(n) < 0.03).astype(float) * rng.uniform(.2, 1, n)
    graos = np.convolve(graos, np.exp(-np.arange(30) / 5), "same") * banda(n, 2000, 7000) * env(n, .01, .09)
    baque = banda(n, 50, 300) * env(n, .006, .035 * forte) * .7
    return chiado * .8 + graos * .5 + baque


for nome, gerar, volume in [("madeira", madeira, .9), ("terra", terra, .7), ("grama", grama, .55), ("areia", areia, .6)]:
    for k in range(4):
        salvar(f"{nome}_{k}.wav", gerar(), volume)
    salvar(f"{nome}_queda.wav", gerar(2.2), min(1.0, volume * 1.25))
    print("passos de", nome)
