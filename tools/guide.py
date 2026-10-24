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
import math
import re

FS = 32768
EXP = lambda x: 2.0 ** (16 * x)  # the FV-1's EXP scale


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
    return 10 * (c['RATE_LO'] + c['RATE_SPAN'] * p) ** 3


def clock(h):
    if h == 12:
        return 'noon'
    hour = int(h) - 12 if h >= 13 else int(h)
    return '%d:%02d' % (hour, round((h % 1) * 60))


def knob(h):
    return (h - 7) / 10


# Each patch: its knob rows as (name, what it sets, value function of the
# knob position 0..1), and three presets as (name, Rate, Depth, Lag, Mix) in
# clock hours, 7 to 17.
def patches():
    j, e, w, t = consts('julia'), consts('ensemble'), consts('warble'), consts('tape')
    r, hz_, mo, g = consts('reverse'), consts('haze'), consts('mosaic'), consts('glitch')
    ph, vi, fl, tr = consts('phaser'), consts('vibe'), consts('flanger'), consts('tremolo')
    jt, dt, sw, fi = consts('juliatri'), consts('detune'), consts('swell'), consts('filter')
    wp, st, tu, di = consts('warp'), consts('stretch'), consts('tunnel'), consts('dissolve')
    jq, ar = consts('juliasq'), consts('arp')
    follow = lambda x: ms(1000 / (EXP(x) * FS)) if 1000 / (EXP(x) * FS) < 1000 else secs(1 / (EXP(x) * FS))
    d512 = 512 / FS * 1000
    zone = lambda p: 'octave down' if p < 1 / 3 else 'normal' if p < 2 / 3 else 'octave up'
    stage = lambda x: FS / math.pi * math.atan(EXP(x) / (2 - EXP(x)))
    shape = lambda p: 'choppy' if 4 * 2 ** (-2 * p) >= 3 else 'soft' if 4 * 2 ** (-2 * p) >= 1.5 else 'smooth'
    return [
        dict(key='julia', name='Julia', kind='Chorus / vibrato', bench='Walrus Audio Julia',
             what='One bucket-brigade-style voice, darkened by 8 kHz filters. Depth scales with Lag the way a BBD clock does, so a long Lag detunes more.',
             mix="this is the Julia's D-C-V knob. Noon is chorus, fully wet is vibrato.",
             knobs=[('Rate', '', lambda p: hz(rate(j, p))),
                    ('Depth', 'swing, share of Lag', lambda p: pct(j['DEPTH_MAX'] * p * p)),
                    ('Lag', 'centre delay', lambda p: ms((j['LAG_MIN'] + j['LAG_SPAN'] * p) * 1000))],
             presets=[('Slow lush chorus', 9, 13, 12, 12), ('Small Clone wobble', 11, 14, 12, 12), ('Seasick vibrato', 13, 13, 10, 17)],
             corner="Lag at noon is the centre delay of an EHX Small Clone. The Julia's sine/triangle switch has no place on the Arachnid, so this patch uses a sine."),
        dict(key='ensemble', name='Ensemble', kind='Three-voice chorus', bench='Dytronics Tri-Stereo Chorus',
             what='Three delay voices with LFOs 120° apart. One voice is always rising, one falling and one turning, so the sum shimmers without one obvious wobble.',
             mix='noon is the ensemble blend. Fully wet is a dense three-way detune.',
             knobs=[('Rate', '', lambda p: hz(rate(e, p))),
                    ('Depth', 'swing, share of Lag', lambda p: pct(e['DEPTH_MAX'] * p * p)),
                    ('Lag', 'centre delay', lambda p: ms((e['LAG_MIN'] + e['LAG_SPAN'] * p) * 2 * d512))],
             presets=[('Slow shimmer', 9, 13, 12, 12), ('Full ensemble', 11, 14, 12, 12), ('Three-way vibrato', 13, 13, 10, 17)],
             corner="Ensemble uses Julia's ranges, and its presets sit at the same knob positions as Julia's, so you can A/B one voice against three. At no Depth the three voices line up and come out about 3 dB louder than Julia. The Tri-Chorus sweeps its voices with sines. Three sine shapers do not fit in the FV-1's 128 instructions, so these voices use triangles. The Arachnid is mono, so the Tri-Chorus's stereo spread is summed."),
        dict(key='warble', name='Warble', kind='Random drift', bench='Fairfield Circuitry Shallow Water',
             what='Picks random pitch targets at random intervals and glides between them. Nothing repeats, so the ear never learns a cycle.',
             mix='noon is a seasick chorus. Fully wet is a drifting vibrato.',
             knobs=[('Rate', 'average gap between targets', lambda p: secs(0.75 / rate(w, p))),
                    ('Depth', 'swing, share of Lag', lambda p: pct(w['DEPTH_MAX'] * p)),
                    ('Lag', 'centre delay', lambda p: ms((w['LAG_MIN'] + w['LAG_SPAN'] * p) * 4 * d512))],
             presets=[('Detuned wash', 10, 12, 12, 14), ('Old record', 8, 14, 13, 17), ('Nervous drift', 14, 10, 11, 12)],
             corner='The Shallow Water has a separate Damp knob for the glide. Here the glide follows Rate. Its lowpass gate is left out.'),
        dict(key='tape', name='Tape', kind='Wow and flutter', bench='Strymon Deco lag deck',
             what='A playback head that wavers: slow wow on the Rate knob, plus a fixed 7 Hz capstan flutter, through two 5 kHz lowpass stages for worn tape. The swing is a fixed number of milliseconds, so a long Lag doubles the guitar without more wobble.',
             mix='noon doubles the guitar with a wavering copy. Fully wet is a warped record.',
             knobs=[('Rate', 'wow speed', lambda p: hz(rate(t, p))),
                    ('Depth', 'speed waver', lambda p: '±%.2f ms' % (t['SWING_MAX'] * p * 2048 / FS * 1000)),
                    ('Lag', 'head distance', lambda p: ms(EXP(t['LAG_LO'] + t['LAG_SPAN'] * p) * 2048 / FS * 1000))],
             presets=[('Worn cassette', 9, 11, 9, 15), ('Tape doubler', 10, 10, 15, 12), ('Warped vinyl', 8, 15, 11, 17)],
             corner="The Deco calls 3 to 50 ms of Lag Time tape chorus. The Deco's Wobble is random. This patch is periodic, and Warble is the random one."),
        dict(key='reverse', name='Reverse', kind='Reversed grains with repeats', bench='reverse delay',
             what='Each grain plays the last stretch of audio backwards, and two grains overlap so the reversed stream never gaps. Depth feeds the reversed sound back, so each repeat swells in again.',
             mix='noon layers reversed swells under the guitar. Fully wet is reverse only.',
             knobs=[('Rate', 'playback, in three zones', zone),
                    ('Depth', 'repeats, feedback', lambda p: pct(r['FB_MAX'] * p)),
                    ('Lag', 'grain length', lambda p: ms(EXP(r['LEN_LO'] + r['LEN_SPAN'] * p) * 1000))],
             presets=[('Reverse swells', 12, 13, 14, 13), ('Octave-up shimmer', 15, 14, 12, 12), ('Low reverse drone', 9, 15, 16, 14)],
             corner='The zones change at 10:20 and 1:40. Octave-up grains read three times their length back, so grains stop at 320 ms to fit the one second of memory.'),
        dict(key='haze', name='Haze', kind='Scattered grain cloud', bench='Hologram Microcosm Haze, Chase Bliss Mood Slip',
             what='Two grains take turns replaying slices of the last second, each from a random point behind the playhead, so the slices arrive out of order and blur. The cloud feeds back through two diffusers, which smear it further on every pass.',
             mix='noon floats the cloud under the guitar. Fully wet is the cloud alone.',
             knobs=[('Rate', 'grain length', lambda p: ms(0.5 / EXP(hz_['INC_LO'] + hz_['INC_SPAN'] * p) / FS * 1000)),
                    ('Depth', 'scatter, share of Lag', lambda p: pct(hz_['SCATTER_MAX'] * p)),
                    ('Lag', 'how far back it reaches', lambda p: ms(EXP(hz_['REACH_LO'] + hz_['REACH_SPAN'] * p) * 1000))],
             presets=[('Slow wash', 10, 14, 13, 14), ('Grain fog', 13, 16, 15, 12), ('Smeared echo', 8, 9, 14, 12)],
             corner='With no Depth, every grain starts the same distance back, and Haze is a plain delay with smeared repeats. The feedback is fixed at 40 %.'),
        dict(key='mosaic', name='Mosaic', kind='Octave fragments', bench='Hologram Microcosm Mosaic',
             what='One grain plays the recent past at double speed, an octave up, and the other at half speed, an octave down. They trade off, so you hear octave-up and octave-down fragments of what you just played. Depth feeds them back, and each pass shifts them into wider octaves.',
             mix='noon sets the fragments around the guitar. Fully wet is the fragments alone.',
             knobs=[('Rate', 'fragment length', lambda p: ms(EXP(mo['LEN_LO'] + mo['LEN_SPAN'] * p) * 1000)),
                    ('Depth', 'cascade, feedback', lambda p: pct(mo['FB_MAX'] * p)),
                    ('Lag', 'how far back it starts', lambda p: ms(mo['LAG_MAX'] * p * 1000))],
             presets=[('Octave sparkle', 9, 12, 10, 13), ('Cascading octaves', 8, 15, 12, 12), ('Granular buzz', 15, 10, 8, 12)],
             corner="The Microcosm's Mosaic mixes speeds and directions freely. Two grains leave room for one octave up and one octave down."),
        dict(key='glitch', name='Glitch', kind='Random stutters', bench='OBNE Parting, Hologram Microcosm Interrupt',
             what='Your signal plays through until a glitch fires. A glitch replays the slice that just ended several times in a row, and after the first repeat each repeat may flip to reversed.',
             mix="fully wet, so the glitches replace your signal. Below full, the steady signal doubles with the FV-1's slightly late copy and sounds a little phasey.",
             knobs=[('Rate', 'glitches per second', lambda p: 'none' if p == 0 else '%.2g/s' % (2 * p * p)),
                    ('Depth', 'repeats, share reversed', lambda p: 'up to %d, %s' % (1 + int(8 * p * 0.99999), pct(g['REV_MAX'] * p))),
                    ('Lag', 'slice length', lambda p: ms(EXP(g['SLICE_LO'] + g['SLICE_SPAN'] * p) * 1000))],
             presets=[('Sparse interruptions', 11, 13, 11, 17), ('Tape stutter', 13, 10, 14, 17), ('Broken loop', 15, 16, 9, 17)],
             corner='The Parting picks what enters its delay at random and adds octave glitches. This patch keeps to random stutters and reversals. A glitch ends early once a repeat would read past 0.55 s, so long slices repeat fewer times.'),
        dict(key='phaser', name='Phaser', kind='Four-stage phaser', bench='MXR Phase 90, script logo',
             what="Four allpass stages with a triangle LFO and no feedback, like the script-logo Phase 90. The notches sit at 0.41 and 2.41 times the stage frequency.",
             mix='noon gives the two classic notches. Fully wet is a subtle phase vibrato.',
             knobs=[('Rate', '', lambda p: hz(rate(ph, p))),
                    ('Depth', 'sweep, either way', lambda p: '±%.1f oct' % (ph['DEPTH_MAX'] * 16 * p)),
                    ('Lag', 'stage frequency at centre', lambda p: '%.0f Hz' % stage(ph['CENTRE_LO'] + ph['CENTRE_SPAN'] * p))],
             presets=[('Slow swirl', 8, 13, 11, 12), ('Phase 90 classic', 12, 12, 12, 12), ('Phase vibrato', 13, 14, 13, 17)],
             corner="The Phase 90's lowest notches, with its FETs off, sit at 58 and 341 Hz. Noon covers about the same sweep as a Phase 90."),
        dict(key='vibe', name='Vibe', kind='Lamp throb', bench='Shin-ei Uni-Vibe',
             what="Four stages share one lamp but sit far apart, set by the Uni-Vibe's 15 nF, 220 nF, 470 pF and 4.7 nF capacitors. The lamp flashes in short peaks, and the photocells react fast and recover slowly. That uneven pull is the throb.",
             mix="noon is the Uni-Vibe's chorus mode. Fully wet is its vibrato mode.",
             knobs=[('Rate', 'lamp speed', lambda p: hz(rate(vi, p))),
                    ('Depth', 'intensity, either way', lambda p: '±%.1f oct' % (vi['DEPTH_MAX'] * 16 * p)),
                    ('Lag', 'photocell recovery', lambda p: ms(1000 / (EXP(vi['REL_LO'] + vi['REL_SPAN'] * p) * FS)))],
             presets=[('Slow throb', 10, 13, 14, 12), ('Chorus mode', 12, 12, 12, 12), ('Vibrato mode', 14, 13, 11, 17)],
             corner='With a long Lag at a fast Rate the photocells never fully recover, so the sweep stays in its bright half. That is how real photocells behave.'),
        dict(key='flanger', name='Flanger', kind='Slow jet', bench='EHX Electric Mistress',
             what="A very short delay with 35 % feedback and a triangle sweep slow enough for long ambient passes. Lag is the flanger's Manual control.",
             mix='noon is the jet sweep. Fully wet is a resonant vibrato.',
             knobs=[('Rate', 'one sweep takes', lambda p: secs(1 / rate(fl, p))),
                    ('Depth', 'swing, share of Lag', lambda p: pct(fl['DEPTH_MAX'] * p)),
                    ('Lag', 'centre delay', lambda p: ms((fl['LAG_MIN'] + fl['LAG_SPAN'] * p) * d512))],
             presets=[('Glacial sweep', 7.5, 14, 11, 12), ('Mistress classic', 10, 12, 12, 12), ('Filter matrix', 7, 7, 14, 12)],
             corner="All knobs at noon sweep 1.9 to 4.7 ms, close to a Mistress's 0.8 to 6 ms at full depth. The Mistress's Color knob sets the feedback. Here the feedback is fixed. With no Depth, Lag sets a fixed comb, like the Mistress's Filter Matrix mode."),
        dict(key='tremolo', name='Tremolo', kind='Harmonic tremolo', bench='Fender brownface, Strymon Flint',
             what='The signal splits at 300 Hz into a low and a high band, and the two bands swell in turn. The tone sways between dark and bright while the level stays fairly steady.',
             mix='fully wet is the full effect. Less Mix blends steady dry signal back in, which makes it shallower.',
             knobs=[('Rate', '', lambda p: hz(rate(tr, p))),
                    ('Depth', 'how far each band dips', lambda p: pct(tr['DEPTH_MAX'] * p)),
                    ('Lag', 'pulse shape', shape)],
             presets=[('Gentle pulse', 11, 12, 15, 17), ('Brownface', 13, 14, 12, 17), ('Slow sway', 8, 15, 17, 17)],
             corner="Fender's harmonic bands come from two overlapping filters that meet near 250 Hz. This patch splits the signal cleanly at 300 Hz, so nothing is lost at no Depth."),
        dict(key='juliatri', name='Julia Tri', kind='Chorus / vibrato, triangle', bench='Walrus Audio Julia',
             what="Julia with a triangle LFO, the other shape on the Julia's switch. A sine eases in and out at its turns. A triangle moves at a steady speed and turns sharply, so the pitch holds a fixed detune on each half of the cycle and flips at the turns.",
             mix='noon is chorus, fully wet is vibrato, as on Julia.',
             knobs=[('Rate', '', lambda p: hz(rate(jt, p))),
                    ('Depth', 'swing, share of Lag', lambda p: pct(jt['DEPTH_MAX'] * p * p)),
                    ('Lag', 'centre delay', lambda p: ms((jt['LAG_MIN'] + jt['LAG_SPAN'] * p) * 1000))],
             presets=[('Classic BBD chorus', 10, 13, 12, 12), ('Seesaw vibrato', 13, 13, 10, 17), ('Slow detune swing', 8, 14, 14, 12)],
             corner='Everything but the wave shape is Julia, including the knob ranges, so the two compare directly.'),
        dict(key='detune', name='Detune', kind='Pitch-shifted double', bench='DigiTech Whammy Detune, Eventide MicroPitch',
             what='Holds one copy a few cents sharp. Against the dry signal it beats steadily and sounds wide and thick, with no wobble. Two read points take turns so the pitch shifter never clicks.',
             mix='noon is the doubled detune. Fully wet is the guitar slightly sharp.',
             knobs=[('Rate', 'drift of the detune', lambda p: hz(rate(dt, p))),
                    ('Depth', 'detune, sharp', lambda p: '%.0f cents' % (50 * p)),
                    ('Lag', 'delay before the copy', lambda p: ms(dt['LAG_MAX'] * p * 4096 / FS * 1000))],
             presets=[('Subtle double', 8, 10, 9, 12), ('Wide detune', 10, 12, 12, 13), ('Seasick slapback', 13, 15, 15, 12)],
             corner='The drift swings the detune 30 % either way, so even the slowest Rate is not perfectly static.'),
        dict(key='swell', name='Swell', kind='Auto-swell with shimmer', bench='volume swells, like a bowed string',
             what='Each new note starts silent and blooms in, so the pick attack disappears. A slow Julia-style voice shimmers on the swell. Lag sets how long a note takes to bloom.',
             mix="fully wet. Below full, the Arachnid's dry signal brings the pick attack back.",
             knobs=[('Rate', 'shimmer speed', lambda p: hz(rate(sw, p))),
                    ('Depth', 'shimmer, share of 6 ms', lambda p: pct(sw['DEPTH_MAX'] * p)),
                    ('Lag', 'bloom time', lambda p: follow(sw['BLOOM_LO'] + sw['BLOOM_SPAN'] * p))],
             presets=[('Violin swells', 9, 11, 11, 17), ('Slow bloom pad', 8, 13, 15, 17), ('Quick swell', 10, 10, 9, 17)],
             corner='A note counts as new when the level jumps above twice its recent average, so legato notes without a pick attack keep the swell going.'),
        dict(key='filter', name='Filter', kind='Swept resonant filter', bench='synth filter with an LFO and an envelope',
             what='A resonant lowpass around 450 Hz that rings a little at its cutoff. The LFO sweeps it, and picking harder pushes it open. Lag sets how sluggishly it follows your picking, from a quacky auto-wah to slow blooms.',
             mix='fully wet for the synth sound. Mix at noon blends the dry signal back under the sweep.',
             knobs=[('Rate', 'LFO speed', lambda p: hz(rate(fi, p))),
                    ('Depth', 'LFO sweep, either way', lambda p: '±%.1f oct' % (fi['DEPTH_MAX'] * 16 * p)),
                    ('Lag', 'follows your picking in', lambda p: follow(fi['ENV_LO'] + fi['ENV_SPAN'] * p))],
             presets=[('Slow synth sweep', 8, 14, 12, 17), ('Auto-wah', 12, 7, 7, 17), ('Breathing pad', 9, 12, 16, 15)],
             corner='A hard pick opens the filter about two octaves. The resonant peak is about 5 dB, low enough that a hot low note does not clip.'),
        dict(key='warp', name='Warp', kind='Skewed vibrato', bench='Chase Bliss Warped Vinyl',
             what='A chorus whose LFO rises fast and falls slowly, so the pitch lurches one way and drifts back, like a warped record. Two 4.5 kHz lowpass stages give it a worn tone.',
             mix='noon is a lurching chorus. Fully wet is a warped vibrato.',
             knobs=[('Rate', '', lambda p: hz(rate(wp, p))),
                    ('Depth', 'swing, share of 7 ms', lambda p: pct(wp['DEPTH_MAX'] * p * p)),
                    ('Lag', 'share of the cycle rising', lambda p: pct(0.5 - wp['SKEW_MAX'] * p))],
             presets=[('Warped record', 10, 13, 14, 17), ('Lurching chorus', 11, 13, 15, 12), ('Gentle warp', 9, 12, 11, 12)],
             corner="Lag here is how far the fall lags behind the rise. At 7:00 the wave is even, like Julia's. The Warped Vinyl can skew both ways. This patch skews one way."),
        dict(key='stretch', name='Stretch', kind='Time stretch', bench='Chase Bliss Mood stretch',
             what='A playhead creeps through the last second slower than real time, and grains replay from it at normal speed, so the music unfolds slowly at the same pitch. Once the playhead is 0.9 s behind, it jumps back near the present.',
             mix='noon trails the stretch behind the guitar. Fully wet is the stretch alone.',
             knobs=[('Rate', 'playhead speed', lambda p: '%.2fx' % (st['SPEED_LO'] + st['SPEED_SPAN'] * p)),
                    ('Depth', 'smear, feedback', lambda p: pct(st['FB_MAX'] * p)),
                    ('Lag', 'grain size', lambda p: ms(0.5 / EXP(st['INC_LO'] + st['INC_SPAN'] * p) / FS * 1000))],
             presets=[('Half-speed smear', 12, 12, 13, 14), ('Frozen crawl', 7, 15, 15, 15), ('Wisps', 10, 13, 10, 12)],
             corner='The FV-1 has one second of memory, so the stretch jumps back and starts over at least every 9 s at the slowest Rate.'),
        dict(key='tunnel', name='Tunnel', kind='Looping drone', bench='Hologram Microcosm Tunnel',
             what='A short loop of what you just played cycles over and over through two diffusers and a lowpass, so it blurs and darkens into a drone that new playing slowly replaces. A slow wander on the loop length keeps it moving.',
             mix='noon puts the drone under the guitar. Fully wet is the drone alone.',
             knobs=[('Rate', 'how fast it wanders', lambda p: hz(rate(tu, p))),
                    ('Depth', 'hold, feedback', lambda p: pct(tu['FB_LO'] + tu['FB_SPAN'] * p)),
                    ('Lag', 'loop length', lambda p: ms(EXP(tu['LOOP_LO'] + tu['LOOP_SPAN'] * p) * 1000))],
             presets=[('Hypnotic loop', 10, 14, 10, 13), ('Endless drone', 8, 16, 14, 13), ('Flutter tunnel', 13, 13, 7, 12)],
             corner='At full Depth a single chord holds for many seconds. The feedback turns itself down only once the loop gets loud.'),
        dict(key='dissolve', name='Dissolve', kind='Lo-fi crumble', bench="OBNE Parting's Dissolve",
             what='A sample-and-hold lowers the sample rate, so the sound turns grainy and gains metallic overtones, and random dropouts mute it in Lag-length chunks with short fades.',
             mix='fully wet for the full effect. Mix at noon keeps the dry signal under it, and the dropouts become dips.',
             knobs=[('Rate', 'ticks that drop out', lambda p: pct(di['CHANCE_MAX'] * p * p)),
                    ('Depth', 'sample rate', lambda p: '%.1f kHz' % (2 * EXP(di['DEC_LO'] + di['DEC_SPAN'] * p) * FS / 1000)),
                    ('Lag', 'dropout length', lambda p: ms(0.5 / EXP(di['TICK_LO'] + di['TICK_SPAN'] * p) / FS * 1000))],
             presets=[('Old radio', 7, 13, 12, 17), ('Broken tape', 12, 10, 14, 17), ('Crumbling', 15, 15, 9, 17)],
             corner="The Parting's Dissolve also reverses and stretches above its midpoint. This patch keeps to the crush and the dropouts. Stretch covers stretching."),
        dict(key='juliasq', name='Julia Square', kind='Chorus / vibrato, rounded square', bench='Walrus Audio Julia',
             what='Julia with a rounded square LFO. A delay-based chorus bends the pitch only while the delay moves, so the pitch rests at normal, swoops as the delay flips to its other side, and rests again. Against the dry signal, the two resting delays give two chorus colours that trade places each half-cycle.',
             mix='noon is a chorus that flips between two colours. Fully wet is a vibrato that swoops and rests.',
             knobs=[('Rate', '', lambda p: hz(rate(jq, p))),
                    ('Depth', 'swing, share of Lag', lambda p: pct(jq['DEPTH_MAX'] * p * p)),
                    ('Lag', 'centre delay', lambda p: ms((jq['LAG_MIN'] + jq['LAG_SPAN'] * p) * 1000))],
             presets=[('Slow colour flip', 8, 14, 13, 12), ('Swoop vibrato', 11, 13, 11, 17), ('Rotary-ish', 14, 12, 12, 13)],
             corner='Each half-cycle rests for two thirds and moves for one third. Everything but the wave shape is Julia, including the knob ranges.'),
        dict(key='arp', name='Arp', kind='Arpeggiated grains', bench='Hologram Microcosm Arp',
             what='Two grains take turns replaying what you just played, stepping through root, fifth, octave, fifth. A faster grain sounds higher, so the steps come back as an arpeggio of whatever you play. Depth feeds the arpeggio back, and the next grains raise it again into wider cascades.',
             mix='noon sets the arpeggio around the guitar. Fully wet is the arpeggio alone.',
             knobs=[('Rate', 'one step every', lambda p: ms(EXP(ar['LEN_LO'] + ar['LEN_SPAN'] * p) * 500)),
                    ('Depth', 'repeats, feedback', lambda p: pct(ar['FB_MAX'] * p)),
                    ('Lag', 'how far back it reaches', lambda p: ms(ar['LAG_MAX'] * p * 1000))],
             presets=[('Slow arpeggio', 9, 11, 11, 13), ('Sparkle cascade', 12, 15, 12, 12), ('Fast glitter', 15, 12, 9, 12)],
             corner="The Microcosm's Arp has several patterns and follows your note onsets. This patch runs one pattern at a steady rate."),
    ]


