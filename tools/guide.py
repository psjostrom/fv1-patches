"""Write the patch sheet in docs/ from the patches' own constants.

Every knob value on the sheet is computed from the `equ` constants at the top
of each patch, with the same formulas the patch uses. Hand-copied numbers
drift every time a range changes, so the sheet is generated instead.

docs/index.html lists the patches on the chip, in Mode order. docs/unused.html
lists the patches kept in the repo but not flashed. Both share docs/guide.css.
index.html is published inside a page skeleton, so it carries no <html> or
<head> of its own. unused.html is a plain page and does.

Run it with `make docs`.
"""
import html
import itertools
import math
import re

FS = 32768
EXP = lambda x: 2.0 ** (16 * x)  # the FV-1's EXP scale

# The categories, in the order the shelf shows them. Every patch names one of
# them as its group, and both pages head their patches by group. The three
# modulation groups are named for what the LFO moves.
GROUPS = ('Grain clouds', 'Glitch and cut-up', 'Freezes and drones', 'Pitch shift',
          'Pitch modulation', 'Phase modulation', 'Volume modulation', 'Swells and filters')

# A note under a group's heading.
NOTES = {'Grain clouds': 'The FV-1 has one second of memory and 128 instructions per sample, so these keep to two grains at a time. Each grain replays a slice of the last second, faded in and out so the slices never click.'}


def consts(name):
    """The patch's numeric `equ` values, evaluated in order."""
    values = {}
    for m in re.finditer(r'^\s*equ\s+(\w+)\s+([^;\n]+)', open('patches/%s.asm' % name).read(), re.M):
        try:
            values[m.group(1)] = eval(m.group(2).strip(), {}, dict(values))
        except (NameError, SyntaxError):
            pass  # register names such as REG0
    return values


def hz(f):
    return '%.2f Hz' % f if f < 1 else '%.1f Hz' % f


def ms(t):
    return '%.1f ms' % t if t < 20 else '%.0f ms' % t


def pct(x):
    return '%.0f %%' % (100 * x)


def secs(t):
    return '%.2f s' % t if t < 1 else '%.0f s' % t if t >= 10 else '%.1f s' % t


def rate(c, p):
    return c.get('RATE_HZ', 10) * (c['RATE_LO'] + c['RATE_SPAN'] * p) ** 3


# Slicer's patterns, in the order its Time knob picks them.
SLICES = ('dotted eighths', 'gallop', 'reverse gallop', '3-3-2', 'son clave', 'bossa clave', 'funk', 'stutter')


def clock(h):
    if h == 12:
        return 'noon'
    hour = int(h) - 12 if h >= 13 else int(h)
    return '%d:%02d' % (hour, round((h % 1) * 60))


def knob(h):
    return (h - 7) / 10


