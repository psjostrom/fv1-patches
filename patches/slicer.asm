; Slicer: Tremolo Sine at full Time, playing a pattern, like the Boss SL-2.
;
; A tremolo plays the same pulse every cycle. Slicer counts its cycles in bars
; of sixteen steps. On a step with a slice, the cycle pulses like Tremolo's
; square. On a rest, the volume stays down for the whole cycle. Time picks one
; of eight patterns. Rate and Amount are Tremolo's. The program outputs only
; the tremolo. Mix fully wet is the full effect, and less Mix blends steady
; dry signal back in.
;
; Controls
;   Control 1 (POT0)  Rate   step speed, one tremolo cycle per step
;   Control 2 (POT1)  Time   pattern, one per eighth of the knob
;   Control 3 (POT2)  Amount how far the volume dips
;
; The patterns, step 1 first, with x for a slice and . for a rest:
;   1  x..x..x..x..x..x  dotted eighths
;   2  x.xxx.xxx.xxx.xx  gallop
;   3  xxx.xxx.xxx.xxx.  reverse gallop
;   4  x..x..x.x..x..x.  3-3-2
;   5  x..x..x...x.x...  son clave
;   6  x..x..x...x..x..  bossa clave
;   7  x.xx..x.x.xx..x.  funk
;   8  xxxx......x.x...  stutter
;
; Each pattern is a word with step s at bit 7 + s. The step counter keeps s
; in its bits 21 to 18. Shifting the word right by s brings that step's bit
; to bit 7. Each shift first clears the bits it pushes out, so no rounding
; can reach bit 7. Every cycle starts and ends with the volume down, so a
; rest next to a slice never jumps.

	equ	DEPTH_LO	0.15		; dip = DEPTH_LO + DEPTH_SPAN * Amount, 15 % to 100 %.
	equ	DEPTH_SPAN	0.85		; The bottom of the knob is a dip that is just audible on the pedal.
	equ	RATE_HZ		20
	equ	RATE_LO		0.3803		; f = RATE_HZ * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.439		; 1.1 Hz to 11 Hz, Tremolo's range
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	equ	PAT1		0x492480
	equ	PAT2		0x6eee80
	equ	PAT3		0x3bbb80
	equ	PAT4		0x24a480
	equ	PAT5		0x0a2480
	equ	PAT6		0x122480
	equ	PAT7		0x26a680
	equ	PAT8		0x0a0780

	equ	phase		REG0		; one tremolo cycle per 0.5
	equ	step		REG1		; step number in bits 21 to 18
	equ	ratep		REG2
	equ	depthp		REG3
	equ	lagp		REG4
	equ	depth		REG5
	equ	pat		REG6		; the pattern word, shifted to the current step
	equ	lfo		REG7

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	step,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_SPAN
	sof	1.0,DEPTH_LO
	wrax	depth,0

	; Each time the phase wraps, the next step starts.
	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	RATE_HZ/256,0
	sof	0.00390625,0
	rdax	phase,1.0
	wrax	phase,1.0
	sof	1.0,-0.5
	skp	NEG,cycle
	wrax	phase,0
	ldax	step
	sof	1.0,0.03125
	and	0x3c0000
	wrax	step,0

	; Time in eighths picks the pattern. Each 1/8 taken off is exact, so the
	; first zero marks the zone.
cycle:	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,1.0
	and	0x700000
	skp	ZRO,p1
	sof	1.0,-0.125
	skp	ZRO,p2
	sof	1.0,-0.125
	skp	ZRO,p3
	sof	1.0,-0.125
	skp	ZRO,p4
	sof	1.0,-0.125
	skp	ZRO,p5
	sof	1.0,-0.125
	skp	ZRO,p6
	sof	1.0,-0.125
	skp	ZRO,p7
	clr
	or	PAT8
	skp	0,picked
p1:	or	PAT1
	skp	0,picked
p2:	or	PAT2
	skp	0,picked
p3:	or	PAT3
	skp	0,picked
p4:	or	PAT4
	skp	0,picked
p5:	or	PAT5
	skp	0,picked
p6:	or	PAT6
	skp	0,picked
p7:	or	PAT7
picked:	wrax	pat,0

	; Shift right by 8, 4, 2 and 1 for the step number's bits.
	ldax	step
	and	0x200000
	skp	ZRO,sh4
	ldax	pat
	and	0x7fff00
	sof	0.00390625,0
	wrax	pat,0
sh4:	ldax	step
	and	0x100000
	skp	ZRO,sh2
	ldax	pat
	and	0x7ffff0
	sof	0.0625,0
	wrax	pat,0
sh2:	ldax	step
	and	0x080000
	skp	ZRO,sh1
	ldax	pat
	and	0x7ffffc
	sof	0.25,0
	wrax	pat,0
sh1:	ldax	step
	and	0x040000
	skp	ZRO,wave
	ldax	pat
	and	0x7ffffe
	sof	0.5,0
	wrax	pat,0

	; Tremolo Sine's LFO at full Time: the sine times 16, clipped at +-1.
wave:	ldax	phase
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	wrax	lfo,1.0
	mulx	lfo
	sof	-0.25,0.75
	mulx	lfo
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	wrax	lfo,0

	; A rest holds the LFO at +1, where the volume is down.
	ldax	pat
	and	0x000080
	skp	ZRO,rest
	ldax	lfo
	skp	0,gain
rest:	sof	0,0.999

	; ADCL * (1 - depth * (1 + lfo) / 2)
gain:	sof	0.5,0.5
	mulx	depth
	sof	-1.0,0.999
	mulx	ADCL
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