def card(pt, mode, ink):
    e = html.escape
    badge = ('<div class="mode" aria-label="Mode position %d">%d</div>' % (mode, mode) if mode
             else '<div class="mode" aria-label="Not in use">OFF</div>')
    rows = ''.join(
        '<tr><th>%s%s</th><td>%s</td><td class="noon">%s</td><td>%s</td></tr>'
        % (e(n), '<small>%s</small>' % e(sub) if sub else '', e(f(0.0)), e(f(0.5)), e(f(1.0)))
        for n, sub, f in pt['knobs'])
    presets = ''
    for name, *hours in pt['presets']:
        dials = ''
        for (label, _, f), h in zip(pt['knobs'] + [('Mix', '', None)], hours):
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
    </ul>
  </footer>'''


def mode_order():
    m = re.search(r'^PATCHES\s*=\s*(.+)$', open('Makefile').read(), re.M)
    return m.group(1).split()


def main():
    every = {p['key']: p for p in patches()}
    used = mode_order()
    unused = [k for k in every if k not in used]
    cards = [card(every[k], i + 1, 'p%d' % (i + 1)) for i, k in enumerate(used)]
    mod, gran = ''.join(cards[:4]), ''.join(cards[4:])

    index = '''<title>Arachnid Patch Sheet</title>
