# fv1-patches

Rules for agents that work on these patches. When `AGENTS.local.md` exists next
to this file, read it too. It holds the owner's private notes: their gear, their
verdicts on the patches and how they test on the pedal. git ignores it.

## Knobs

Every patch follows one model, so a knob always does the same kind of thing.
Clockwise always means more.

- Rate (POT0) is how fast or how often: an LFO's speed, the odds of an event, or how
  many pieces play.
- Time (POT1) is how long: a delay or echo time, a decay, a loop length, or the
  length of each piece. The length of a grain, fragment, slice, step or tick is
  always on Time, with longer pieces clockwise.
- Amount (POT2) is how much: depth, feedback or variation.

A tremolo-like patch keeps Tremolo's Rate and Amount, and its Time sets the
character of the wave. A modulation patch with no delay time to set uses Time the
same way. When a patch has a second length besides its piece length, fix the second
length as a constant rather than put it on Rate or Amount.

## Patches

- Every tremolo-like patch handles Rate and Amount exactly like Tremolo.
- Names say what the patch is. A tremolo is called Tremolo, and a harmonic tremolo
  is called Harmonic Tremolo.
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

`tools/fv1sim.py` does not match the chip for every pattern. Bloom passed the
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
