; Harmonic Tremolo Tri: Harmonic Tremolo Sine with a triangle LFO, like the
; Boss TR-2's.
;
; A sine lingers at its peaks. A triangle moves at a steady speed and turns
; sharply, so each swell is a straight ramp. Everything else is Harmonic
; Tremolo Sine, including the knob ranges.
;
; A plain tremolo swings the volume. A harmonic tremolo splits the signal into
; a low band and a high band and swings them in opposite directions, so the
; tone sways between dark and bright while the level stays fairly steady.
; The program outputs only the tremolo. Mix fully wet is the full effect, and
; less Mix blends steady dry signal back in.
;
; Controls
;   Control 1 (POT0)  Rate   LFO speed
;   Control 2 (POT1)  Time   wave, a triangle (low) to a square (high)
;   Control 3 (POT2)  Amount how far each band dips
;
; Time works like the Boss TR-2's Wave knob. It scales a triangle LFO by 1
; with Time at zero and by 16 at full Time, then lets the accumulator clip it
; at +-1. Turning Time up flattens the peaks and steepens the edges until
; each pulse is a square.

	equ	K_XOVER		0.0559		; one-pole crossover at 300 Hz, near where Fender's bands meet
	equ	DEPTH_LO	0.15		; dip = DEPTH_LO + DEPTH_SPAN * Amount, 15 % to 100 %.
	equ	DEPTH_SPAN	0.85		; The bottom of the knob is a dip that is just audible on the pedal.
	equ	RATE_HZ		20
	equ	RATE_LO		0.3803		; f = RATE_HZ * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.439		; 1.1 Hz to 11 Hz, the Boss TR-2's 90 ms to 900 ms
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	shape		REG5		; LFO scale before clipping, 1/16 to 1
	equ	lfo		REG6
	equ	low		REG7
	equ	high		REG8
	equ	tmp		REG9

	skp	RUN,main
	clr
	wrax	phase,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
	rdfx	low,K_XOVER
	wrax	low,-1.0
	rdax	ADCL,1.0
	wrax	high,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_SPAN
	sof	1.0,DEPTH_LO
	wrax	depth,0

	; shape = 2 ^ (4 * Time ^ 2 - 4), in the EXP scale where x means 2 ^ (16 x).
	; The square taper spreads the morph evenly over the knob.
	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,1.0
	mulx	lagp
	sof	0.25,-0.25
	exp	1.0,0
	wrax	shape,0

	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	RATE_HZ/256,0
	sof	0.00390625,0
	rdax	phase,1.0
	and	0x3fffff
	wrax	phase,1.0

	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0

	; Scale by 16 * shape. The accumulator clips anything past +-1.
	mulx	shape
	sof	1.9999,0
	sof	1.9999,0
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