%s
<main>
  <header>
    <span class="label">PedalPCB Arachnid · Spin FV-1 · 8 programs</span>
    <h1>Arachnid Patch Sheet</h1>
    <p class="lede">Four modulation patches and four granular patches, one per Mode position. Each one is modelled on a well-known pedal.</p>
    <p><a href="unused.html">Patches in the repo but not on the chip</a></p>
  </header>

  <section class="recipe" aria-labelledby="recipe-h">
    <h2 id="recipe-h">Same three knobs everywhere</h2>
    <div class="controls">
      <div class="control"><span class="label">Control 1</span><b>Rate</b><span>How fast, or how often</span></div>
      <div class="control"><span class="label">Control 2</span><b>Depth</b><span>How far, or how much</span></div>
      <div class="control"><span class="label">Control 3</span><b>Lag</b><span>The time it works around</span></div>
    </div>
    <ul class="notes">
      <li><b>Lag</b> is the time each patch works around: a delay, a grain or loop length, how long a note takes to bloom, or how far one part trails another.</li>
      <li><b>Mix</b> is the Arachnid's own dry/wet blend. Every patch outputs only its wet signal: fully dry is bypass, noon is the classic blend, and fully wet is the effect alone.</li>
      <li>All eight sit at the same wet level as Julia, which matched your dry signal by ear. The patches with feedback turn it down once they get loud, so they swell but do not clip.</li>
    </ul>
  </section>

  <section class="group" aria-labelledby="mod-h">
    <div class="group-head"><span class="label">Mode 1 to 4</span><h2 id="mod-h">Modulation</h2></div>
%s
  </section>

  <section class="group" aria-labelledby="gran-h">
    <div class="group-head">
      <span class="label">Mode 5 to 8</span><h2 id="gran-h">Granular and glitch</h2>
      <p class="lede">The FV-1 has one second of memory and 128 instructions per sample, so these keep to two grains at a time. Each grain replays a slice of the last second, faded in and out so the slices never click.</p>
    </div>
%s
  </section>
%s
</main>
''' % (HEAD, mod, gran, SOURCES)

    shelf = ''.join(card(every[k], None, 'shelved') for k in unused)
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
  <section class="group" aria-label="Shelved patches">
%s
  </section>
%s
</main>
</body>
</html>
''' % (HEAD.replace('<meta name="claude:viewport-fit-sides" content="cover">\n', ''), shelf, SOURCES)

    open('docs/index.html', 'w').write(index)
    open('docs/unused.html', 'w').write(unused_page)


if __name__ == '__main__':
    main()
