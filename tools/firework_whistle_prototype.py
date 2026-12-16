# Prototype of the fireworks whistle, matched to Fayt's whistle recording (2026-12-15, two whistles measured):
# pitch FALLS from ~4.8 kHz to ~3.35 kHz (most of it in the first 0.6 s), then hovers with a +-120..200 Hz wobble at
# 7-10 per second; nearly pure tone, 2nd overtone 20-30 dB down; breathy (rushing-air noise 3-10 dB under the tone);
# a noisy start; loud ~1.1 s, a ~10 dB drop as it burns out, then a fade over ~0.8 s.
import math, random, wave, struct, sys

RATE = 22050
REVERB = 0.3
DIRT = 0.0  # 0 clean .. 1 dirty (Fayt 2026-12-15: "a little dirtier of a sound")


def lp_coef(hz):
    return 1.0 - math.exp(-2.0 * math.pi * hz / RATE)


def make_whistle(seed=99):
    rng = random.Random(seed)
    dur = 2.4
    n = int(RATE * dur)
    out = [0.0] * n
    # second recording (Fayt 2026-12-15): ~3.9 kHz falling to ~3.1 kHz in half a second, then flat
    f_end = 3130.0 * rng.uniform(0.95, 1.05)
    f_start = f_end + 850.0 * rng.uniform(0.9, 1.12)
    hold = 1.15 * rng.uniform(0.92, 1.08)
    phase = 0.0
    h2_mod = 0.0
    h3_mod = 0.0
    a_hmod = lp_coef(5.0)
    rough = 0.0
    a_rough = lp_coef(900.0)
    f_cut = None
    echo_phase = 0.0
    wob_phase = 0.0
    wob_rate = rng.uniform(7.0, 10.0)
    drift = 0.0
    flick = 0.0
    a_drift = lp_coef(3.0)
    a_flick = lp_coef(18.0)
    # breath: noise through a resonator that follows the pitch (the air rushing through the whistle)
    y1 = y2 = 0.0
    h_lp = 0.0
    a_hiss = lp_coef(7000.0)
    for i in range(n):
        t = i / RATE
        # wobble: a wavering vibrato whose speed itself wanders a little, plus slow drift
        wob_rate += (rng.uniform(7.0, 10.0) - wob_rate) * 0.0005
        wob_phase += 2.0 * math.pi * wob_rate / RATE
        drift += (rng.uniform(-1.0, 1.0) - drift) * a_drift
        settle = min(1.0, t / 0.4)
        f = f_end + (f_start - f_end) * math.exp(-t / 0.21) + 18.0 * drift * settle  # no vibrato (Fayt), only a tiny unsteadiness
        phase += 2.0 * math.pi * f / RATE
        # flame flutter on the tone's loudness
        flick += (rng.uniform(-1.0, 1.0) - flick) * a_flick
        # a richer tone: strong 2nd and 3rd overtones that shift as it plays (the recording: 2nd 3-17 dB, 3rd 11-26 dB
        # under the tone)
        h2_mod += (rng.uniform(-1.0, 1.0) - h2_mod) * a_hmod
        h3_mod += (rng.uniform(-1.0, 1.0) - h3_mod) * a_hmod
        tone = (math.sin(phase) + 0.3 * (1.0 + 2.2 * h2_mod) * math.sin(2.0 * phase + 0.7)
                + 0.12 * (1.0 + 2.2 * h3_mod) * math.sin(3.0 * phase + 1.9))
        # dirt: a little overdrive (gritty overtones) and a fast rough flutter (rasp, air sputtering)
        if DIRT > 0.0:
            drive = 1.0 + 2.2 * DIRT
            tone = math.tanh(tone * drive) / math.tanh(drive)
            rough += (rng.uniform(-1.0, 1.0) - rough) * a_rough
            tone *= 1.0 + rough * 1.6 * DIRT
        # resonator at f (2-pole, fairly narrow)
        r = 0.985
        c = 2.0 * r * math.cos(2.0 * math.pi * f / RATE)
        w = rng.uniform(-1.0, 1.0)
        y = w + c * y1 - r * r * y2
        y2 = y1
        y1 = y
        # breathy at first, purer as it goes (rushing air 3-8 dB under the tone at the start, 15-20 dB at the end)
        airy = 0.15 + 0.85 * math.exp(-t / 0.35)
        breath = y * (0.014 + 0.018 * DIRT) * (1.0 + 12.0 * airy)
        h_lp += (w - h_lp) * a_hiss
        hiss = (w - h_lp * 0.3) * 0.0
        hiss = h_lp * 0.04 * (0.5 + 1.5 * airy)
        # loudness: noisy start, hold, burn-out drop, fade
        # the same volume throughout, then it suddenly stops (8 ms) and only the echo is left
        env = min(1.0, t / 0.04) * (1.0 if t < hold else max(0.0, 1.0 - (t - hold) / 0.008))
        tone_env = 1.0
        if t >= hold:
            continue  # silent after the stop; the echoes are added below
        start_noise = 0.0  # no hiss burst at the start (Fayt: "a weird sound at the start ... not right")
        out[i] = env * (tone * 0.55 * tone_env + breath + hiss) + start_noise * hiss
    # a light, short room reverb over everything: small reflections that roughen the clean tone a little
    wet = [0.0] * n
    for delay_ms, fb, damp_c in [(11.3, 0.3, 0.5), (17.9, 0.28, 0.45), (26.1, 0.25, 0.4), (37.7, 0.22, 0.35)]:
        d = int(delay_ms / 1000.0 * RATE)
        buf = [0.0] * n
        damp = 0.0
        for i in range(n):
            x = out[i]
            if i >= d:
                damp += (buf[i - d] - damp) * damp_c
                x += damp * fb
            buf[i] = x
            wet[i] += buf[i] - out[i]
    out = [out[i] + wet[i] * REVERB for i in range(n)]
    cut = int(hold * RATE)
    seg_len = int(0.55 * RATE)
    tail = out[cut - seg_len:cut]
    bounce_t = 0.0  # the first echo starts right as the whistle stops
    gain_db = -6.0  # half the whistle's volume
    cutoff = 9000.0  # the first one keeps the whistle's pitch and clarity
    for b in range(2):
        start = cut + int(bounce_t * RATE)
        a_lp = lp_coef(cutoff)
        lp = 0.0
        g = 10.0 ** (gain_db / 20.0)
        for k in range(seg_len):
            j = start + k
            if j >= n:
                break
            lp += (tail[k] - lp) * a_lp
            fade_in = min(1.0, k / ((0.01 if b == 0 else 0.12) * RATE))
            # drawn out: each echo dies away slowly over its length instead of stopping
            out[j] += lp * g * fade_in * math.exp(-k / (0.2 * RATE)) * min(1.0, (seg_len - k) / (0.06 * RATE))
        bounce_t += rng.uniform(0.3, 0.36)
        gain_db -= rng.uniform(10.0, 12.0)
        cutoff = 2600.0 if b == 0 else cutoff * 0.7
    # blur the echoes a little (each bounce smears), not the whistle itself
    blur = [0.0] * n
    for delay_ms, fb in [(19.0, 0.4), (31.0, 0.35), (47.0, 0.3)]:
        d = int(delay_ms / 1000.0 * RATE)
        buf = [0.0] * n
        for i in range(n):
            x = out[i] if i > cut else 0.0
            if i >= d:
                x += buf[i - d] * fb
            buf[i] = x
            blur[i] += buf[i] - (out[i] if i > cut else 0.0)
    for i in range(cut, n):
        out[i] += blur[i] * 0.5
    peak = max(abs(v) for v in out) or 1.0
    return [v * 0.95 / peak for v in out]


def write_wav(path, samples, rate=RATE):
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


if __name__ == "__main__":
    if len(sys.argv) > 2:
        DIRT = float(sys.argv[2])
    seq = [0.0] * 4000
    for seed in [99, 100, 101]:
        seq += make_whistle(seed) + [0.0] * int(RATE * 0.8)
    write_wav(sys.argv[1] if len(sys.argv) > 1 else "new_whistle.wav", seq)
