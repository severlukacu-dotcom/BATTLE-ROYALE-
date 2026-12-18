"""Synthesize the game's original weapon and mechanical Foley cues.

The source is deterministic noise, resonators and simple reflections. It does
not use recordings. Rebuild with Python 3 and NumPy.
"""
from pathlib import Path
import wave

import numpy as np

RATE = 44100
ROOT = Path(__file__).resolve().parents[2] / "SurvivalBattleRoyale" / "Audio" / "Sounds"

# Duration, crack, low weight, decay and two resonators for each fictional item.
WEAPONS = {
    "rifle": (0.46, 0.84, 0.61, 0.11, (124, 206)),
    "sniper": (0.76, 0.86, 0.89, 0.21, (84, 147)),
    "smg": (0.34, 0.77, 0.49, 0.07, (162, 275)),
    "shotgun": (0.63, 0.66, 0.93, 0.19, (72, 143)),
    "pistol": (0.40, 0.94, 0.42, 0.08, (144, 238)),
}


def timeline(length):
    return np.arange(round(length * RATE)) / RATE


def colored(rng, count, lower, upper):
    f = np.fft.rfftfreq(count, 1 / RATE)
    band = (f / (f + lower)) ** 2 / (1 + (f / upper) ** 4)
    output = np.fft.irfft(np.fft.rfft(rng.normal(size=count)) * band, count)
    return output / max(np.std(output), 1e-6)


def pulse(t, onset, attack, decay):
    elapsed = np.maximum(0, t-onset)
    return (1 - np.exp(-elapsed / attack)) * np.exp(-elapsed / decay)


def trail(signal, delay, volume):
    offset = int(delay*RATE)
    result = np.zeros_like(signal)
    result[offset:] = signal[:len(signal)-offset] * volume
    return result


def lowpass(signal, top):
    f = np.fft.rfftfreq(len(signal), 1 / RATE)
    return np.fft.irfft(np.fft.rfft(signal)/(1+(f/top)**5), len(signal))


def make_shot(style, seed, distant):
    length, bite, weight, decay, resonances = WEAPONS[style]
    t = timeline(length + (0.16 if distant else 0))
    rng = np.random.default_rng(seed)
    crack = colored(rng, len(t), 440, 7700)
    mid = colored(rng, len(t), 190, 3600)
    low = colored(rng, len(t), 42, 570)
    grit = colored(rng, len(t), 2200, 8400)
    body = pulse(t, 0.0015, 0.0020, 0.035+decay*0.11)
    wavelet = sum(np.sin(2*np.pi*hz*t*(1-0.15*t)) / (1+idx*.73)
                  for idx, hz in enumerate(resonances))
    direct = bite*.61*crack*pulse(t, 0, 0.00019, 0.0030+decay*.016)
    direct += mid*.29*pulse(t, 0.002, 0.0007, 0.018)
    direct += weight * body * (.34*wavelet + .52*low)
    direct += grit*.088*pulse(t, 0.041 if style != "sniper" else 0.073, 0.0015, 0.018)
    air = colored(rng, len(t), 104, 2900) * pulse(t, 0.021, 0.009, decay*.67) * .070
    delayed = lowpass(direct, 1860 if distant else 3300)
    reflections = sum(trail(delayed, delay, gain) for delay, gain in (
        (0.034, .16), (.076, .12), (.119, .082), (.166, .058), (.239, .036)
    ))
    if distant:
        return lowpass(direct * .62 + air * 1.5 + reflections * 1.67, 1760)
    return direct + air + reflections


def make_reload(length, phases, seed):
    t = timeline(length)
    rng = np.random.default_rng(seed)
    scrape = colored(rng, len(t), 240, 4200)
    metal = colored(rng, len(t), 1180, 6700)
    output = np.zeros_like(t)
    for phase, volume, sustain in phases:
        onset = length * phase
        resonance = 385 + rng.uniform(0, 310)
        ring = np.sin(2*np.pi*resonance*np.maximum(0, t-onset))
        output += volume*(.48*metal+.32*ring)*pulse(t,onset,.0008,sustain)
        output += .14*volume*scrape*pulse(t,max(0,onset-.026),.008,.029)
    return output


def save(name, samples, peak):
    samples = np.tanh(samples * 1.55)
    samples *= peak / max(np.max(np.abs(samples)), 0.001)
    count = min(len(samples), round(.028*RATE))
    samples[-count:] *= np.linspace(1, 0, count)
    with wave.open(str(ROOT / f"{name}.wav"), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(np.asarray(samples * 32767, dtype="<i2").tobytes())


if __name__ == "__main__":
    for number, name in enumerate(WEAPONS):
        base_seed = 1317 + 149*number
        save(name, make_shot(name, base_seed, False), .85)
        save(name+"_alt", make_shot(name, base_seed+31, False), .85)
        save(name+"_distant", make_shot(name, base_seed+93, True), .76)
    save("reload", make_reload(1.47, [(.15,.36,.022), (.27,.64,.027), (.56,.43,.020),
                                     (.72,.81,.034), (.82,.63,.029), (.93,.28,.041)], 381), .66)
    save("reload_sniper", make_reload(2.07, [(.14,.38,.032), (.31,.74,.027), (.44,.63,.037),
                                            (.69,.70,.032), (.82,.75,.041), (.93,.30,.037)], 392), .71)
    save("reload_pump", make_reload(1.80, [(.15,.31,.026), (.23,.65,.038), (.39,.49,.023),
                                          (.60,.56,.037), (.81,.80,.038), (.94,.47,.027)], 471), .70)
    save("impact", make_reload(.25, [(0,.85,.020), (.16,.30,.026), (.29,.18,.029)], 523), .47)
