; Tremolo: harmonic tremolo, modelled on the Fender brownface amps and the
; Strymon Flint.
;
; A plain tremolo swings the volume. A harmonic tremolo splits the signal into
; a low band and a high band and swings them in opposite directions, so the
; tone sways between dark and bright while the level stays fairly steady.
; The program outputs only the tremolo. Mix fully wet is the full effect, and
; less Mix blends steady dry signal back in.
;
; Controls
;   Control 1 (POT0)  Rate   LFO speed
;   Control 2 (POT1)  Depth  how far each band dips
;   Control 3 (POT2)  Lag    pulse shape, choppy (low) to a smooth sine (high)
;
; The shape scales the sine LFO by 4 at no Lag and by 1 at full Lag, then lets
; the accumulator clip it at +-1. Lag works like a sluggish lamp: more Lag
; rounds the edges of each pulse.

	equ	K_XOVER		0.0559		; one-pole crossover at 300 Hz, near where Fender's bands meet
	equ	DEPTH_MAX	1.0
	equ	RATE_LO		0.251		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.6		; 0.16 Hz to 6.2 Hz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	shape		REG5		; LFO scale before clipping, 1/4 to 1
	equ	lfo		REG6
	equ	low		REG7
	equ	high		REG8
	equ	tmp		REG9

	skp	RUN,main
	clr
	wrax	phase,0
	ldax	POT1
	wrax	depthp,0
	ldax	POT2
	wrax	lagp,0

main:	ldax	ADCL
	rdfx	low,K_XOVER
	wrax	low,-1.0
	rdax	ADCL,1.0
	wrax	high,0

	ldax	POT1
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_MAX
	wrax	depth,0

	; shape = 2 ^ (-2 * Lag), in the EXP scale where x means 2 ^ (16 x).
	ldax	POT2
	rdfx	lagp,K_POT
	wrax	lagp,-0.125
	exp	1.0,0
	wrax	shape,0

	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	0.0390625,0
	sof	0.00390625,0
	rdax	phase,1.0
	and	0x3fffff
	wrax	phase,1.0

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

	; Scale by 4 * shape. The accumulator clips anything past +-1.
	mulx	shape
	sof	1.9999,0
	sof	1.9999,0
	wrax	lfo,1.0

	; low * (1 - depth * (1 + lfo) / 2) + high * (1 - depth * (1 - lfo) / 2)
	sof	0.5,0.5
	mulx	depth
	sof	-1.0,0.999
	mulx	low
	wrax	tmp,0
	ldax	lfo
	sof	-0.5,0.5
	mulx	depth
	sof	-1.0,0.999
	mulx	high
	rdax	tmp,1.0

	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
