"""Run assembled FV-1 machine code in software and check each patch.

The FV-1 has no debugger. A wrong scale factor or sign only shows up as a bad
sound after a chip swap. This file executes the assembled program with the
FV-1's fixed-point rules: a 24-bit accumulator that saturates at +-1.0,
truncating multiplies, and delay addresses relative to a pointer that moves
one sample per sample. It implements only the instructions the patches use.

Run it with `make check`, or name patches: `python3 tools/fv1sim.py phaser vibe`.
"""
import math
import random
import struct
import subprocess
import sys
import tempfile

ONE = 1 << 23
TARGET_DB = 0.9  # Julia's wet level for a guitar-like signal, which matched the dry level by ear
MAX, MIN = ONE - 1, -ONE
ADCL, ADCR, DACL, DACR, ADDR_PTR = 0x14, 0x15, 0x16, 0x17, 0x18
REG0 = 0x20


def sext(v, bits):
    return v - (1 << bits) if v & (1 << (bits - 1)) else v


def sat(v):
    return MAX if v > MAX else MIN if v < MIN else v


def to24(v):
    return v & 0xFFFFFF


def from24(v):
    return sext(v, 24)


def decode(word):
    op = word & 0x1F
    if op in (0b00000, 0b00010, 0b00011):  # rda, wra, wrap
        return op, (word >> 5) & 0x7FFF, sext(word >> 21, 11), 9
    if op == 0b00001:  # rmpa
        return op, 0, sext(word >> 21, 11), 9
    if op in (0b00100, 0b00101, 0b00110, 0b01001, 0b01010):  # rdax rdfx wrax maxx mulx
        return op, (word >> 5) & 0x3F, sext(word >> 16, 16), 14
    if op in (0b01011, 0b01100, 0b01101):  # log exp sof
        return op, sext((word >> 5) & 0x7FF, 11) << 13, sext(word >> 16, 16), 14
    if op in (0b01110, 0b01111, 0b10000):  # and or xor
        return op, (word >> 8) & 0xFFFFFF, 0, 0
    if op == 0b10001:  # skp
        return op, (word >> 27) & 0x1F, (word >> 21) & 0x3F, 0
    raise ValueError('instruction 0x%08x is not simulated' % word)


def load(asm):
    with tempfile.NamedTemporaryFile(suffix='.bin') as f:
        subprocess.run(['asfv1', '-q', '-b', asm, f.name], check=True)
        words = struct.unpack('>128I', f.read())
    return [decode(w) for w in words]


def run(prog, pots, samples, probe=()):
    """Run prog on input samples (floats). Returns DACL and probed registers per sample."""
    regs = [0] * 64
    mem = [0] * 32768
    ptr = 0
    out, probed = [], []
    for n, x in enumerate(samples):
        for i, p in enumerate(pots):
            regs[0x10 + i] = min(int(p * ONE), MAX)
        regs[ADCL] = regs[ADCR] = sat(int(x * ONE))
        acc = pacc = lr = 0
        pc = 0
        while pc < len(prog):
            op, a, c, fb = prog[pc]
            pc += 1
            prev = acc
            if op == 0b00000:
                lr = mem[(a + ptr) & 0x7FFF]
                acc = sat(acc + ((lr * c) >> fb))
            elif op == 0b00001:
                lr = mem[(((regs[ADDR_PTR] >> 8) & 0x7FFF) + ptr) & 0x7FFF]
                acc = sat(acc + ((lr * c) >> fb))
            elif op == 0b00010:
                mem[(a + ptr) & 0x7FFF] = acc
                acc = sat((acc * c) >> fb)
            elif op == 0b00011:
                # wrap: the allpass write, ACC * C plus the last value read
                mem[(a + ptr) & 0x7FFF] = acc
                acc = sat(((acc * c) >> fb) + lr)
            elif op == 0b00100:
                acc = sat(acc + ((regs[a] * c) >> fb))
            elif op == 0b00101:
                acc = sat((((acc - regs[a]) * c) >> fb) + regs[a])
            elif op == 0b00110:
                regs[a] = acc
                acc = sat((acc * c) >> fb)
            elif op == 0b01001:
                acc = max(abs((regs[a] * c) >> fb), abs(acc))
            elif op == 0b01010:
                acc = sat((acc * regs[a]) >> 23)
            elif op == 0b01011:
                # log2(|ACC|) / 16, floored at -16 like the hardware's S4.19 range.
                l2 = math.log2(abs(acc) / ONE) if acc else -16.0
                acc = sat(int(math.floor(c / 16384 * max(l2, -16.0) / 16 * ONE)) + a)
            elif op == 0b01100:
                acc = sat(int(math.floor(c / 16384 * 2.0 ** (16 * acc / ONE) * ONE)) + a)
            elif op == 0b01101:
                acc = sat(((acc * c) >> fb) + a)
            elif op == 0b01110:
                acc = from24(to24(acc) & a)
            elif op == 0b01111:
                acc = from24(to24(acc) | a)
            elif op == 0b10000:
                acc = from24(to24(acc) ^ a)
            elif op == 0b10001:
                flags = (
                    (acc < 0) * 0x01 | (acc >= 0) * 0x02 | (acc == 0) * 0x04
                    | ((acc < 0) != (pacc < 0)) * 0x08 | (n > 0) * 0x10
                )
                if a & flags == a:
                    pc += c
            pacc = prev if op != 0b10001 else pacc
        out.append(regs[DACL] / ONE)
        probed.append([regs[r] for r in probe])
        ptr = (ptr - 1) & 0x7FFF
    return out, probed


