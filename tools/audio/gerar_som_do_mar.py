"""Sintetiza os sons do mar em loops sem emenda (só numpy, sem downloads).

  python3 tools/audio/gerar_som_do_mar.py

Saídas em godot/assets/audio/:
  mar_aberto.wav  marulho grave em alto-mar (casco e ondas largas)
  praia.wav       ondas quebrando na areia, com espuma chiando ao recuar
Todo filtro é feito por FFT circular, então o fim emenda com o começo.
"""
import wave
from pathlib import Path

import numpy as np

TAXA = 22050
OUT = Path(__file__).resolve().parents[2] / "godot/assets/audio"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(7)


def ruido_filtrado(n, f_baixa, f_alta, inclinacao=-1.0):
    """Ruído com espectro 1/f^inclinação entre duas frequências (circular)."""
    espectro = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / TAXA)
    ganho = np.where(f > 0, (np.maximum(f, 1) / 100.0) ** (inclinacao / 2), 0)
    ganho *= 1 / (1 + (f_baixa / np.maximum(f, 1e-3)) ** 4) / (1 + (f / f_alta) ** 4)
    sinal = np.fft.irfft(espectro * ganho, n)
    return sinal / np.max(np.abs(sinal))


def periodico(n, periodos, fases):
    """Soma de senos que completam um número inteiro de ciclos no loop."""
    t = np.arange(n) / n
    return sum(np.sin(2 * np.pi * k * t + p) for k, p in zip(periodos, fases)) / len(periodos)


def salvar(nome, sinal):
    sinal = sinal / np.max(np.abs(sinal)) * 0.85
    with wave.open(str(OUT / nome), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(TAXA)
        w.writeframes((sinal * 32767).astype("<i2").tobytes())
    print("salvo", OUT / nome)


def estereo(esq, dir_):
    return np.stack([esq, dir_], 1).ravel()


# Alto-mar: 24 s, marulho grave + chiado leve que sobe e desce com as ondas.
n = TAXA * 24
canais = []
for lado in range(2):
    grave = ruido_filtrado(n, 30, 420, -1.6)
    chiado = ruido_filtrado(n, 300, 3800, -0.6)
    onda = 0.5 + 0.5 * periodico(n, [3, 5, 7], rng.uniform(0, 6.3, 3))   # ~5-8 s por onda
    canais.append(grave * (0.55 + 0.45 * onda) + chiado * 0.35 * onda ** 2)
salvar("mar_aberto.wav", estereo(*canais))

# Praia: 32 s, 5 ondas quebrando (ataque rápido, espuma que some devagar).
n = TAXA * 32
t = np.arange(n) / TAXA
canais = []
for lado in range(2):
    quebra = ruido_filtrado(n, 90, 5200, -0.9)
    espuma = ruido_filtrado(n, 900, 9000, 0.0)
    fundo = ruido_filtrado(n, 25, 300, -1.8)
    envelope_q = np.zeros(n)
    envelope_e = np.zeros(n)
    for k, inicio in enumerate([0.6, 7.1, 13.4, 19.9, 26.2]):
        for desloc in (-32, 0):                       # repete do outro lado do loop
            d = t - (inicio + desloc + 0.04 * lado)
            ataque = np.clip(d / 0.45, 0, 1) ** 2
            envelope_q += ataque * np.exp(-np.clip(d, 0, None) / (1.2 + 0.2 * k % 2))
            envelope_e += np.clip((d - 0.6) / 1.0, 0, 1) * np.exp(-np.clip(d - 0.6, 0, None) / 3.2)
    canais.append(quebra * envelope_q + espuma * 0.32 * envelope_e + fundo * 0.45)
salvar("praia.wav", estereo(*canais))
