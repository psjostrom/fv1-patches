; Phaser: four-stage phaser, modelled on the script-logo MXR Phase 90.
;
; Four first-order allpass stages shift the phase of the signal without
; changing its level. Mixed with the dry signal, the shifted signal cancels at
; two frequencies, and the LFO sweeps those notches. The program outputs only
; the allpass chain. Mix at noon is the classic phaser, and Mix fully wet is
; a subtle phase vibrato.
;
; Controls
;   Control 1 (POT0)  Rate   LFO speed
;   Control 2 (POT1)  Time   where the sweep sits, low to high
;   Control 3 (POT2)  Amount sweep width, up to 3 octaves either way
;
; Each stage is H(z) = (a + 1/z) / (1 + a/z), with a = p - 1. For small p the
; stage's 90-degree frequency is about p * 5215 Hz. The sweep is exponential:
; p = 2 ^ (centre + depth * lfo), computed in the EXP instruction's scale,
; where an accumulator value of x means 2 ^ (16 x).

	equ	CENTRE_LO	-0.3125		; log2(p) / 16 = -5, p = 0.031, 163 Hz
	equ	CENTRE_SPAN	0.1875		; full Time is log2(p) = -2, p = 0.25, 1.3 kHz
	equ	DEPTH_MAX	0.1875		; full Amount sweeps +- 3 octaves, noon +- 1.5 like a Phase 90
	equ	RATE_LO		0.2154		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.7061		; 0.1 Hz to 7.8 Hz, Julia's range
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	mem	ap1		1		; each stage's previous input, one sample back
	mem	ap2		1
	mem	ap3		1
	mem	ap4		1

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	centre		REG5
	equ	coef		REG7		; a, shared by all four stages
	equ	y1		REG8		; each stage's previous output
	equ	y2		REG9
	equ	y3		REG10
	equ	y4		REG11

	skp	RUN,main
	clr
	wrax	phase,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_MAX
	wrax	depth,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,1.0
	sof	CENTRE_SPAN,CENTRE_LO
	wrax	centre,0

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

	; Triangle from -1 to 1, like the Phase 90's integrator.
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0

	mulx	depth
	rdax	centre,1.0
	exp	1.0,0
	sof	1.0,-1.0
	wrax	coef,0

	; y = a * (x - y[n-1]) + x[n-1], four times.
	ldax	ADCL
	wra	ap1,1.0
	rdax	y1,-1.0
	mulx	coef
	rda	ap1#,1.0
	wrax	y1,1.0
	wra	ap2,1.0
	rdax	y2,-1.0
	mulx	coef
	rda	ap2#,1.0
	wrax	y2,1.0
	wra	ap3,1.0
	rdax	y3,-1.0
	mulx	coef
	rda	ap3#,1.0
	wrax	y3,1.0
	wra	ap4,1.0
	rdax	y4,-1.0
	mulx	coef
	rda	ap4#,1.0
	wrax	y4,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