def onepole(xs, k):
    y, ys = 0.0, []
    for x in xs:
        y += k * (x - y)
        ys.append(y)
    return ys


def sine(f, amp, n):
    return [amp * math.sin(2 * math.pi * f * i / 32768) for i in range(n)]


def rms(xs):
    return math.sqrt(sum(v * v for v in xs) / len(xs))


def guitarish(n, level=0.2):
    """White noise through two 1.2 kHz lowpass stages, scaled to an RMS of level."""
    rng = random.Random(1)
    xs = onepole(onepole([rng.uniform(-1, 1) for _ in range(n)], 0.2), 0.2)
    k = level / rms(xs)
    return [x * k for x in xs]


def level_db(prog, pots, n=16000):
    """Wet level over input level, in dB, for a guitar-like signal."""
    x = guitarish(n)
    out, _ = run(prog, pots, x)
    return 20 * math.log10(rms(out[n // 2:]) / rms(x[n // 2:]))


def peak_delay(out, at):
    return max(range(len(out)), key=lambda i: out[i]) - at


def check_headroom(prog):
    # A hot humbucker, 1.4 V peak to peak, must not clip at the knob extremes.
    for pots in ((0.0, 0.0, 0.0), (1.0, 1.0, 1.0), (0.0, 1.0, 1.0), (1.0, 1.0, 0.0)):
        out, _ = run(prog, pots, sine(150, 0.5, 12000))
        assert max(abs(v) for v in out) < 0.99, 'clips at knobs %s' % (pots,)


def check_julia(prog):
    raddr = REG0 + 7
    phase = REG0

    # Depth at zero leaves a plain delay of Lag: 32 samples, 210 at noon, 388 at full.
    for lag, want in ((0.0, 32), (0.5, 210), (1.0, 388)):
        imp = [0.0] * 10 + [0.5] + [0.0] * 500
        out, _ = run(prog, (0.5, 0.0, lag), imp)
        got = max(range(len(out)), key=lambda i: out[i]) - 10
        assert abs(got - want) <= 1, 'lag %.1f: delay %d, want %d' % (lag, got, want)

    # A fractional delay must interpolate between samples, not jump.
    tone = [0.5 * math.sin(2 * math.pi * 1000 * n / 32768) for n in range(3000)]
    out, probed = run(prog, (0.5, 0.0, 0.3), tone, probe=(raddr,))
    d = probed[-1][0] / 256
    assert 0.2 < d % 1 < 0.8, 'pick a Lag with a clearly fractional delay, got %.3f' % d
    filt = onepole(tone, 0.784)
    i = int(d)
    ref = onepole([0.0] * (i + 1) + [
        filt[n - i] + (d - i) * (filt[n - i - 1] - filt[n - i]) for n in range(i + 1, len(tone))
    ], 0.784)
    err = max(abs(a - 1.122 * b) for a, b in zip(out[2000:], ref[2000:]))
    assert err < 1e-3, 'interpolated delay off by %.4f' % err

    # Full Depth swings the delay to Lag * (1 +- 0.729) at the Rate frequency.
    out, probed = run(prog, (1.0, 1.0, 1.0), [0.0] * 24000, probe=(raddr,))
    ds = [p[0] / 256 for p in probed]
    lo, hi = min(ds), max(ds)
    assert abs(lo - 388 * 0.271) < 2 and abs(hi - 388 * 1.729) < 3, 'swing %.1f..%.1f' % (lo, hi)
    mid = (lo + hi) / 2
    ups = [n for n in range(1, len(ds)) if ds[n - 1] < mid <= ds[n]]
    hz = (len(ups) - 1) * 32768 / (ups[-1] - ups[0])
    assert abs(hz - 7.84) < 0.25, 'rate at full is %.2f Hz' % hz

    # The Rate knob covers 0.1 Hz to 7.8 Hz with about 1.8 Hz at noon.
    for pot, want in ((0.0, 0.1), (0.5, 1.84)):
        _, probed = run(prog, (pot, 0.0, 0.0), [0.0] * 64, probe=(phase,))
        step = probed[-1][0] - probed[-2][0]
        hz = step * 65536 / ONE
        assert abs(hz - want) < want * 0.1, 'rate at %.1f is %.3f Hz, want %.2f' % (pot, hz, want)

    # The wet signal comes out 1 dB above the input, without clipping.
    out, _ = run(prog, (0.5, 0.5, 0.5), [0.8 * math.sin(2 * math.pi * 100 * n / 32768) for n in range(4000)])
    peak = max(abs(v) for v in out[2000:])
    assert abs(peak - 0.8 * 1.122) < 0.03, 'output peak %.3f for a 0.8 input' % peak


def check_ensemble(prog):
    lag_d = 288
    # Depth at zero stacks all three voices on the centre delay.
    for lag, want in ((0.0, 32), (1.0, lag_d)):
        out, _ = run(prog, (0.5, 0.0, lag), [0.0] * 10 + [0.5] + [0.0] * 400)
        assert abs(peak_delay(out, 10) - want) <= 1, 'lag %.1f' % lag

    # At phase 0 the triangles sit at 1, -1/3 and -1/3, 120 degrees apart.
    out, _ = run(prog, (0.0, 1.0, 1.0), [0.0] * 10 + [0.5] + [0.0] * 500)
    early = max(range(210, 310), key=lambda i: out[i]) - 10
    late = max(range(330, len(out)), key=lambda i: out[i]) - 10
    assert abs(late - lag_d * 1.3) <= 2 and abs(early - lag_d * 0.9) <= 2, 'voices at %d, %d' % (early, late)
    assert out[early + 10] > 1.5 * out[late + 10], 'two voices should share the earlier tap'

    db = level_db(prog, (0.5, 0.5, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at noon is %.1f dB' % db


def check_warble(prog):
    rnd, u = REG0 + 6, REG0 + 12
    # Full Rate ticks every 0.1 to 0.2 s, and each tick holds a new target.
    _, probed = run(prog, (1.0, 1.0, 1.0), [0.0] * 65536, probe=(rnd, u))
    ticks = sum(1 for a, b in zip(probed, probed[1:]) if a[0] != b[0])
    assert 10 <= ticks <= 20, '%d ticks in 2 s' % ticks
    ds = [p[1] / ONE * 512 for p in probed[8000:]]
    assert 288 * 0.4 - 1 < min(ds) and max(ds) < 288 * 1.6 + 1, 'drift %.0f..%.0f' % (min(ds), max(ds))
    assert max(ds) - min(ds) > 100, 'drift spans only %.0f samples' % (max(ds) - min(ds))

    db = level_db(prog, (0.5, 0.5, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at noon is %.1f dB' % db


def notch_db(prog, pots, f):
    """Depth of the dry + wet sum at f, which is what Mix at noon hears."""
    x = sine(f, 0.3, 6000)
    out, _ = run(prog, pots, x)
    return 20 * math.log10(rms([a + b / 1.122 for a, b in zip(x[3000:], out[3000:])]) / rms(x[3000:]) / 2 + 1e-9)


def check_phaser(prog):
    # The upper notch is at 2.41 times the stage frequency: 390 Hz at no Lag, 3.1 kHz at full.
    assert notch_db(prog, (0.5, 0.0, 0.0), 400) < -15
    assert notch_db(prog, (0.5, 0.0, 1.0), 3000) < -10
    assert notch_db(prog, (0.5, 0.0, 0.0), 3000) > -3

    db = level_db(prog, (0.5, 0.5, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at noon is %.1f dB' % db


def check_flanger(prog):
    # Depth at zero leaves the Manual delay, then feedback repeats it at twice the delay.
    for lag, want in ((0.0, 16), (1.0, 197)):
        out, _ = run(prog, (0.0, 0.0, lag), [0.0] * 10 + [0.5] + [0.0] * 400)
        assert abs(peak_delay(out, 10) - want) <= 1, 'lag %.1f' % lag
        echo = out[10 + 2 * want - 3:10 + 2 * want + 4]
        assert 0.25 < max(echo) / max(out) < 0.5, 'feedback echo %.2f' % (max(echo) / max(out))

    db = level_db(prog, (0.5, 0.5, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at noon is %.1f dB' % db


def envelope(prog, pots, f, n=40000, blk=256):
    out, _ = run(prog, pots, sine(f, 0.4, n))
    return [max(abs(v) for v in out[i:i + blk]) for i in range(0, n - blk, blk)]


def check_tremolo(prog):
    # At full Depth the low and high bands dip in turn.
    low, high = envelope(prog, (0.5, 1.0, 0.5), 50), envelope(prog, (0.5, 1.0, 0.5), 4000)
    assert min(low) < 0.1 and min(high) < 0.1 and max(low) > 0.4 and max(high) > 0.4
    lo_mid = (min(low) + max(low)) / 2
    hi_mid = (min(high) + max(high)) / 2
    assert sum((a > lo_mid) == (b > hi_mid) for a, b in zip(low, high)) < len(low) * 0.1, 'bands move together'

    # Depth at zero passes the signal straight through.
    db = level_db(prog, (0.5, 0.0, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at no Depth is %.1f dB' % db


def check_vibe(prog):
    cell, lp = REG0 + 8, REG0 + 9
    # Full Depth swings the 15 nF stage two octaves either side of log2(p) = -4.
    # With full Lag the photocell rises in short jumps and falls slowly.
    _, probed = run(prog, (0.5, 1.0, 1.0), [0.0] * 60000, probe=(cell, lp))
    lps = [p[1] / ONE * 16 for p in probed[8000:]]
    assert abs(min(lps) + 6.0) < 0.3 and abs(max(lps) + 2.0) < 0.3, 'sweep %.2f..%.2f' % (min(lps), max(lps))
    cells = [p[0] for p in probed[8000:]]
    rising = sum(1 for a, b in zip(cells, cells[1:]) if b > a)
    assert rising < 0.45 * len(cells), 'photocell rises %.0f%% of the time' % (100 * rising / len(cells))

    db = level_db(prog, (0.5, 0.5, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at noon is %.1f dB' % db


def check_tape(prog):
    u = REG0 + 9
    # Lag is exponential: 2 ms, 7 ms at noon, 24 ms.
    for lag, want in ((0.0, 64), (0.5, 225), (1.0, 791)):
        out, _ = run(prog, (0.5, 0.0, lag), [0.0] * 10 + [0.5] + [0.0] * 900)
        assert abs(peak_delay(out, 10) - want) <= 2, 'lag %.1f' % lag
    # Full Depth swings the head up to 50 samples either side, whatever the Lag.
    # The full 50 needs a wow peak and a flutter peak at once, so expect at least 40.
    for lag, centre in ((0.5, 225), (1.0, 791)):
        _, probed = run(prog, (1.0, 1.0, lag), [0.0] * 30000, probe=(u,))
        ds = [p[0] / ONE * 2048 for p in probed[5000:]]
        assert centre - 51 < min(ds) < centre - 40 and centre + 40 < max(ds) < centre + 51, 'swing %.0f..%.0f' % (min(ds), max(ds))

    db = level_db(prog, (0.5, 0.5, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at noon is %.1f dB' % db


def grain_ms(prog, pots, inc_reg):
    _, probed = run(prog, pots, [0.0] * 4, probe=(inc_reg,))
    return 0.5 / (probed[-1][0] / ONE) / 32.768


def check_reverse(prog):
    inc, kq, tap = REG0 + 2, REG0 + 6, REG0 + 11
    for lag, want in ((0.0, 67), (0.5, 146), (1.0, 320)):
        assert abs(grain_ms(prog, (0.5, 0.0, lag), inc) - want) < want * 0.03, 'grain at Lag %.1f' % lag
    # Rate picks the speed zone: octave down, normal, octave up.
    for rate, want in ((0.1, 0.375), (0.5, 0.5), (0.9, 0.75)):
        _, probed = run(prog, (rate, 0.0, 0.5), [0.0] * 4, probe=(kq,))
        assert probed[-1][0] / ONE == want, 'zone at Rate %.1f' % rate
    # A rising ramp comes back falling, at the same speed.
    ramp = [(i % 4000) / 4000 * 0.5 for i in range(14000)]
    _, probed = run(prog, (0.5, 0.0, 0.5), ramp, probe=(tap,))
    slopes = sorted((b[0] - a[0]) / ONE for a, b in zip(probed[10000:10400], probed[10001:10401]))
    assert abs(slopes[len(slopes) // 2] + 0.5 / 4000) < 1e-6, 'reversed slope %.3g' % slopes[len(slopes) // 2]

    db = level_db(prog, (0.5, 0.0, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level with no repeats is %.1f dB' % db


def check_haze(prog):
    offa = REG0 + 9
    # Depth at zero leaves a plain delay at the reach: 40 ms, 134 ms, 450 ms.
    for lag, want in ((0.0, 40), (0.5, 134), (1.0, 450)):
        out, _ = run(prog, (0.5, 0.0, lag), [0.0] * 10 + [0.5] + [0.0] * 16000)
        assert abs(peak_delay(out, 10) / 32.768 - want) < 1, 'reach at Lag %.1f' % lag
    # Full Depth scatters the grain starts across reach * (1 +- 0.9).
    _, probed = run(prog, (1.0, 1.0, 0.5), [0.0] * 30000, probe=(offa,))
    starts = {p[0] >> 8 for p in probed[2000:]}
    assert len(starts) > 15, '%d distinct grain starts' % len(starts)
    assert min(starts) > 0.1 * 4390 - 2 and max(starts) < 1.9 * 4390 + 2, 'starts %d..%d' % (min(starts), max(starts))

    db = level_db(prog, (0.5, 0.5, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level at noon is %.1f dB' % db


def check_mosaic(prog):
    inc, pha = REG0 + 2, REG0
    for rate, want in ((0.0, 400), (0.5, 141), (1.0, 50)):
        assert abs(grain_ms(prog, (rate, 0.0, 0.5), inc) - want) < want * 0.03, 'grain at Rate %.1f' % rate
    # A 440 Hz tone comes back an octave up from grain A and an octave down from grain B.
    x = sine(440, 0.3, 40000)
    out, probed = run(prog, (0.2, 0.0, 0.3), x, probe=(pha,))
    ph = [p[0] / ONE for p in probed]
    a = [out[i] for i in range(20000, 40000) if abs(ph[i] - 0.25) < 0.05]
    b = [out[i] for i in range(20000, 40000) if ph[i] < 0.03 or ph[i] > 0.47]

    def hz(seg):
        return sum(1 for u, v in zip(seg, seg[1:]) if u < 0 <= v) * 32768 / len(seg)
    assert 800 < hz(a) < 960 and 190 < hz(b) < 260, 'grains at %.0f Hz and %.0f Hz' % (hz(a), hz(b))

    db = level_db(prog, (0.5, 0.0, 0.5))
    assert abs(db - TARGET_DB) < 1.0, 'level with no cascade is %.1f dB' % db


def check_glitch(prog):
    count, rev = REG0 + 9, REG0 + 11
    # With no Rate the dry signal passes untouched, at the +1 dB wet gain.
    x = guitarish(5000)
    out, _ = run(prog, (0.0, 1.0, 0.5), x)
    assert max(abs(a - 1.122 * b) for a, b in zip(out, x)) < 1e-3, 'dry is changed with no Rate'
    # Full Rate fires about 2 glitches a second, and full Depth reverses some repeats.
    for depth in (0.0, 1.0):
        _, probed = run(prog, (1.0, depth, 0.5), [0.0] * 32768 * 8, probe=(count, rev))
        fires = sum(1 for a, b in zip(probed, probed[1:]) if a[0] == 0 and b[0] > 0) / 8
        reversed_ = sum(1 for p in probed if p[0] > 0 and p[1] < 0)
        assert 1.4 < fires < 2.6, '%.2f glitches a second' % fires
        assert (reversed_ > 0) == (depth > 0), 'reversed samples: %d at Depth %.0f' % (reversed_, depth)


CHECKS = {
    'julia': check_julia,
    'ensemble': check_ensemble,
    'warble': check_warble,
    'phaser': check_phaser,
    'flanger': check_flanger,
    'tremolo': check_tremolo,
    'vibe': check_vibe,
    'tape': check_tape,
    'reverse': check_reverse,
    'haze': check_haze,
    'mosaic': check_mosaic,
    'glitch': check_glitch,
}


if __name__ == '__main__':
    for name in sys.argv[1:] or CHECKS:
        prog = load('patches/%s.asm' % name)
        CHECKS[name](prog)
        check_headroom(prog)
        print('%s: ok' % name)
