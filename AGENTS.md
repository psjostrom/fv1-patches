# Mischief

Rules for agents that work on these patches. When `AGENTS.local.md` exists next
to this file, read it too. It holds the user's own notes, such as their gear and
their verdicts on the patches. git ignores it.

## Knobs

Every patch follows one model, so a player who turns a knob knows what it will do.
To place a control, ask what a two-knob version of the patch would have. Those two
knobs are Rate and Amount. The third knob, X, does what the two-knob version cannot.
The pedal's tape labels are RTE, X and AMT, from left to right. Clockwise always
means more.

- Rate (POT0) is how fast: an LFO's speed, or how fast echoes, grains, slices or
  steps come. When the two-knob version's knob is a length, such as an echo time or
  a grain length, Rate sets it, with shorter lengths clockwise.
- X (POT1) is the patch's own control, such as the wave of a tremolo, the lag of a
  chorus, the odds of an octave grain or Parting's clock jumps. With X at zero the
  patch sounds closest to an ordinary pedal of its kind.
- Amount (POT2) is how much: depth, repeats, how dense a cloud is or how many slices
  are caught. When a patch has both a density and a feedback, the density is Amount
  and the feedback is X.

Each patch has one X. When an idea needs a second control of its own, fix the second
control as a constant or make it a separate patch.

A player picks up a new pedal with every knob at noon, and that first try must
sound great. So every knob must sound its best at noon, unless the patch has a very
good reason. One good reason is a knob that does one thing clockwise and another
thing counterclockwise. Another is Mix on a tremolo or a vibrato. Mix at noon blends
steady dry guitar into the effect, which makes a tremolo shallow and turns a vibrato
into a chorus. Rate, X and Amount can have good reasons too.

Each knob must also sound good away from noon. The presets show that width, so they
sit in other zones than noon.

A first test sets every knob at noon. A knob may start elsewhere only for a good
reason, and the test instructions state that reason.

## Patches

- Every tremolo-like patch handles Rate and Amount exactly like Tremolo.
- Names say what the patch is. A tremolo is called Tremolo, and a harmonic tremolo
  is called Harmonic Tremolo.
- Run `make docs` after changing a patch, `tools/guide.py` or a bank, so the
  catalogue in `docs/` matches.
- The flasher site saves star ratings and notes to `notes.json`. The notes are
  personal and the repo is public, so git ignores `notes.json`. Never commit it.

## Levels and note detection

A guitar through a pedalboard peaks near -15 dBFS at the FV-1, and a whole note
can sit inside a 24 dB window. Never set an absolute level threshold from a guess.
Compare the level with itself, for example the peak against a 1 s average.

To model a guitar for a note detector, use a Karplus-Strong string. A sum of
decaying sines through a chorus swings 3 to 4 dB and gives false alarms. A
Karplus-Strong string through the same chorus swings under 1 dB.

## Hardware debugging

`tools/fv1sim.py` does not match the chip for every pattern. One patch passed the
simulator in four versions and was silent on the pedal in all four. Its envelope set
a register to 0x7fffff and decayed it each sample by `mulx` with a tiny register.
Do not use that pattern in a new patch unless a hardware probe proves it first. A
probe that sends one internal stage to DACL per Rate zone gives chip evidence
quickly.

Diagnose each patch from its own evidence, and test one hypothesis per patch. Two
patches that share code or both misbehave do not share a cause.

## Testing the flasher

A flasher may be running on port 8737, and it talks to the real programmer. A
stray flash overwrites the chip in it. Test `tools/flasher.py` in a scratch copy of
the repo with `PORT` changed, for example to 8738, a stand-in `ch341eeprom` on
`PATH`, and `--no-browser`. Before you start it, check that nothing listens on
that port.
