# Crackle v3: v2 (original timing and click + body) made less "plastic" (Fayt 2026-12-15): every pop its own size and
# brightness, a broader less boxy body, a sharp snap at the start, no saturation; optional faint outdoor space.
import math, random, wave, struct, sys

RATE = 22050


def lp_coef(hz):
    return 1.0 - math.exp(-2.0 * math.pi * hz / RATE)


def make_crackle(seed=777, space=0.0):
    rng = random.Random(seed)
    n = int(RATE * 1.9)
    out = [0.0] * n
    t = 0.0
    while t < 1.7:
        start = int(t * RATE)
        amp = rng.uniform(0.3, 1.0) * (1.0 - t / 1.8)
        size = rng.random()  # 0 small and bright .. 1 big and deep
        # the snap: one or two hard samples, then the original click (high-passed noise)
        if start + 1 < n:
            s = 1.0 if rng.random() < 0.5 else -1.0
            out[start] += s * amp * 0.9
            out[start + 1] -= s * amp * 0.45
        length = int(rng.uniform(0.0015, 0.005) * RATE)
        last = 0.0
        for k in range(length):
            if start + k >= n:
                break
            v = rng.uniform(-1.0, 1.0)
            out[start + k] += (v - last) * amp * 0.8 * (1.0 - k / length) ** 1.3
            last = v
        # the body: broad noise, its range and length set by this pop's size
        a_lo = lp_coef(3600.0 - 2400.0 * size)   # top: 3.6 kHz (small) .. 1.2 kHz (big)
        a_hi = lp_coef(260.0 - 170.0 * size)     # bottom: 260 Hz .. 90 Hz
        tau = (0.003 + 0.009 * size) * RATE * rng.uniform(0.8, 1.25)
        gain = 4.0 + 4.5 * size
        # and a low thump, its depth and length also from the size
        b_lo = lp_coef((420.0 - 220.0 * size) * rng.uniform(0.85, 1.15))
        b_hi = lp_coef(110.0 - 50.0 * size)
        t_tau = (0.005 + 0.011 * size) * RATE * rng.uniform(0.8, 1.25)
        t_gain = (3.0 + 7.0 * size) * rng.uniform(0.7, 1.2)
        lo = hi = q1 = q2 = qh = 0.0
        for k in range(int(max(tau, t_tau) * 6)):
            j = start + k
            if j >= n:
                break
            w = rng.uniform(-1.0, 1.0)
            lo += (w - lo) * a_lo
            hi += (lo - hi) * a_hi
            q1 += (w - q1) * b_lo
            q2 += (q1 - q2) * b_lo
            qh += (q2 - qh) * b_hi
            out[j] += amp * ((lo - hi) * gain * math.exp(-k / tau) + (q2 - qh) * t_gain * math.exp(-k / t_tau))
        t += rng.uniform(0.004, 0.03) * (1.0 + t * 1.5)
    if space > 0.0:
        # faint outdoor space: a few damped, spread-out echoes (no metallic ring: long, unrelated delays)
        wet = [0.0] * n
        for delay_ms, fb, damp_c in [(31.0, 0.42, 0.35), (47.3, 0.4, 0.3), (71.9, 0.36, 0.25), (113.0, 0.3, 0.2)]:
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
        out = [out[i] + wet[i] * space for i in range(n)]
    peak = max(abs(v) for v in out) or 1.0
    return [v * 0.95 / peak for v in out]


def write_wav(path, samples, rate=RATE):
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


if __name__ == "__main__":
    space = float(sys.argv[2]) if len(sys.argv) > 2 else 0.0
    gap = [0.0] * int(RATE * 0.6)
    seq = [0.0] * 4000
    for seed in [777, 778, 779]:
        seq += make_crackle(seed, space) + gap
    write_wav(sys.argv[1], seq)