# Each patch: its knob rows as (name, what it sets, value function of the
# knob position 0..1), and three presets as (name, Rate, Amount, Time, Mix) in
# clock hours, 7 to 17. card() shows them in the pedal's knob order.
def patches():
    j, e, w, t = consts('julia'), consts('ensemble'), consts('warble'), consts('tape')
    r, hz_, mo, g = consts('reverse'), consts('haze'), consts('mosaic'), consts('glitch')
    ph, vi, fl, tr = consts('phaser'), consts('vibe'), consts('flanger'), consts('harmonic')
    jt, dt, fi = consts('juliatri'), consts('detune'), consts('filter')
    wp, st, tu, di = consts('warp'), consts('stretch'), consts('tunnel'), consts('dissolve')
    jq, ar = consts('juliasq'), consts('arp')
    ho, dr, sp, ch = consts('hold'), consts('drift'), consts('octavecloud'), consts('chance')
    rw, sh = consts('rewind'), consts('shards')
    pt, pa, bw, ti = consts('parting'), consts('pattern'), consts('backwash'), consts('tide')
    ca, un, sc = consts('catch'), consts('undertow'), consts('scramble')
    sl, su, eb = consts('splinter'), consts('stutter'), consts('ebb')
    br, me = consts('brake'), consts('melt')
    tt, vt, vtt, si = consts('harmonictri'), consts('tremolo'), consts('tremolotri'), consts('slicer')
    ra = consts('ratchet')
    tt2 = consts('tempostutter')
    sm = consts('swarm')
    af = consts('accentfreeze')
    tf = consts('tempofreeze')
    gc, ns, sr = consts('cloud'), consts('notestutter'), consts('strum')
    ro, fs, cl = consts('roll'), consts('freezeshards'), consts('chanceloop')

    def momentum(key, name, what, loud, corner):
        c = consts(key)
        return dict(key=key, group='Volume modulation', name=name, kind='Tremolo that rides your dynamics', bench="EQD Night Wire's Attack mode",
             what=what,
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which makes it shallower.',
             knobs=[('Rate', 'speed in silence', lambda p: hz(rate(c, p))),
                    ('Amount', 'how far the volume dips', lambda p: pct(c['DEPTH_LO'] + c['DEPTH_SPAN'] * p)),
                    ('Time', loud, lambda p: 'no bend' if abs(p - 0.5) < 0.01 else '%.1fx %s' % (2 ** abs(4 * (p - 0.5)), 'faster' if p > 0.5 else 'slower'))],
             presets=[('Spinning coin', 12, 15, 15.5, 17), ('Bouncing ball', 13, 16, 8, 17), ('Breathing', 11, 13, 14, 17)],
             corner=corner(c))

    # The level bend is none where LVL_C * log2(level) / 16 + LVL_LO is 0 and full where it is 1/4.
    below = lambda c, x: 20 * math.log10(2) * 16 * (c['LVL_LO'] - x) / c['LVL_C']
    level = lambda key, name: momentum(key, name,
        'A loud note bends the tremolo speed, and the speed glides back to Rate as the note fades. Right of noon, a loud note runs fast and winds down like a spinning coin. Left of noon, a loud note runs slow and speeds up as it fades, like a ball bouncing to rest. Noon is a steady tremolo.',
        'speed of a loud note',
        lambda c: "The bend follows the input's peak level with a 170 ms release. It starts %.0f dB below clipping and is full %.0f dB below clipping. Those two levels are a starting point for a guitar, not measured on the pedal. The Night Wire's Attack mode only speeds the tremolo up. Momentum can also slow it down." % (below(c, 0), below(c, 0.25)))

    odds = lambda q, never='none', every='every slice': never if q == 0 else every if q > 0.99 else '1 in %.0f' % (1 / q)
    # Wow from a sine of amplitude SWING_MAX * 2048 samples at WOW_INC: the
    # cubic sine's steepest slope is 1.5 times its triangle's.
    wow = lambda c, p: 1200 * math.log2(1 + 6 * c['SWING_MAX'] * p * 2048 * c['WOW_INC'] * 2 / 2 ** 23)
    follow = lambda x: ms(1000 / (EXP(x) * FS)) if 1000 / (EXP(x) * FS) < 1000 else secs(1 / (EXP(x) * FS))
    d512 = 512 / FS * 1000
    zone = lambda p: 'octave down' if p < 1 / 3 else 'normal' if p < 2 / 3 else 'octave up'
    stage = lambda x: FS / math.pi * math.atan(EXP(x) / (2 - EXP(x)))
    # The LFO gain before clipping is 2 ^ (4 Time ^ 2), 1 to 16.
    wave = lambda rest, mid: lambda p: rest if 2 ** (4 * p * p) < 1.5 else 'square' if 2 ** (4 * p * p) >= 8 else mid
    every = [
        dict(key='julia', group='Pitch modulation', name='Julia Sine', kind='Chorus / vibrato', bench='Walrus Audio Julia',
             what='One bucket-brigade-style voice, darkened by 8 kHz filters. Amount scales with Time the way a BBD clock does, so turning Time up detunes more.',
             mix="this is the Julia's D-C-V knob. Noon is chorus, fully wet is vibrato.",
             knobs=[('Rate', '', lambda p: hz(rate(j, p))),
                    ('Amount', 'swing, share of Time', lambda p: pct(j['DEPTH_MAX'] * p * p)),
                    ('Time', 'centre delay', lambda p: ms((j['LAG_MIN'] + j['LAG_SPAN'] * p) * 1000))],
             presets=[('Slow lush chorus', 9, 13, 12, 12), ('Small Clone wobble', 11, 14, 12, 12), ('Seasick vibrato', 13, 13, 10, 17)],
             corner="Amount and Time are the Julia's Depth and Lag knobs. Time at noon is the centre delay of an EHX Small Clone. The Julia's sine/triangle switch has no place on the Arachnid, so this patch uses a sine."),
        dict(key='ensemble', group='Pitch modulation', name='Ensemble', kind='Three-voice chorus', bench='Dytronics Tri-Stereo Chorus',
             what='Three delay voices with LFOs 120° apart. One voice is always rising, one falling and one turning, so the sum shimmers without one obvious wobble.',
             mix='noon is the ensemble blend. Fully wet is a dense three-way detune.',
             knobs=[('Rate', '', lambda p: hz(rate(e, p))),
                    ('Amount', 'swing, share of Time', lambda p: pct(e['DEPTH_MAX'] * p * p)),
                    ('Time', 'centre delay', lambda p: ms((e['LAG_MIN'] + e['LAG_SPAN'] * p) * 2 * d512))],
             presets=[('Slow shimmer', 9, 13, 12, 12), ('Full ensemble', 11, 14, 12, 12), ('Three-way vibrato', 13, 13, 10, 17)],
             corner="Ensemble uses Julia's ranges, and its presets sit at the same knob positions as Julia Sine's, so you can A/B one voice against three. At no Amount the three voices line up and come out about 3 dB louder than Julia. The Tri-Chorus sweeps its voices with sines. Three sine shapers do not fit in the FV-1's 128 instructions, so these voices use triangles. The Arachnid is mono, so the Tri-Chorus's stereo spread is summed."),
        dict(key='warble', group='Pitch modulation', name='Warble', kind='Random drift', bench='Fairfield Circuitry Shallow Water',
             what='Picks random pitch targets at random intervals and glides between them. Nothing repeats, so the ear never learns a cycle.',
             mix='noon is a seasick chorus. Fully wet is a drifting vibrato.',
             knobs=[('Rate', 'average gap between targets', lambda p: secs(0.75 / rate(w, p))),
                    ('Amount', 'swing, share of Time', lambda p: pct(w['DEPTH_MAX'] * p)),
                    ('Time', 'centre delay', lambda p: ms((w['LAG_MIN'] + w['LAG_SPAN'] * p) * 4 * d512))],
             presets=[('Detuned wash', 10, 12, 12, 14), ('Old record', 8, 14, 13, 17), ('Nervous drift', 14, 10, 11, 12)],
             corner='The Shallow Water has a separate Damp knob for the glide. Here the glide follows Rate. Its lowpass gate is left out.'),
        dict(key='tape', group='Pitch modulation', name='Tape', kind='Wow and flutter', bench='Strymon Deco lag deck',
             what='A playback head that wavers: slow wow on the Rate knob, plus a fixed 7 Hz capstan flutter, through two 5 kHz lowpass stages for worn tape. The swing is a fixed number of milliseconds, so turning Time up doubles the guitar without more wobble.',
             mix='noon doubles the guitar with a wavering copy. Fully wet is a warped record.',
             knobs=[('Rate', 'wow speed', lambda p: hz(rate(t, p))),
                    ('Amount', 'speed waver', lambda p: '±%.2f ms' % (t['SWING_MAX'] * p * 2048 / FS * 1000)),
                    ('Time', 'head distance', lambda p: ms(EXP(t['LAG_LO'] + t['LAG_SPAN'] * p) * 2048 / FS * 1000))],
             presets=[('Worn cassette', 9, 11, 9, 15), ('Tape doubler', 10, 10, 15, 12), ('Warped vinyl', 8, 15, 11, 17)],
             corner="The Deco calls 3 to 50 ms of Lag Time tape chorus. The Deco's Wobble is random. This patch is periodic, and Warble is the random one."),
        dict(key='reverse', group='Glitch and cut-up', name='Reverse', kind='Reversed grains with repeats', bench='reverse delay',
             what='Each grain plays the last stretch of audio backwards, and two grains overlap so the reversed stream never gaps. Amount feeds the reversed sound back, so each repeat swells in again.',
             mix='noon layers reversed swells under the guitar. Fully wet is reverse only.',
             knobs=[('Rate', 'playback, in three zones', zone),
                    ('Amount', 'repeats, feedback', lambda p: pct(r['FB_MAX'] * p)),
                    ('Time', 'grain length', lambda p: ms(EXP(r['LEN_LO'] + r['LEN_SPAN'] * p) * 1000))],
             presets=[('Reverse swells', 12, 13, 14, 13), ('Octave-up shimmer', 15, 14, 12, 12), ('Low reverse drone', 9, 15, 16, 14)],
             corner='The zones change at 10:20 and 1:40. Octave-up grains read three times their length back, so grains stop at 320 ms to fit the one second of memory.'),
        dict(key='haze', group='Grain clouds', name='Haze', kind='Scattered grain cloud', bench='Hologram Microcosm Haze, Chase Bliss Mood Slip',
             what='Two grains take turns replaying slices of the last quarter second, each from a random point behind the playhead, so the slices arrive out of order and blur. The cloud feeds back through two diffusers, which smear it further on every pass.',
             mix='noon floats the cloud under the guitar. Fully wet is the cloud alone.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, hz_['P_LO'] + hz_['P_SPAN'] * p))),
                    ('Amount', 'scatter, share of the reach', lambda p: pct(hz_['SCATTER_MAX'] * p)),
                    ('Time', 'grain length', lambda p: ms(0.5 / EXP(hz_['INC_LO'] + hz_['INC_SPAN'] * (1 - p)) / FS * 1000))],
             presets=[('Slow wash', 17, 14, 14, 14), ('Grain fog', 17, 16, 11, 12), ('Smeared echo', 17, 9, 16, 12)],
             corner='Grains reach a fixed %s back. With no Amount, every grain starts there, and Haze is a plain delay with smeared repeats. The feedback is fixed at 40 %%.' % ms(hz_['REACH_S'] * 1000)),
        dict(key='mosaic', group='Pitch shift', name='Mosaic', kind='Octave fragments', bench='Hologram Microcosm Mosaic',
             what='One grain plays the recent past at double speed, an octave up, and the other at half speed, an octave down. They trade off, so you hear octave-up and octave-down fragments of what you played 200 ms ago. Each fragment plays with the odds that Rate sets, so the fragments run from a sparse scatter to a constant stream. Amount feeds them back, and each pass shifts them into wider octaves.',
             mix='noon sets the fragments around the guitar. Fully wet is the fragments alone.',
             knobs=[('Rate', 'fragments that play', lambda p: pct(min(1, mo['P_LO'] + mo['P_SPAN'] * p))),
                    ('Amount', 'cascade, feedback', lambda p: pct(mo['FB_MAX'] * p)),
                    ('Time', 'fragment length', lambda p: ms(EXP(mo['LEN_LO'] + mo['LEN_SPAN'] * p) * 1000))],
             presets=[('Octave sparkle', 17, 12, 15, 13), ('Cascading octaves', 17, 15, 16, 12), ('Granular buzz', 17, 10, 9, 12)],
             corner="The Microcosm's Mosaic mixes speeds and directions freely. Two grains leave room for one octave up and one octave down."),
        dict(key='glitch', group='Glitch and cut-up', name='Glitch', kind='Random stutters', bench='OBNE Parting, Hologram Microcosm Interrupt',
             what='Your signal plays through until a glitch fires. A glitch replays the slice that just ended several times in a row, and after the first repeat each repeat may flip to reversed.',
             mix="fully wet, so the glitches replace your signal. Below full, the steady signal doubles with the FV-1's slightly late copy and sounds a little phasey.",
             knobs=[('Rate', 'glitches per second', lambda p: 'none' if p == 0 else '%.2g/s' % (2 * p * p)),
                    ('Amount', 'repeats, share reversed', lambda p: 'up to %d, %s' % (1 + int(8 * p * 0.99999), pct(g['REV_MAX'] * p))),
                    ('Time', 'slice length', lambda p: ms(EXP(g['SLICE_LO'] + g['SLICE_SPAN'] * p) * 1000))],
             presets=[('Sparse interruptions', 11, 13, 11, 17), ('Tape stutter', 13, 10, 14, 17), ('Broken loop', 15, 16, 9, 17)],
             corner='The Parting picks what enters its delay at random and adds octave glitches. This patch keeps to random stutters and reversals. A glitch ends early once a repeat would read past 0.55 s, so long slices repeat fewer times.'),
        dict(key='phaser', group='Phase modulation', name='Phaser', kind='Four-stage phaser', bench='MXR Phase 90, script logo',
             what="Four allpass stages with a triangle LFO and no feedback, like the script-logo Phase 90. The notches sit at 0.41 and 2.41 times the stage frequency.",
             mix='noon gives the two classic notches. Fully wet is a subtle phase vibrato.',
             knobs=[('Rate', '', lambda p: hz(rate(ph, p))),
                    ('Amount', 'sweep, either way', lambda p: '±%.1f oct' % (ph['DEPTH_MAX'] * 16 * p)),
                    ('Time', 'stage frequency at centre', lambda p: '%.0f Hz' % stage(ph['CENTRE_LO'] + ph['CENTRE_SPAN'] * p))],
             presets=[('Slow swirl', 8, 13, 11, 12), ('Phase 90 classic', 12, 12, 12, 12), ('Phase vibrato', 13, 14, 13, 17)],
             corner="The Phase 90's lowest notches, with its FETs off, sit at 58 and 341 Hz. Noon covers about the same sweep as a Phase 90."),
        dict(key='vibe', group='Phase modulation', name='Vibe', kind='Lamp throb', bench='Shin-ei Uni-Vibe',
             what="Four stages share one lamp but sit far apart, set by the Uni-Vibe's 15 nF, 220 nF, 470 pF and 4.7 nF capacitors. The lamp flashes in short peaks, and the photocells react fast and recover slowly. That uneven pull is the throb.",
             mix="noon is the Uni-Vibe's chorus mode. Fully wet is its vibrato mode.",
             knobs=[('Rate', 'lamp speed', lambda p: hz(rate(vi, p))),
                    ('Amount', 'intensity, either way', lambda p: '±%.1f oct' % ((vi['DEPTH_LO'] + vi['DEPTH_SPAN'] * p) * 16)),
                    ('Time', 'photocell recovery', lambda p: ms(1000 / (EXP(vi['REL_LO'] + vi['REL_SPAN'] * p) * FS)))],
             presets=[('Slow throb', 8, 11, 17, 12), ('Chorus mode', 10, 10, 14, 12), ('Vibrato mode', 12, 11, 13, 17)],
             corner='With Time turned up the photocells never fully recover between flashes, so the sweep hangs near its bright top and dips in short throbs, more so at faster Rates. That is how real photocells behave.'),
        dict(key='flanger', group='Phase modulation', name='Flanger', kind='Slow jet', bench='EHX Electric Mistress',
             what="A very short delay with 35 % feedback and a triangle sweep slow enough for long ambient passes. Time is the flanger's Manual control.",
             mix='noon is the jet sweep. Fully wet is a resonant vibrato.',
             knobs=[('Rate', 'one sweep takes', lambda p: secs(1 / rate(fl, p))),
                    ('Amount', 'swing, share of Time', lambda p: pct(fl['DEPTH_MAX'] * p)),
                    ('Time', 'centre delay', lambda p: ms((fl['LAG_MIN'] + fl['LAG_SPAN'] * p) * d512))],
             presets=[('Glacial sweep', 7.5, 14, 11, 12), ('Mistress classic', 10, 12, 12, 12), ('Filter matrix', 7, 7, 14, 12)],
             corner="All knobs at noon sweep 1.9 to 4.7 ms, close to a Mistress's 0.8 to 6 ms at full depth. The Mistress's Color knob sets the feedback. Here the feedback is fixed. With no Amount, Time sets a fixed comb, like the Mistress's Filter Matrix mode."),
        dict(key='harmonic', group='Volume modulation', name='Harmonic Tremolo Sine', kind='Low and high bands in turn', bench='Fender brownface, Strymon Flint',
             what='The signal splits at 300 Hz into a low and a high band, and the two bands swell in turn. The tone sways between dark and bright while the level stays fairly steady. Time morphs the wave from a sine into a square, like the Boss TR-2\'s Wave knob.',
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which makes it shallower.',
             knobs=[('Rate', '', lambda p: hz(rate(tr, p))),
                    ('Amount', 'how far each band dips', lambda p: pct(tr['DEPTH_LO'] + tr['DEPTH_SPAN'] * p)),
                    ('Time', 'wave', wave('sine', 'rounded square'))],
             presets=[('Gentle pulse', 11, 12, 10, 17), ('Brownface', 13, 14, 12, 17), ('Slow sway', 8, 15, 7, 17)],
             corner="Fender's harmonic bands come from two overlapping filters that meet near 250 Hz. This patch splits the signal cleanly at 300 Hz, so the two bands add up to the dry signal."),
        dict(key='harmonictri', group='Volume modulation', name='Harmonic Tremolo Tri', kind='Low and high bands in turn, triangle', bench='Boss TR-2 wave on a harmonic tremolo',
             what="Harmonic Tremolo Sine with a triangle LFO, the shape the TR-2's Wave knob starts from. Time morphs the wave from a triangle into a square. A sine lingers at its peaks. A triangle moves at a steady speed and turns sharply, so each swell is a straight ramp.",
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which makes it shallower.',
             knobs=[('Rate', '', lambda p: hz(rate(tt, p))),
                    ('Amount', 'how far each band dips', lambda p: pct(tt['DEPTH_LO'] + tt['DEPTH_SPAN'] * p)),
                    ('Time', 'wave', wave('triangle', 'trapezoid'))],
             presets=[('Gentle pulse', 11, 12, 10, 17), ('Brownface', 13, 14, 12, 17), ('Slow sway', 8, 15, 7, 17)],
             corner='Everything but the wave shape is Harmonic Tremolo Sine, including the knob ranges and presets, so the two compare directly.'),
        dict(key='tremolo', group='Volume modulation', name='Tremolo Sine', kind='Volume tremolo', bench='Boss TR-2',
             what='A plain tremolo that swings the volume. Time morphs the wave from a sine into a square, like the TR-2\'s Wave knob, so the pulse goes from a soft throb to a hard chop.',
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which makes it shallower.',
             knobs=[('Rate', '', lambda p: hz(rate(vt, p))),
                    ('Amount', 'how far the volume dips', lambda p: pct(vt['DEPTH_LO'] + vt['DEPTH_SPAN'] * p)),
                    ('Time', 'wave', wave('sine', 'rounded square'))],
             presets=[('Soft throb', 10, 13, 7, 17), ('Rounded pulse', 12, 15, 12, 17), ('Hard chop', 14, 17, 17, 17)],
             corner="The TR-2's Wave knob starts from a triangle, and Tremolo Sine starts from a sine. Tremolo Tri starts from the triangle. At full Time each edge of the square takes 3 ms at 6 Hz."),
        dict(key='tremolotri', group='Volume modulation', name='Tremolo Tri', kind='Volume tremolo, triangle', bench='Boss TR-2',
             what="Tremolo Sine with a triangle LFO, the shape the TR-2's Wave knob starts from. Time morphs the wave from a triangle into a square. A sine lingers at its peaks. A triangle moves at a steady speed and turns sharply, so each swell is a straight ramp.",
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which makes it shallower.',
             knobs=[('Rate', '', lambda p: hz(rate(vtt, p))),
                    ('Amount', 'how far the volume dips', lambda p: pct(vtt['DEPTH_LO'] + vtt['DEPTH_SPAN'] * p)),
                    ('Time', 'wave', wave('triangle', 'trapezoid'))],
             presets=[('Soft throb', 10, 13, 7, 17), ('Rounded pulse', 12, 15, 12, 17), ('Hard chop', 14, 17, 17, 17)],
             corner='Everything but the wave shape is Tremolo Sine, including the knob ranges and presets, so the two compare directly. At full Time each edge of the square takes 5 ms at 6 Hz.'),
        dict(key='slicer', group='Volume modulation', name='Slicer', kind='Tremolo in a pattern', bench='Boss SL-2',
             what="Tremolo Sine at full Time, counted in bars of sixteen cycles. A cycle with a slice pulses like Tremolo's square. A rest keeps the volume down for the whole cycle. Time picks one of eight patterns, so the chop plays a rhythm, not a steady pulse.",
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which fills the rests.',
             knobs=[('Rate', 'one cycle per step', lambda p: hz(rate(si, p))),
                    ('Amount', 'how far the volume dips', lambda p: pct(si['DEPTH_LO'] + si['DEPTH_SPAN'] * p)),
                    ('Time', 'pattern', lambda p: SLICES[min(int(p * 8), 7)])],
             presets=[('Gallop', 12, 15, 9, 17), ('Clave', 13, 17, 12.5, 17), ('Stutter', 14, 14, 16.5, 17)],
             corner="Each eighth of the Time knob is one pattern, and every pattern has rests, since Tremolo Sine already plays a steady pulse. Rate and Amount work as on Tremolo Sine, so a bar at noon takes 3.7 s. The SL-2 has 88 patterns, set by its Type and Variation knobs, with Attack, Duty and tap tempo."),
        dict(key='ratchet', group='Volume modulation', name='Ratchet', kind='Tremolo with drum rolls', bench="a drum machine's ratchets",
             what='A tremolo whose beats roll now and then. At the start of a cycle it may play two, three or four quick pulses in place of one, or skip the pulse. Time sets the odds. A roll always fills one cycle, so the beat never drifts.',
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which makes it shallower.',
             knobs=[('Rate', '', lambda p: hz(rate(ra, p))),
                    ('Amount', 'how far the volume dips', lambda p: pct(ra['DEPTH_LO'] + ra['DEPTH_SPAN'] * p)),
                    ('Time', 'odds a cycle rolls', lambda p: odds(p * p, never='never', every='every cycle'))],
             presets=[('Rare rolls', 12, 15, 10, 17), ('Drum fill', 13, 16, 13, 17), ('Machine gun', 11, 17, 16, 17)],
             corner="A roll is two, three or four pulses or a skipped beat, with equal odds. Rate and Amount work as on Tremolo Sine. The wave is Tremolo Sine's at about 2:00 Time, a rounded square, so the quick pulses stay soft enough not to click."),
        level('momentum', 'Momentum'),
        momentum('momentumpick', 'Momentum Pick',
            'Each pick bends the tremolo speed, and the speed glides back to Rate within about a second. A pick that jumps further above what was ringing bends it more. Right of noon, a pick runs fast and winds down like a spinning coin. Left of noon, a pick runs slow and speeds up, like a ball bouncing to rest. Noon is a steady tremolo.',
            'speed right after a pick',
            lambda c: "The bend follows how far the input's peak level jumps above its average over the last second. A 2 dB jump bends nothing, and a 14 dB jump bends fully. The input level itself does not matter, so a quiet guitar bends as far as a loud one. The Night Wire's Attack mode only speeds the tremolo up. Momentum Pick can also slow it down."),
        dict(key='juliatri', group='Pitch modulation', name='Julia Tri', kind='Chorus / vibrato, triangle', bench='Walrus Audio Julia',
             what="Julia with a triangle LFO, the other shape on the Julia's switch. A sine eases in and out at its turns. A triangle moves at a steady speed and turns sharply, so the pitch holds a fixed detune on each half of the cycle and flips at the turns.",
             mix='noon is chorus, fully wet is vibrato, as on Julia.',
             knobs=[('Rate', '', lambda p: hz(rate(jt, p))),
                    ('Amount', 'swing, share of Time', lambda p: pct(jt['DEPTH_MAX'] * p * p)),
                    ('Time', 'centre delay', lambda p: ms((jt['LAG_MIN'] + jt['LAG_SPAN'] * p) * 1000))],
             presets=[('Classic BBD chorus', 10, 13, 12, 12), ('Seesaw vibrato', 13, 13, 10, 17), ('Slow detune swing', 8, 14, 14, 12)],
             corner='Everything but the wave shape is Julia, including the knob ranges, so the two compare directly.'),
        dict(key='detune', group='Pitch shift', name='Detune', kind='Pitch-shifted double', bench='DigiTech Whammy Detune, Eventide MicroPitch',
             what='Holds one copy a few cents sharp. Against the dry signal it beats steadily and sounds wide and thick, with no wobble. Two read points take turns so the pitch shifter never clicks.',
             mix='noon is the doubled detune. Fully wet is the guitar slightly sharp.',
             knobs=[('Rate', 'drift of the detune', lambda p: hz(rate(dt, p))),
                    ('Amount', 'detune, sharp', lambda p: '%.0f cents' % (50 * p)),
                    ('Time', 'delay before the copy', lambda p: ms(dt['LAG_MAX'] * p * 4096 / FS * 1000))],
             presets=[('Subtle double', 8, 10, 9, 12), ('Wide detune', 10, 12, 12, 13), ('Seasick slapback', 13, 15, 15, 12)],
             corner='The drift swings the detune 30 % either way, so even the slowest Rate is not perfectly static.'),
        dict(key='filter', group='Swells and filters', name='Filter', kind='Swept resonant filter', bench='synth filter with an LFO and an envelope',
             what='A resonant lowpass around 450 Hz that rings a little at its cutoff. The LFO sweeps it, and picking harder pushes it open. Time sets how sluggishly it follows your picking, from a quacky auto-wah to slow blooms.',
             mix='fully wet for the synth sound. Mix at noon blends the dry signal back under the sweep.',
             knobs=[('Rate', 'LFO speed', lambda p: hz(rate(fi, p))),
                    ('Amount', 'LFO sweep, either way', lambda p: '±%.1f oct' % (fi['DEPTH_MAX'] * 16 * p)),
                    ('Time', 'follows your picking in', lambda p: follow(fi['ENV_LO'] + fi['ENV_SPAN'] * p))],
             presets=[('Slow synth sweep', 8, 14, 12, 17), ('Auto-wah', 12, 7, 7, 17), ('Breathing pad', 9, 12, 16, 15)],
             corner='A hard pick opens the filter about two octaves. The resonant peak is about 5 dB, low enough that a hot low note does not clip.'),
        dict(key='warp', group='Pitch modulation', name='Warp', kind='Skewed vibrato', bench='Chase Bliss Warped Vinyl',
             what='A chorus whose LFO rises fast and falls slowly, so the pitch lurches one way and drifts back, like a warped record. Two 4.5 kHz lowpass stages give it a worn tone.',
             mix='noon is a lurching chorus. Fully wet is a warped vibrato.',
             knobs=[('Rate', '', lambda p: hz(rate(wp, p))),
                    ('Amount', 'swing, share of 7 ms', lambda p: pct(wp['DEPTH_MAX'] * p * p)),
                    ('Time', 'share of the cycle rising', lambda p: pct(0.5 - wp['SKEW_MAX'] * p))],
             presets=[('Warped record', 10, 13, 14, 17), ('Lurching chorus', 11, 13, 15, 12), ('Gentle warp', 9, 12, 11, 12)],
             corner="Time here is how far the fall lags behind the rise. At 7:00 the wave is even, like Julia's. The Warped Vinyl can skew both ways. This patch skews one way."),
        dict(key='stretch', group='Freezes and drones', name='Stretch', kind='Time stretch', bench='Chase Bliss Mood stretch',
             what='A playhead creeps through the last second slower than real time, and grains replay from it at normal speed, so the music unfolds slowly at the same pitch. Once the playhead is 0.9 s behind, it jumps back near the present.',
             mix='noon trails the stretch behind the guitar. Fully wet is the stretch alone.',
             knobs=[('Rate', 'playhead speed', lambda p: '%.2fx' % (st['SPEED_LO'] + st['SPEED_SPAN'] * p)),
                    ('Amount', 'smear, feedback', lambda p: pct(st['FB_MAX'] * p)),
                    ('Time', 'grain size', lambda p: ms(0.5 / EXP(st['INC_LO'] + st['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Half-speed smear', 12, 12, 13, 14), ('Frozen crawl', 7, 15, 15, 15), ('Wisps', 10, 13, 10, 12)],
             corner='The FV-1 has one second of memory, so the stretch jumps back near the present every 1 s at the slowest Rate and every 9 s at the fastest. At the slowest Rate the stretch skips nine tenths of what you play.'),
        dict(key='tunnel', group='Freezes and drones', name='Tunnel', kind='Looping drone', bench='Hologram Microcosm Tunnel',
             what='A short loop of what you just played cycles over and over through two diffusers and a lowpass, so it blurs and darkens into a drone that new playing slowly replaces. A slow wander on the loop length keeps it moving.',
             mix='noon puts the drone under the guitar. Fully wet is the drone alone.',
             knobs=[('Rate', 'how fast it wanders', lambda p: hz(rate(tu, p))),
                    ('Amount', 'hold, feedback', lambda p: pct(tu['FB_LO'] + tu['FB_SPAN'] * p)),
                    ('Time', 'loop length', lambda p: ms(EXP(tu['LOOP_LO'] + tu['LOOP_SPAN'] * p) * 1000))],
             presets=[('Hypnotic loop', 10, 14, 10, 13), ('Endless drone', 8, 16, 14, 13), ('Flutter tunnel', 13, 13, 7, 12)],
             corner='At full Amount a single chord holds for many seconds. The feedback turns itself down only once the loop gets loud.'),
        dict(key='dissolve', group='Glitch and cut-up', name='Dissolve', kind='Lo-fi crumble', bench="OBNE Parting's Dissolve",
             what='A sample-and-hold lowers the sample rate, so the sound turns grainy and gains metallic overtones, and random dropouts mute it in chunks as long as Time sets, with short fades.',
             mix='fully wet for the full effect. Mix at noon keeps the dry signal under it, and the dropouts become dips.',
             knobs=[('Rate', 'ticks that drop out', lambda p: pct(di['CHANCE_MAX'] * p * p)),
                    ('Amount', 'sample rate', lambda p: '%.1f kHz' % (2 * EXP(di['DEC_LO'] + di['DEC_SPAN'] * p) * FS / 1000)),
                    ('Time', 'dropout length', lambda p: ms(0.5 / EXP(di['TICK_LO'] + di['TICK_SPAN'] * p) / FS * 1000))],
             presets=[('Old radio', 7, 13, 12, 17), ('Broken tape', 12, 10, 14, 17), ('Crumbling', 15, 15, 9, 17)],
             corner="The Parting's Dissolve also reverses and stretches above its midpoint. This patch keeps to the crush and the dropouts. Stretch covers stretching."),
        dict(key='juliasq', group='Pitch modulation', name='Julia Square', kind='Chorus / vibrato, rounded square', bench='Walrus Audio Julia',
             what='Julia with a rounded square LFO. A delay-based chorus bends the pitch only while the delay moves, so the pitch rests at normal, swoops as the delay flips to its other side, and rests again. Against the dry signal, the two resting delays give two chorus colours that trade places each half-cycle.',
             mix='noon is a chorus that flips between two colours. Fully wet is a vibrato that swoops and rests.',
             knobs=[('Rate', '', lambda p: hz(rate(jq, p))),
                    ('Amount', 'swing, share of Time', lambda p: pct(jq['DEPTH_MAX'] * p * p)),
                    ('Time', 'centre delay', lambda p: ms((jq['LAG_MIN'] + jq['LAG_SPAN'] * p) * 1000))],
             presets=[('Slow colour flip', 8, 14, 13, 12), ('Swoop vibrato', 11, 13, 11, 17), ('Rotary-ish', 14, 12, 12, 13)],
             corner='Each half-cycle rests for two thirds and moves for one third. Everything but the wave shape is Julia, including the knob ranges.'),
        dict(key='arp', group='Pitch shift', name='Arp', kind='Arpeggiated grains', bench='Hologram Microcosm Arp',
             what='Two grains take turns replaying what you just played, stepping through root, fifth, octave, fifth. A faster grain sounds higher, so the steps come back as an arpeggio of whatever you play. Each step plays with the odds that Rate sets, and a step that does not play is a rest. Amount feeds the arpeggio back, and the next grains raise it again into wider cascades.',
             mix='noon sets the arpeggio around the guitar. Fully wet is the arpeggio alone.',
             knobs=[('Rate', 'steps that play', lambda p: pct(min(1, ar['P_LO'] + ar['P_SPAN'] * p))),
                    ('Amount', 'repeats, feedback', lambda p: pct(ar['FB_MAX'] * p)),
                    ('Time', 'one step every', lambda p: ms(EXP(ar['LEN_HI'] + ar['LEN_SPAN'] * (p - 1)) * 500))],
             presets=[('Slow arpeggio', 17, 11, 15, 13), ('Sparkle cascade', 17, 15, 12, 12), ('Fast glitter', 17, 12, 9, 12)],
             corner="The Microcosm's Arp has several patterns and follows your note onsets. This patch runs one pattern at a steady rate."),
        dict(key='hold', group='Freezes and drones', name='Hold', kind='Auto-freeze pad', bench='a freeze pedal that latches itself',
             what='While you play, a light grain cloud follows you. When your playing falls below half its recent peak, recording stops and the grains keep scattering over the 148 ms before the stop, so that moment holds as a pad. Each grain plays with the odds that Rate sets, and a silent grain leaves a gap. A note louder than that threshold lets the pad go with a short crossfade.',
             mix='noon lays the pad under the guitar. Fully wet is the pad alone.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, ho['ODDS_LO'] + ho['ODDS_SPAN'] * p))),
                    ('Amount', 'pad fade, time constant', lambda p: 'holds' if p > 0.99 else secs(2 / (0.999 - p) ** 2)),
                    ('Time', 'grain length', lambda p: ms(EXP(ho['LEN_LO'] + ho['LEN_SPAN'] * p) * 1000))],
             presets=[('Chord pad', 17, 17, 14, 13), ('Frozen instant', 17, 17, 15, 14), ('Fading wake', 17, 12, 12, 12)],
             corner='A ringing chord freezes about a second in, while it is still full, because the peak falls back slower than a note dies. Hum and silence below about -60 dB never restart recording, so the pad holds through a pause. The level matches Julia with every grain playing.'),
        dict(key='drift', group='Grain clouds', name='Drift', kind='Grain cloud on worn tape', bench='Haze, with tape wear',
             what='The Haze cloud, with a dark lowpass in its feedback, so every pass dulls like a tape copied again. A slow 0.7 Hz wow drifts the pitch a few cents, and now and then the tape drops out for half a grain.',
             mix='noon floats the cloud under the guitar. Fully wet is the cloud alone.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, dr['P_LO'] + dr['P_SPAN'] * p))),
                    ('Amount', 'wear: wow, dropouts', lambda p: '±%.0f ct, %s' % (wow(dr, p), pct(dr['DROP_MAX'] * p))),
                    ('Time', 'grain length', lambda p: ms(0.5 / EXP(dr['INC_LO'] + dr['INC_SPAN'] * (1 - p)) / FS * 1000))],
             presets=[('Worn tape cloud', 17, 12, 14, 13), ('Old memory', 17, 15, 15, 14), ('Faint wobble wash', 17, 9, 12, 12)],
             corner='Grains start %s to %s back, a fixed reach and scatter. The feedback is fixed at 50 %%. A dropout carries into the repeats, the way a crease on tape does.' % (ms((1 - dr['SCATTER']) * dr['REACH_S'] * 1000), ms((1 + dr['SCATTER']) * dr['REACH_S'] * 1000))),
        dict(key='octavecloud', group='Grain clouds', name='Octave Down Cloud', kind='Wash with rare octave grains', bench='Haze, with octave-down grains',
             what='A grain cloud that feeds back through four diffusers into a smooth bed. Now and then a grain plays at half speed, an octave down, and the feedback can carry it once more, two octaves down. One octave grain in eight plays at double speed instead, an octave up, as a glitch.',
             mix='noon floats the wash under the guitar. Fully wet is the wash alone.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, sp['P_LO'] + sp['P_SPAN'] * p))),
                    ('Amount', 'octave grains, 1 in 8 of them up', lambda p: 'none' if p == 0 else '1 in %.0f' % (1 / (sp['ODDS_MAX'] * p))),
                    ('Time', 'grain length', lambda p: ms(EXP(sp['LEN_LO'] + sp['LEN_SPAN'] * p) * 1000))],
             presets=[('Rare octave drops', 17, 9, 12, 12), ('Octave bed', 17, 13, 14, 13), ('Sparse long grains', 10, 15, 16, 14)],
             corner='At noon the octave down sits about 8 dB under the note. Grains reach 106 ms back, up to 80 % either side, and the feedback is fixed at 50 %. Octave grains start in the nearer part of that scatter, because one random number picks both. The level is set with every grain playing, so at lower Rates the wash sits quieter.'),
        dict(key='chance', group='Glitch and cut-up', name='Chance', kind='Random catches in an echo', bench="OBNE Parting's Chance",
             what='Only random slices of your playing get into the echo. Each grain of the echo plays its slice forwards or backwards, 50/50, and the repeats smear through two diffusers into a wash.',
             mix='noon layers the catches over the guitar. Fully wet is the catches alone, silent until something is caught.',
             knobs=[('Rate', 'slices caught', lambda p: 'none' if p == 0 else 'every slice' if p * p > 0.99 else '1 in %.0f' % (1 / (p * p))),
                    ('Amount', 'repeats, feedback', lambda p: pct(ch['FB_MAX'] * p)),
                    ('Time', 'echo time', lambda p: ms(EXP(ch['D_LO'] + ch['D_SPAN'] * p) * 1000))],
             presets=[('Caught fragments', 12, 13, 13, 13), ('Rare ghosts', 10, 15, 16, 13), ('Washed catches', 15, 16, 11, 12)],
             corner='A slice is half the echo time. The level matches Julia with every slice caught, so at lower Rates Chance sits quieter. The feedback turns itself down as the echo gets loud.'),
        dict(key='rewind', group='Glitch and cut-up', name='Rewind', kind='Forwards melting into backwards', bench='a tape rocked back and forth',
             what='Grain A plays forwards from a point about 63 ms behind the playhead. Halfway through it, grain B starts at the point A has reached and plays backwards while A fades out, so the music turns around inside a crossfade. Every half grain gets a random length, so the turns never fall on a beat. Each grain plays with the odds that Rate sets, and a silent grain leaves a gap. A slow wow drifts the pitch 5 cents.',
             mix='noon rocks the grains under the guitar. Fully wet is the rewind alone.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, rw['ODDS_LO'] + rw['ODDS_SPAN'] * p))),
                    ('Amount', 'repeats, feedback', lambda p: pct(rw['FB_MAX'] * p)),
                    ('Time', 'grain length', lambda p: ms(0.5 / EXP(rw['INC_LO'] + rw['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Slow turns', 17, 11, 15, 13), ('Rocking tape', 17, 14, 12, 14), ('Fast fold-back', 17, 10, 9, 12)],
             corner='The grain length is an average. Each half grain is stretched or shrunk by up to a sixth of an octave. Forward grains start 44 ms to 82 ms back. Repeats fold the grains again, so each pass mixes forwards and backwards further. The level matches Julia with every grain playing.'),
        dict(key='shards', group='Glitch and cut-up', name='Shards', kind='Dry cut-up', bench='a tape cut up and spliced',
             what='One voice plays fragments of the last second back to back, each from a random point 50 to 450 ms back. Some fragments play backwards, and some stay silent, which leaves gaps. Short fades keep the cuts clean, and there is no feedback or wash.',
             mix='noon scatters the fragments over the guitar. Fully wet is the cut-up alone, silent in the gaps.',
             knobs=[('Rate', 'fragments that play', lambda p: pct(0.5 + 0.5 * p)),
                    ('Amount', 'share backwards', lambda p: pct(sh['REV_HALF'] * (1 + p))),
                    ('Time', 'fragment length', lambda p: ms(0.5 / EXP(sh['INC_LO'] + sh['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Sparse shards', 7, 9, 13, 14), ('Cut-up tape', 13, 7, 15, 17), ('Backwards confetti', 9, 15, 9, 13)],
             corner='The level matches Julia with every fragment playing, so at lower Rates Shards sits quieter. Each fade lasts a sixteenth of the fragment.'),
        dict(key='parting', group='Glitch and cut-up', name='Parting', kind='Random catches with octave jumps', bench="OBNE Parting's Chance and Glitch",
             what='Only random slices of your playing get into the echo. At each slice the clock may jump, and a jumped grain plays at double speed, an octave up, or half speed, an octave down. The repeats smear through two diffusers, and a jumped repeat can jump again.',
             mix='noon layers the catches over the guitar. Fully wet is the catches alone, silent until something is caught.',
             knobs=[('Rate', 'glitch: clock jumps', lambda p: odds(pt['GLITCH_MAX'] * p * p, every='every slice')),
                    ('Amount', 'chance: slices caught', lambda p: odds(p * p)),
                    ('Time', 'echo time', lambda p: ms(EXP(pt['D_LO'] + pt['D_SPAN'] * p) * 1000))],
             presets=[('Octave ghosts', 12, 12, 13, 13), ('Glitch storm', 15, 15, 10, 12), ('Rare jumps', 10, 13, 15, 13)],
             corner='The Parting also doubles and halves its modulation clock. A wow does not fit in the 128 instructions next to the catches, so this patch keeps to the octave jumps. The repeats are fixed at 60 %. The level matches Julia with every slice caught.'),
        dict(key='pattern', group='Glitch and cut-up', name='Pattern', kind='Looping cut-up', bench='a cut-up that locks into a groove',
             what='Fragments of the last second play in bars of eight steps. Each step plays a fragment from a random point, forwards or backwards, or rests. The choices repeat every bar, so the cut-up loops as a rhythm that keeps re-slicing what you play, until it mutates into a new pattern.',
             mix='noon sets the pattern over the guitar. Fully wet is the pattern alone, silent on its rests.',
             knobs=[('Rate', 'new pattern', lambda p: odds(p * p, never='never', every='every bar')),
                    ('Amount', 'steps that play', lambda p: pct(p)),
                    ('Time', 'step length', lambda p: ms(0.5 / EXP(pa['INC_LO'] + pa['INC_SPAN'] * int(min(p, 0.99999) * 64) / 64) / FS * 1000))],
             presets=[('Locked groove', 7, 13, 13, 13), ('Shifting cut-up', 12, 14, 12, 14), ('Sparse ritual', 10, 10, 15, 15)],
             corner='A bar is eight steps, and about 3 in 8 steps play backwards. Time moves in 64 steps so knob noise cannot shift the timing. The level matches Julia with every step playing.'),
        dict(key='backwash', group='Grain clouds', name='Backwash', kind='Reversed grain cloud', bench='Drift, played backwards',
             what='A grain cloud where every grain plays its slice backwards with a long fade in and out, so notes swell in reversed and blur together. Amount feeds the cloud back through two diffusers into a wash. A slow wow drifts the pitch 4 cents.',
             mix='noon floats the reversed cloud under the guitar. Fully wet is the cloud alone.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, bw['P_LO'] + bw['P_SPAN'] * p))),
                    ('Amount', 'wash, feedback', lambda p: pct(bw['FB_MAX'] * p)),
                    ('Time', 'grain length', lambda p: ms(0.5 / EXP(bw['INC_LO'] + bw['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Reverse tide', 17, 13, 13, 13), ('Backwards fog', 17, 16, 10.5, 14), ('Clean reverse swells', 17, 8, 14.5, 12)],
             corner='Grains reach 86 ms back, up to 40 % either side. A reversed grain reads twice its length of memory, so grains stop at 300 ms. The level is set with every grain playing, so at lower Rates Backwash sits quieter.'),
        dict(key='tide', group='Grain clouds', name='Tide', kind='Breathing grain cloud', bench='Drift and Shards on a slow tide',
             what='A grain cloud on a slow random tide. At full tide every grain plays and the cloud feeds back into a dense wash. As the tide ebbs, more grains stay silent and the feedback drops, so the cloud thins into sparse, separate fragments. The tide wanders on its own.',
             mix='noon floats the cloud under the guitar. Fully wet is the cloud alone.',
             knobs=[('Rate', 'tide smoothing', lambda p: secs(1 / (EXP(ti['R_LO'] + ti['R_SPAN'] * p) * FS))),
                    ('Amount', 'how far it ebbs', lambda p: pct(p)),
                    ('Time', 'how far back it reaches', lambda p: ms(EXP(ti['REACH_LO'] + ti['REACH_SPAN'] * p) * 1000))],
             presets=[('Slow breath', 9, 14, 13, 13), ('Restless sea', 14, 15, 12, 13), ('Dense haze', 11, 8, 14, 13)],
             corner='Grains are 150 ms. At full tide the feedback is 70 %. At the lowest tide about 1 grain in 7 plays and the feedback stops. The level is set at full tide, so an ebbing tide is quieter as well as sparser.'),
        dict(key='catch', group='Glitch and cut-up', name='Catch', kind='Your notes caught in an echo', bench='Chance, played by your picking',
             what='Each new note you play gets caught in an echo: the next slice of it gets in, and nothing else does. Each grain of the echo plays its slice forwards or backwards, 50/50, and the repeats smear through two diffusers into a wash.',
             mix='noon layers the catches over the guitar. Fully wet is the catches alone, silent until a note is caught.',
             knobs=[('Rate', 'jump that counts as a new note', lambda p: '%.0f dB' % (16 * 20 * math.log10(2) * (ca['J_LO'] - ca['J_SPAN'] * p))),
                    ('Amount', 'repeats, feedback', lambda p: pct(ca['FB_MAX'] * p)),
                    ('Time', 'echo time', lambda p: ms(EXP(ca['D_LO'] + ca['D_SPAN'] * p) * 1000))],
             presets=[('Every note echoes', 14, 12, 13, 13), ('Only hard picks', 9, 14, 15, 13), ('Note wash', 13, 16, 11, 12)],
             corner='A slice is half the echo time. A catch starts at the next slice after the note, so it holds the note just after its attack. A note counts once, however long its attack. If notes go uncaught, turn Rate up. If chorus or sustain trigger catches, turn it down.'),
        dict(key='undertow', group='Grain clouds', name='Undertow', kind='Reversed cloud that ducks', bench='Backwash, ducked under your playing',
             what='The reversed grain cloud of Backwash. Each grain plays with the odds that Rate sets, so the cloud runs from sparse swells to an unbroken cloud. Each new note pushes the cloud down, further the harder the note starts, up to 20 dB. It stays down for 445 ms, then rises back over half a second. Keep playing and the guitar sits on top. Hold a note or stop, and the cloud comes up around it.',
             mix='noon floats the cloud under the guitar. Fully wet is the cloud alone, which goes quiet while you play.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, 0.5 + 0.51 * p))),
                    ('Amount', 'wash, feedback', lambda p: pct(un['FB_MAX'] * p)),
                    ('Time', 'grain length', lambda p: ms(0.5 / EXP(un['INC_LO'] + un['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Fills the gaps', 17, 13, 13, 13), ('Slow undertow', 17, 15, 14.5, 14), ('Sparse swells', 8, 11, 10.5, 13)],
             corner='A new note is the level jumping 2 dB within 15 ms. A 3.5 dB jump sinks the cloud halfway and 5 dB sinks it fully, so a chorused note that wavers barely moves it. The cloud keeps forming while it is down, so it rises full. Unlike Backwash, the grains reach a fixed 150 ms to 350 ms back, and there is no wow.'),
        dict(key='scramble', group='Glitch and cut-up', name='Scramble', kind='Tremolo that cuts up time', bench='a tremolo whose pulses come loose',
             what='A full-depth tremolo. As Amount rises, more pulses play a slice from up to a second ago instead of the present, at normal speed and pitch, so the tremolo turns into a cut-up in time with the pulse.',
             mix='Mix is the depth: noon is a half-depth tremolo, and fully wet is full depth.',
             knobs=[('Rate', 'tremolo speed', lambda p: hz(EXP(sc['INC_LO'] + sc['INC_SPAN'] * p) * 2 * FS)),
                    ('Amount', 'pulses from the past', lambda p: pct(p)),
                    ('Time', 'how far back', lambda p: ms((sc['NEAR'] + EXP(sc['R_LO'] + sc['R_SPAN'] * p)) * 1000))],
             presets=[('Loose pulse', 13, 10, 11, 13), ('Stutter tape', 15, 14, 13, 14), ('Slow shuffle', 9, 16, 16, 15)],
             corner='Each pulse fades in and out by a triangle, so the tremolo is soft rather than choppy. The pulses peak at the dry level. A pulse from the past starts at least 50 ms back.'),        dict(key='splinter', group='Glitch and cut-up', name='Splinter', kind='Cut-up with octave bends', bench="Shards with Parting's glitch",
             what='Shards, with some fragments bent. One voice plays fragments of the last second back to back, each from a random point 50 to 450 ms back, and some stay silent. As Amount rises, more fragments are bent: half of those play backwards, a quarter an octave up and a quarter an octave down.',
             mix='noon scatters the fragments over the guitar. Fully wet is the cut-up alone, silent in the gaps.',
             knobs=[('Rate', 'fragments that play', lambda p: pct(min(1, 0.25 + 0.76 * p))),
                    ('Amount', 'share bent', lambda p: pct(sl['BEND_MAX'] * p)),
                    ('Time', 'fragment length', lambda p: ms(0.5 / EXP(sl['INC_LO'] + sl['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Splintered tape', 15, 14, 12, 14), ('Sparse bends', 10, 11, 14, 13), ('Octave confetti', 14, 17, 9, 13)],
             corner='An octave-up fragment starts one fragment further back, so it ends where a plain one starts. A lowpass at 5 kHz smooths the octave-down steps. The level matches Julia with every fragment playing.'),
        dict(key='stutter', group='Glitch and cut-up', name='Stutter', kind='Tremolo through a dark echo', bench='Scramble through a dark echo',
             what='Scramble with repeats. A full-depth tremolo chops your playing and an echo of it. As Amount rises, the repeats grow, and more pulses play a slice from back within the echo time instead of the present. When you stop, the pulses keep chopping the repeats as they fade.',
             mix='Mix is the depth: noon is a half-depth tremolo, and fully wet is full depth.',
             knobs=[('Rate', 'tremolo speed', lambda p: hz(EXP(su['INC_LO'] + su['INC_SPAN'] * p) * 2 * FS)),
                    ('Amount', 'pulses from the past', lambda p: pct(p)),
                    ('Time', 'echo time', lambda p: ms((su['NEAR'] + EXP(su['R_LO'] + su['R_SPAN'] * p)) * 1000))],
             presets=[('Chopped echo', 12, 13, 13, 14), ('Fading stutter', 15, 15, 11, 15), ('Slow smear', 9, 16, 16, 14)],
             corner='Amount also sets the feedback, up to 70 %, so with no Amount there are no repeats. Each repeat passes two diffusers and a lowpass at 3.6 kHz. A pulse from the past starts at least 50 ms back.'),
        dict(key='ebb', group='Glitch and cut-up', name='Ebb', kind='Rewind that ducks', bench='Rewind, ducked under your playing',
             what="Rewind's turning grains. Each grain plays forwards from about 63 ms back, then turns and plays backwards inside a crossfade. Each grain plays with the odds that Rate sets, so the turns run from sparse to constant. Each new note pushes the grains down, further the harder the note starts, up to 20 dB. They stay down for 445 ms, then rise back over half a second.",
             mix='noon rocks the grains under the guitar. Fully wet is the grains alone, which go quiet while you play.',
             knobs=[('Rate', 'grains that play', lambda p: pct(min(1, 0.25 + 0.76 * p))),
                    ('Amount', 'repeats, feedback', lambda p: pct(eb['FB_MAX'] * p)),
                    ('Time', 'grain length', lambda p: ms(0.5 / EXP(eb['INC_LO'] + eb['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Under the pick', 17, 12, 13, 13), ('Slow rock', 17, 14, 15, 14), ('Quick turns', 17, 10, 10, 13)],
             corner='A new note is the level jumping 2 dB within 15 ms. A 3.5 dB jump sinks the grains halfway and 5 dB sinks them fully. Unlike Rewind, the grains start a fixed 63 ms back, and there is no wow.'),
        dict(key='brake', group='Glitch and cut-up', name='Brake', kind='Random tape stops', bench='a tape machine losing power',
             what='Every so often the sound winds down like a tape machine losing power. The tape slows steadily across a slot, so the pitch and the level fall, then the live signal snaps back in a 16 ms crossfade. Between brakes the guitar passes straight through. A brake never follows a brake.',
             mix='fully wet brakes the whole guitar. Noon keeps the dry guitar going while a copy winds down under it.',
             knobs=[('Rate', 'odds a slot brakes', lambda p: odds(br['ODDS_MAX'] * p * p)),
                    ('Amount', 'speed at the end', lambda p: 'stop' if p > 0.99 else pct(1 - p)),
                    ('Time', 'slot, brake length', lambda p: ms(0.5 / EXP(br['INC_LO'] + br['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Power cuts', 11, 17, 12, 17), ('Drunk tape', 13, 10, 14, 17), ('Stutter stops', 15, 15, 9, 17)],
             corner='A tape head puts out less as the tape slows, so the level falls with the speed, and a full stop ends in silence. Brakes start on a grid of Time-long slots, so short slots give quick bursts of brakes. The pitch only ever falls. Brake does not use the FV-1 pitch shifter.'),
        dict(key='melt', group='Pitch modulation', name='Melt', kind='Notes that melt into vibrato', bench="Julia's D-C-V knob, turned by your playing",
             what="Each new note comes out dry. While it rings, the output crossfades into Julia Sine's vibrato, through a chorus on the way, so held notes and chords melt as they fade. A new note snaps back to dry within about 20 ms.",
             mix='fully wet is the whole melt, from dry to vibrato. Noon keeps the dry guitar under it, so the melt only reaches a chorus.',
             knobs=[('Rate', 'wobble speed', lambda p: hz(rate(me, p))),
                    ('Amount', 'swing, share of 6.8 ms', lambda p: pct(me['DEPTH_MAX'] * p * p)),
                    ('Time', 'half melted after', lambda p: secs(1.678 / (0.5 * EXP(me['M_LO'] + me['M_SPAN'] * p) * FS)))],
             presets=[('Slow melt', 10, 14, 14, 17), ('Seasick tails', 13, 15, 10, 17), ('Quick wilt', 12, 13, 8, 17)],
             corner='A new note is the level jumping 2 dB within 15 ms, as in Undertow. A 3.5 dB jump un-melts halfway and 5 dB fully, so a wavering note keeps melting. Time counts from when the attack settles, about 0.1 s after the pick. The centre delay is fixed at 6.8 ms, just past Julia at noon.'),
        dict(key='cloud', group='Grain clouds', name='Grain Cloud', kind='Random grains at random speeds', bench="Walrus Audio Qi's Grain Cloud",
             what='Two grains take turns, and each new grain draws three things at random. Whether it plays, so the cloud runs from sparse accents to a dense swarm. Where it starts, anywhere in the last second, so the cloud scrambles your last phrase. And how it plays: forwards, backwards, at half speed an octave down, or at double speed an octave up, like a tape. The cloud feeds back through two diffusers, so later grains catch earlier ones.',
             mix='noon sets the cloud around the guitar. Fully wet is the cloud alone, silent between sparse grains.',
             knobs=[('Rate', 'grains that play', lambda p: pct(gc['P_LO'] + gc['P_SPAN'] * p)),
                    ('Amount', 'speeds', lambda p: 'x1 %s, x2 %s' % (pct((1 - p) ** 2), pct(p * p))),
                    ('Time', 'grain length', lambda p: ms(EXP(gc['LEN_LO'] + gc['LEN_SPAN'] * p) * 1000))],
             presets=[('RNDM swarm', 14, 12, 12, 12), ('x2 sparkle', 12, 17, 10, 12), ('Sparse accents', 8, 12, 14, 13)],
             corner="At noon Amount plays the Qi's RNDM: x1, backwards, x0.5 and x2 a quarter of the grains each. Full Amount plays every grain at x2, the Qi's x2. Each grain fades over an eighth of its length. The feedback is fixed at 45 %, through a 3.6 kHz lowpass."),
        dict(key='notestutter', group='Glitch and cut-up', name='Note Stutter', kind='Every note stutters', bench="Chase Bliss Onward's Glitch side",
             what='Each new note is recorded from just before the pick, and the slice repeats right after it, so every note you play stutters in time with your playing. Each repeat is quieter than the last. Rate adds errors: a repeat may drop out, play backwards, or play at half speed, an octave down. The program stays silent while a note records.',
             mix='noon sets the stutters around the guitar. Fully wet is the stutters alone, silent between notes.',
             knobs=[('Rate', 'errors', lambda p: odds(ns['ERR_MAX'] * p, every='every repeat')),
                    ('Amount', 'repeats: gain each repeat', lambda p: 'endless' if p > 0.99 else pct(ns['D_LO'] + ns['D_SPAN'] * p)),
                    ('Time', 'slice length', lambda p: ms(EXP(ns['S_LO'] + ns['S_SPAN'] * p) * 1000))],
             presets=[('Stutter', 10, 12, 11, 13), ('Broken repeats', 16, 14, 12, 13), ('Endless note', 12, 17, 13, 12)],
             corner='A new note is the treble rising 4 dB above its 100 ms level, so it catches arpeggios over ringing strings. A note is caught only after the last one has repeated twice, so fast playing skips notes. At full Amount a slice repeats until the next note.'),
        dict(key='strum', group='Glitch and cut-up', name='Strum', kind='Your last three notes, re-picked', bench="Hologram Microcosm's Strum",
             what='The program keeps your last three notes, each from just before its pick. A clock replays them in turn, newest first, one note per tick, each cut clean. So your last notes come back as a fast arpeggio or a slow chain, with no pitch shifting. Each new note takes over at the next tick and repeats while it moves into its slot, so fast playing stutters each new note, and the chain walks back through the older notes when you leave space.',
             mix='noon sets the chain around the guitar. Fully wet is the chain alone.',
             knobs=[('Rate', 'ticks that play', lambda p: pct(1 - sr['REST_MAX'] * (1 - p))),
                    ('Amount', 'gain each tick', lambda p: 'never fades' if p > 0.99 else pct(sr['D_LO'] + sr['D_SPAN'] * p)),
                    ('Time', 'tick', lambda p: ms(EXP(sr['P_LO'] + sr['P_SPAN'] * p) * 1000))],
             presets=[('Quick strum', 17, 12, 10, 12), ('Broken chain', 10, 14, 12, 13), ('Endless arpeggio', 15, 17, 12, 12)],
             corner='A note is caught only after the last one has moved into its slot, 200 ms later, so notes can come five a second. The rests are spread evenly, not at random. At full Amount the chain loops your last three notes until you play again.'),
        dict(key='roll', group='Glitch and cut-up', name='Buffer Roll', kind='Catches that roll faster and faster', bench="a drum machine's roll",
             what='At random slice ends, the program replays the slice you just played, then its first half twice, its first quarter four times and its first eighth eight times, so the catch stutters faster and faster into a buzz. Rolls come in random lengths. Between rolls the program is silent.',
             mix='noon sets the rolls over the guitar. Fully wet is the rolls alone, silent between them.',
             knobs=[('Rate', 'slices that roll', lambda p: pct(ro['P_MAX'] * p)),
                    ('Amount', 'deepest roll', lambda p: '1 stage' if p < 0.25 else 'up to %d stages' % math.ceil(4 * p - 1e-9)),
                    ('Time', 'slice length', lambda p: ms(EXP(ro['L_LO'] + ro['L_SPAN'] * p) * 1000))],
             presets=[('Rare rolls', 10, 15, 12, 12), ('Drum fill', 14, 17, 11, 13), ('Repeat the slice', 12, 7, 14, 12)],
             corner='Each stage lasts one slice, so a four-stage roll lasts four slices. Each repeat fades over 2 ms. The slices run on a free clock, not on your notes.'),
        dict(key='freezeshards', group='Freezes and drones', name='Freeze Shards', kind='Your last note, frozen into fragments', bench="Chase Bliss Onward's Freeze side",
             what="Each new note is recorded for a quarter second, and then the recording freezes. The frozen note plays back as fragments, each from a random point in the note, at normal speed or an octave down, like the Qi's Grain Cloud on a frozen note. The freeze swells in over about half a second, holds for 2 seconds after the note and fades out over 1 more, so it rises when you leave space and ends by itself. Your next note starts a new freeze.",
             mix='noon sets the freeze around the guitar. Fully wet is the freeze alone, silent while you play.',
             knobs=[('Rate', 'fragments that play', lambda p: pct(fs['P_LO'] + fs['P_SPAN'] * p)),
                    ('Amount', 'fragments an octave down', lambda p: pct(p)),
                    ('Time', 'fragment length', lambda p: ms(EXP(fs['LEN_LO'] + fs['LEN_SPAN'] * p) * 1000))],
             presets=[('Long shards', 13, 7, 16, 12), ('Dense freeze', 16, 9, 14, 12), ('Octave freeze', 14, 15, 15, 12)],
             corner='A new note mutes the freeze within 10 ms. Notes closer than 0.25 s apart never freeze, so the freeze waits for a pause. The freeze never fades on its own.'),
        dict(key='chanceloop', group='Glitch and cut-up', name='Chance Looper', kind='A loop that catches random slices', bench="OBNE Parting's Chance above noon",
             what='A loop of eight slices runs all the time. At each slice, with the odds that Amount sets, the loop records what you play now in place of what it held, so it slowly turns into a mosaic of the last things you played. At each slice the playback may also glitch: backwards, an octave down or an octave up. A glitch changes only what you hear, never the loop.',
             mix='noon sets the loop around the guitar. Fully wet is the loop alone.',
             knobs=[('Rate', 'glitch: odds a slice glitches', lambda p: odds(0.5 * p * p, never='never')),
                    ('Amount', 'chance: slices that record', lambda p: odds(p * p, never='none, the loop holds')),
                    ('Time', 'loop length', lambda p: secs(8 * EXP(cl['S_LO'] + cl['S_SPAN'] * p)))],
             presets=[('Slow mosaic', 11, 11, 14, 12), ('Glitch loop', 15, 12, 12, 13), ('Catch and hold', 12, 9, 13, 12)],
             corner='When you stop playing, random slices record silence and the loop empties. Turn Amount down to hold what the loop has. Half the glitches play backwards and a quarter each play an octave down and an octave up. The slice after a glitch always plays plain, so at full Rate a third of the slices glitch.'),
        dict(key='tempofreeze', group='Freezes and drones', name='Tempo Freeze', kind='Your last note, frozen into fragments on your beat', bench="Chase Bliss Onward's Freeze side",
             what="Each new note is recorded for a quarter second, and then the recording freezes. The frozen note plays back as fragments, each from a random point in the note, at normal speed, an octave down or an octave up. The fragments start on a grid. The grid's beat is the time between your last two notes, and the grid restarts at each note, so the freeze grooves with what you just played. A step longer than 200 ms plays a 200 ms fragment and then rests until the next step. The freeze swells in over about half a second. Two seconds after your last note it fades out over one second, so it ends by itself.",
             mix='noon sets the freeze around the guitar. Fully wet is the freeze alone, silent while you play.',
             knobs=[('Rate', 'fragments that play', lambda p: pct(tf['P_LO'] + tf['P_SPAN'] * p)),
                    ('Amount', 'fragments an octave down, up', lambda p: '%s, %s' % (pct(p / 2), pct(p / 2))),
                    ('Time', 'grid step', lambda p: ('a quarter beat', 'a third of a beat', 'half a beat', 'a whole beat')[min(int(4 * p), 3)])],
             presets=[('Quarter beats, dense', 15, 7, 8, 12), ('Triplets with octaves', 14, 13, 11, 12), ('Sparse half beats', 10, 9, 13, 12)],
             corner='The beat is the time between your last two notes when it is 150 ms to 1.95 s. Before your second note the beat is about 500 ms. A note within 150 ms of the last one, such as a strum or a double hit, counts as the same note. A pause longer than 1.95 s keeps the old beat. Each fragment lasts 15/16 of its step, at most 200 ms, and an octave-up fragment lasts half that. A new note mutes the freeze within 10 ms and starts it again. Notes closer than 0.25 s apart never freeze.'),
        dict(key='swarm', group='Freezes and drones', name='Swarm', kind='Cloud of short echoes', bench="the EQD Afterneath",
             what='Up to six echoes sit along one delay line, close together for a cavern or far apart for scattered repeats. The farthest echo feeds back through two diffusers, so the swarm builds into a wash. The spacing glides behind the knob, so turning Time bends the whole cloud in pitch.',
             mix='noon sets the swarm around the guitar. Fully wet is the swarm alone.',
             knobs=[('Rate', 'echoes that play', lambda p: '%.1f' % (1 + 5 * p)),
                    ('Amount', 'feedback', lambda p: pct(sm['FB_MAX'] * (1 - (1 - p) ** 2))),
                    ('Time', 'echo spacing', lambda p: '%.0f ms' % (EXP(sm['SP_LO'] + sm['SP_SPAN'] * p) / 6 * 1000))],
             presets=[('Cavern', 14, 13, 9, 13), ('Scattered repeats', 12, 9, 16, 12), ('Endless swarm', 17, 17, 12, 14)],
             corner='Each echo also has a fixed offset of 0 to 61 ms, so short spacings still scatter instead of ringing as a comb. The echoes are read without interpolation, so a gliding swarm is grainy. The sum is turned down as Rate adds echoes, so the level stays about the same.'),
        dict(key='accentfreeze', group='Freezes and drones', name='Accent Freeze', kind='Freeze that a hard pick replaces', bench="the Chase Bliss Dark World's Black mode",
             what='A reverb that holds a frozen pad. Play softly and the pad stays, so you play over it. Pick hard and the old pad clears, and what you play next freezes in its place, so you change the drone by digging in. The first note after a pause counts as a hard pick too.',
             mix='noon plays you over the pad. Fully wet is the pad alone, silent until the first note.',
             knobs=[('Rate', 'how hard a pick must be', lambda p: '%.1f dB over your recent picks' % ((af['J_LO'] + af['J_SPAN'] * p) * 16 * 6.02)),
                    ('Amount', 'pad decay', lambda p: 'endless' if p > 0.9 else secs(3 * 0.1685 / -math.log10(af['KRT_MAX'] - af['KRT_SPAN'] * (1 - p) ** 4))),
                    ('Time', 'how long the pad listens after a hard pick', lambda p: secs(1 / (EXP(af['KW_LO'] + af['KW_SPAN'] * p) * FS)))],
             presets=[('Chord changer', 10, 16, 9, 13), ('Phrase sampler', 13, 14, 16, 12), ('Short-lived pads', 15, 8, 11, 14)],
             corner='The pad is a reverb with a near-unity loop. A hard pick glides the loop gain to zero over about 40 ms and holds it there until 0.4 s, which clears the old pad, then ramps it back over 0.4 s, so the pick click dies with the old pad and the ringing note freezes. No hard pick counts in the 0.8 s after another. The detector compares each pick with a held level of your recent picks, which sinks 3 dB a second.'),
        dict(key='tempostutter', group='Glitch and cut-up', name='Tempo Stutter', kind='Every note stutters on your beat', bench='Note Stutter, locked to your playing',
                     what='Each new note is recorded from just before the pick. The time between your last two notes is the beat, and the slice repeats on a grid of that beat that restarts at each note, so the repeats land on the rhythm you just played. Time picks the grid step. Each repeat is quieter than the last. Rate adds glitches: a repeat may play an octave down, play an octave up and half as long, or drop out. The program is silent from each note to its first repeat.',
                     mix='noon sets the repeats around the guitar. Fully wet is the repeats alone, silent between notes.',
                     knobs=[('Rate', 'glitches', lambda p: odds(3 * tt2['ODD'] * p, every='every repeat')),
                            ('Amount', 'repeats: gain each repeat', lambda p: 'endless' if p > 0.99 else pct(tt2['D_LO'] + tt2['D_SPAN'] * p)),
                            ('Time', 'grid step', lambda p: ('1/4 beat', '1/3 beat', '1/2 beat', '1 beat')[min(3, int(4 * p))])],
                     presets=[('Sixteenths', 7, 12, 8, 13), ('Glitchy triplets', 15, 14, 10.5, 13), ('Endless half beats', 10, 17, 13.5, 12)],
                     corner='The beat is the time between your last two notes, %s to %s. A note within %s of the last one is ignored, so a strum or a double hit counts once. A gap longer than %s keeps the last beat, and the beat is 500 ms until your second note. A slice is at most 1 s, so a longer step plays the slice and then rests. Each repeat fades in and out over 4 ms.' % (ms(2000 * tt2['T_MIN']), '%.2f s' % (2 * tt2['T_MAX']), ms(2000 * tt2['T_MIN']), '%.2f s' % (2 * tt2['T_MAX']))),
    ]
    assert all(p['group'] in GROUPS for p in every), 'a patch names a group that is not in GROUPS'
    return every


def card(pt, mode, ink):
    e = html.escape
    badge = ('<div class="mode" aria-label="Mode position %d">%d</div>' % (mode, mode) if mode
             else '<div class="mode" aria-label="Not in use">OFF</div>')
    # The knob order on the pedal is Rate, Time, Amount.
    rate, amount, time = pt['knobs']
    knobs = [rate, time, amount]
    rows = ''.join(
        '<tr><th>%s%s</th><td>%s</td><td class="noon">%s</td><td>%s</td></tr>'
        % (e(n), '<small>%s</small>' % e(sub) if sub else '', e(f(0.0)), e(f(0.5)), e(f(1.0)))
        for n, sub, f in knobs)
    presets = ''
    for name, r, a, t, mix in pt['presets']:
        dials = ''
        for (label, _, f), h in zip(knobs + [('Mix', '', None)], (r, t, a, mix)):
            value = clock(h) if f is None else '%s · %s' % (clock(h), f(knob(h)))
            dials += ('<div class="dial-cell"><div class="dial" style="--a:%gdeg"></div><b>%s</b><span>%s</span></div>'
                      % ((h - 12) * 30, label, e(value)))
        presets += '<div class="preset"><span class="label">%s</span><div class="dials">%s</div></div>' % (e(name), dials)
    return '''
    <article class="patch %s">
      <div class="head">%s<div><h3>%s</h3><div class="label">%s · %s</div></div></div>
      <div class="what"><p>%s</p><p class="mix"><b>Mix:</b> %s</p></div>
      <div class="table-wrap"><table>
        <thead><tr><th>Knob</th><th>7:00</th><th>Noon</th><th>5:00</th></tr></thead>
        <tbody>%s</tbody>
      </table></div>
      <div class="presets"><span class="label">Presets</span>%s</div>
      <p class="corner">%s</p>
    </article>''' % (ink, badge, e(pt['name']), e(pt['kind']), e(pt['bench']), e(pt['what']), e(pt['mix']),
                     rows, presets, e(pt['corner']))


HEAD = '''<meta name="claude:viewport-fit-sides" content="cover">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Atkinson+Hyperlegible:wght@400;700&family=Big+Shoulders+Display:wght@700;800&family=IBM+Plex+Mono:wght@400;500&display=swap">
<link rel="stylesheet" href="guide.css">
'''

RECIPE = '''  <section class="recipe" aria-labelledby="recipe-h">
    <h2 id="recipe-h">Same three knobs everywhere</h2>
    <div class="controls">
      <div class="control"><span class="label">Control 1</span><b>Rate</b><span>How fast, or how often</span></div>
      <div class="control"><span class="label">Control 2</span><b>Time</b><span>How long, or how far back</span></div>
      <div class="control"><span class="label">Control 3</span><b>Amount</b><span>How much</span></div>
    </div>
    <ul class="notes">
      <li><b>Time</b> is always a time: an echo, the length of a grain, fragment or snapshot, or how far back a patch reaches into what you just played.</li>
      <li><b>Mix</b> is the Arachnid's own dry/wet blend. Most patches output only their wet signal: fully dry is bypass, noon is the classic blend, and fully wet is the effect alone. A patch that passes the dry signal itself says so in its Mix line and wants Mix fully wet.</li>
      <li>All eight sit at the same wet level as Julia, which matched the dry signal by ear. Patches with gaps or rests match it with everything playing, so they sit quieter at sparser settings. The patches with feedback turn it down once they get loud, so they swell but do not clip.</li>
    </ul>
  </section>
'''


SOURCES = '''
  <footer>
    <p>The presets are worked out from the numbers. They have not been tried on the pedal yet.</p>
    <span class="label">Where the numbers come from</span>
    <ul>
      <li><a href="https://media.uaudio.com/support/manuals/dd/Dytronics%20Tri-Stereo%20Chorus%20Manual.pdf">Dytronics Tri-Stereo Chorus, UA manual</a></li>
      <li><a href="https://cdn.shopify.com/s/files/1/0234/8231/files/KFM-specs.pdf">Fairfield Circuitry Shallow Water spec sheet</a></li>
      <li><a href="https://www.strymon.net/manuals/Deco_UserManual_REVC.pdf">Strymon Deco manual</a> and <a href="https://www.virtins.com/doc/Wow-and-Flutter-Measurement-using-Multi-Instrument.pdf">Virtins, wow and flutter bands</a></li>
      <li><a href="https://www.hologramelectronics.com/microcosm">Hologram Electronics Microcosm</a></li>
      <li><a href="https://coastsonic.com/products/old-blood-noise-endeavors-x-emily-hopkins-parting-glitch-device">OBNE Parting</a></li>
      <li><a href="https://web.archive.org/web/2024/https://www.electrosmash.com/mxr-phase90">ElectroSmash, MXR Phase 90 analysis</a></li>
      <li><a href="http://www.geofex.com/Article_Folders/univibe/univtech.htm">Geofex, The Technology of the Uni-Vibe</a> and <a href="https://ccrma.stanford.edu/~champ/files/DAFx2019_paper_31.pdf">Darabundit et al., DAFx-19</a></li>
      <li><a href="http://www.metzgerralf.de/elekt/stomp/mistress/measure.shtml">Ralf Metzger, Electric Mistress measurements</a></li>
      <li><a href="https://sites.google.com/site/davidmorrinoldsite/home/trouble/trouble-amps/fender-harmonic-vibrato">David Morrin, Fender harmonic vibrato</a></li>
      <li><a href="https://www.adorama.com/bstr2.html">Boss TR-2, Wave from triangle to square</a></li>
      <li><a href="https://in.boss.info/products/sl-2/">Boss SL-2, patterns, Attack and Duty</a></li>
      <li><a href="https://cdn.shopify.com/s/files/1/0024/2352/1341/files/EarthQuaker-DevicesNight-Wire-V2-Manual.pdf">EarthQuaker Devices Night Wire V2 manual, Attack mode</a></li>
    </ul>
  </footer>'''


def section(hid, group, cards, label=''):
    e = html.escape
    label = '<span class="label">%s</span>' % e(label) if label else ''
    note = '\n      <p class="lede">%s</p>' % e(NOTES[group]) if group in NOTES else ''
    return '''
  <section class="group" aria-labelledby="%s">
    <div class="group-head">
      %s<h2 id="%s">%s</h2>%s
    </div>
%s
  </section>
''' % (hid, label, hid, e(group), note, cards)


def mode_order():
    m = re.search(r'^PATCHES\s*=\s*(.+)$', open('Makefile').read(), re.M)
    return m.group(1).split()


def set_mode_order(keys):
    """Rewrite the Makefile's PATCHES line, which mode_order() reads."""
    text = open('Makefile').read()
    open('Makefile', 'w').write(re.sub(r'^PATCHES\s*=.*$', 'PATCHES = ' + ' '.join(keys), text, count=1, flags=re.M))


def pages():
    """The patch sheet and the shelf page, for the Mode order in the Makefile."""
    every = {p['key']: p for p in patches()}
    used = mode_order()
    unused = [k for k in every if k not in used]
    cards = [card(every[k], i + 1, 'p%d' % (i + 1)) for i, k in enumerate(used)]
    modes, first = '', 1
    for g, keys in itertools.groupby(used, lambda k: every[k]['group']):
        last = first + len(list(keys)) - 1
        label = 'Mode %d' % first if first == last else 'Mode %d to %d' % (first, last)
        modes += section('m%d-h' % first, g, ''.join(cards[first - 1:last]), label)
        first = last + 1

    index = '''<title>Arachnid Patch Sheet</title>
%s
<main>
  <header>
    <span class="label">PedalPCB Arachnid · Spin FV-1 · 8 programs</span>
    <h1>Arachnid Patch Sheet</h1>
    <p class="lede">One patch per Mode position.</p>
    <p><a href="unused.html">Patches in the repo but not on the chip</a></p>
  </header>

%s
%s%s
</main>
''' % (HEAD, RECIPE, modes, SOURCES)

    shelf = ''
    for i, g in enumerate(GROUPS):
        keys = [k for k in unused if every[k]['group'] == g]
        if keys:
            shelf += section('g%d-h' % i, g, ''.join(card(every[k], None, 'shelved') for k in keys))
    unused_page = '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Arachnid Shelved Patches</title>
%s<style>
:root { padding-block: env(safe-area-inset-top, 0px) env(safe-area-inset-bottom, 0px); }
body { margin: 0; }
img { max-width: 100%%; }
</style>
</head>
<body>
<main>
  <header>
    <span class="label">In the repo, not on the chip</span>
    <h1>Shelved Patches</h1>
    <p class="lede">These patches are kept and still pass their checks. Adding one to the Makefile's patch list puts it on a Mode position. Every knob at noon gives the benchmark pedal's signature sound.</p>
    <p><a href="index.html">Back to the patches on the chip</a></p>
  </header>
%s
%s
</main>
</body>
</html>
''' % (HEAD.replace('<meta name="claude:viewport-fit-sides" content="cover">\n', ''), shelf, SOURCES)

    return index, unused_page


def main():
    index, unused_page = pages()
    open('docs/index.html', 'w').write(index)
    open('docs/unused.html', 'w').write(unused_page)


if __name__ == '__main__':
    main()
