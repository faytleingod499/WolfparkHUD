# Prototype of the new fireworks boom, written the way the GDScript version will run (one sample at a time,
# one-pole filters), so the port is line for line. Measured target (4 real bursts, 2026-12-15 recording):
# energy mostly 150-500 Hz, crack 1-4 kHz in the first ~25 ms, envelope 0 dB to 20 ms, about -7 dB 50-100 ms,
# -10 at 150 ms, -15 at 300, -21 at 400, then a rumble tail -24..-35 dB out to 1.5 s (more energy under 120 Hz),
# an echo bump around 0.6 s, peaks pushed near full scale.
import math, random, wave, struct, sys

RATE = 22050
# envelope points (seconds, dB), interpolated in dB
ENV = [(0.0, 0.0), (0.02, -1.0), (0.05, -8.0), (0.10, -8.0), (0.15, -10.5), (0.22, -12.0), (0.30, -17.5),
       (0.40, -23.0), (0.60, -28.0), (0.80, -31.5), (1.00, -31.0), (1.20, -33.5), (1.50, -37.0), (1.85, -60.0)]


def env_db(t):
    for k in range(len(ENV) - 1):
        a, b = ENV[k], ENV[k + 1]
        if t <= b[0]:
            return a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0])
    return -80.0


def lp_coef(hz):
    return 1.0 - math.exp(-2.0 * math.pi * hz / RATE)


def make_boom(seed):
    rng = random.Random(seed)
    n = int(RATE * 1.9)
    out = [0.0] * n
    # filter states
    b_lo = b_lo2 = b_lo3 = b_hi = b_hi2 = 0.0   # body band 130-450 Hz
    c_lp = c_lp2 = c_lp3 = c_hp = 0.0  # crack band 600-2500 Hz
    r1 = r2 = r_hp = 0.0        # rumble 35-110 Hz
    flut = 0.0                  # slow flutter of the tail
    a_body_lo = lp_coef(470.0)
    a_body_hi = lp_coef(125.0)
    a_rum = lp_coef(150.0)
    a_rum_hp = lp_coef(62.0)
    a_flut = lp_coef(14.0)
    a_crack_lp = lp_coef(2300.0)
    a_crack_hp = lp_coef(600.0)
    crack_tau = 0.009 * rng.uniform(0.8, 1.2)
    # echo slaps: the bang coming back off the surroundings, each a short bright burst
    # one soft echo: the bang coming back off the surroundings, darker, with a gentle start and a long fade
    slaps = [(rng.uniform(0.34, 0.48), 10.0 ** (rng.uniform(-21.0, -18.0) / 20.0), rng.uniform(0.07, 0.1))]
    snap_tau = 0.0016
    for i in range(n):
        t = i / RATE
        w = rng.uniform(-1.0, 1.0)
        # body: two low-pass stages minus a low-pass = a band around 150-500 Hz
        b_lo += (w - b_lo) * a_body_lo
        b_lo2 += (b_lo - b_lo2) * a_body_lo
        b_lo3 += (b_lo2 - b_lo3) * a_body_lo
        b_hi += (b_lo3 - b_hi) * a_body_hi
        b_hi2 += ((b_lo3 - b_hi) - b_hi2) * a_body_hi
        body = ((b_lo3 - b_hi) - b_hi2) * 7.5
        # crack: bright noise, gone in ~30 ms
        c_lp += (w - c_lp) * a_crack_lp
        c_lp2 += (c_lp - c_lp2) * a_crack_lp
        c_lp3 += (c_lp2 - c_lp3) * a_crack_lp
        c_hp += (c_lp3 - c_hp) * a_crack_hp
        band = (c_lp3 - c_hp) * 1.3
        crack = band * 0.9 * math.exp(-t / crack_tau)
        air = band * 0.22 + (w - c_lp) * 0.012  # a little brightness in the body, like the recording's 1-8 kHz
        # rumble: deep noise that matters more as the tail goes on
        r1 += (w - r1) * a_rum
        r2 += (r1 - r2) * a_rum
        r_hp += (r2 - r_hp) * a_rum_hp
        rumble = (r2 - r_hp) * 4.6 * min(1.0, 0.12 + t * 1.8)
        # the tail flutters (the sound rolling round the hills)
        flut += (rng.uniform(-1.0, 1.0) - flut) * a_flut
        flutter = 1.0 + flut * 2.2 * min(1.0, t * 3.0)
        amp = 10.0 ** (env_db(t) / 20.0)
        slap = 0.0
        for st, sa, sd in slaps:
            if t >= st and t < st + 0.5:
                u = t - st
                slap += (band * 0.12 + body * 0.9) * sa * min(1.0, u / 0.025) * math.exp(-u / sd)
        snap = (c_lp2 * 1.0 + w * 0.02) * math.exp(-t / snap_tau)  # the first instant: a full-range snap
        v = (body * flutter + rumble + air) * amp + crack + slap + snap
        out[i] = math.tanh(v * 1.6) / math.tanh(1.6)  # pushed like the recording
    peak = max(abs(v) for v in out) or 1.0
    return [v * 0.95 / peak for v in out]


def write_wav(path, samples, rate=RATE):
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


if __name__ == "__main__":
    # four booms in a row like the recording, one silent second between
    seq = []
    for k, (seed, pitch) in enumerate([(1, 1.0), (2, 0.93), (3, 1.06), (4, 0.98)]):
        b = make_boom(seed)
        # pitch the way the game does (play faster/slower): resample by linear interpolation
        m = int(len(b) / pitch)
        seq += [b[min(int(j * pitch), len(b) - 1)] for j in range(m)] + [0.0] * int(RATE * 0.8)
    write_wav(sys.argv[1] if len(sys.argv) > 1 else "new_boom.wav", [0.0] * 4000 + seq)
