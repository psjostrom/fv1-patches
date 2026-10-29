; Filter: a resonant lowpass that sweeps with an LFO and opens with your
; picking.
;
; A resonant lowpass sits around 450 Hz and rings a little at its cutoff. The
; LFO sweeps the cutoff up and down, and an envelope follower pushes it open
; when you pick harder, like a synth filter with both an LFO and an envelope
; on it. The program outputs only the filter, so use Mix fully wet for the
; synth sound. Mix at noon blends the dry signal back in under the sweep.
;
; Controls
;   Control 1 (POT0)  Rate   LFO speed, 0.05 Hz to 5 Hz
;   Control 2 (POT1)  Time   how sluggishly the cutoff follows your picking:
;                            5 ms, quacky, to 500 ms, slow blooms
;   Control 3 (POT2)  Amount LFO sweep, up to 2.5 octaves either way
;
; The filter is a Chamberlin state-variable filter: hp = x - lp - q * bp,
; bp += f * hp, lp += f * bp, with f = 2 pi fc / Fs. The cutoff is set in the
; EXP scale, where x means 2 ^ (16 x): log2(f) / 16 = centre + Amount * lfo +
; ENV_AMOUNT * envelope.

	equ	CENTRE		-0.221		; f for 450 Hz
	equ	DEPTH_MAX	0.156		; full Amount sweeps +- 2.5 octaves
	equ	ENV_AMOUNT	0.5		; an envelope of 0.3 opens it about 2.4 octaves
	equ	DAMP		0.55		; q: the resonant peak is about 1 / q, +5 dB, so a hot low note does not clip
	equ	IN_SCALE	0.4		; headroom for the resonant peak
	equ	ENV_LO		-0.46		; follow k = 2 ^ (16 * (ENV_LO + ENV_SPAN * Time)):
	equ	ENV_SPAN	-0.4152		; 5 ms to 500 ms
	equ	RATE_LO		0.171		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.623		; 0.05 Hz to 5 Hz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	2.4		; 1 / IN_SCALE, less the resonant peak's boost, at Julia's level

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	kenv		REG5
	equ	env		REG6
	equ	lfo		REG7
	equ	f		REG8
	equ	lp		REG9
	equ	bp		REG10

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	env,0
	wrax	lp,0
	wrax	bp,0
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
	wrax	lagp,ENV_SPAN
	sof	1.0,ENV_LO
	exp	1.0,0
	wrax	kenv,0

	; The envelope follows the input level at kenv per sample.
	ldax	ADCL
	absa
	rdax	env,-1.0
	mulx	kenv
	rdax	env,1.0
	wrax	env,0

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

	mulx	depth
	rdax	env,ENV_AMOUNT
	sof	1.0,CENTRE
	exp	1.0,0
	wrax	f,0

	ldax	ADCL
	sof	IN_SCALE,0
	rdax	lp,-1.0
	rdax	bp,-DAMP
	mulx	f
	rdax	bp,1.0
	wrax	bp,1.0
	mulx	f
	rdax	lp,1.0
	wrax	lp,1.0
	sof	1.9999,0
	sof	WET_GAIN/2,0			; a multiplier stops at 2, so the gain takes two steps

	wrax	DACL,1.0
	wrax	DACR,0
