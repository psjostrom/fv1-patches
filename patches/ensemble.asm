; Ensemble: three-voice chorus, modelled on the Dytronics Tri-Stereo Chorus.
;
; One chorus voice wobbles in pitch. Three voices whose LFOs run 120 degrees
; apart always have one rising, one falling and one turning, so the sum
; shimmers without an audible wobble. The program outputs only the three
; voices. Mix at noon is the ensemble blend, and Mix fully wet is a dense
; three-way detune. The Tri-Chorus sweeps its three delay lines with sines.
; This program uses triangles, because three sine shapers do not fit in the
; FV-1's 128 instructions.
;
; Controls
;   Control 1 (POT0)  Rate   0.1 Hz to 7.8 Hz, about 1.8 Hz at noon
;   Control 2 (POT1)  X      centre delay of all three voices, 1 ms to 11.8 ms,
;                            6.4 ms at noon
;   Control 3 (POT2)  Amount delay swing, 0 to 73 % of the centre delay, squared taper
;
; The ranges are Julia's, so the same knob settings compare one voice with
; three.
;
; Delay positions are in units of 1024 samples (d / 1024), so the sub-sample
; part of a position sits in its low 13 bits. ADDR_PTR takes d / 32768.

	equ	LAG_MIN		0.03125		; 32 samples, 1 ms
	equ	LAG_SPAN	0.3471		; full X is 387 samples, 11.8 ms
	equ	DEPTH_MAX	0.729		; swing at full Amount, as a fraction of the centre delay
	equ	RATE_LO		0.2154		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.7061		; 0.1 Hz to 7.8 Hz
	equ	K_LP		0.784		; one-pole lowpass at 8 kHz, like a BBD's filters
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	OUT_GAIN	0.58		; three voices that partly cancel, at Julia's level at noon

	mem	bbd		700		; the longest delay is 387 * 1.729 = 669 samples

	equ	phase		REG0		; LFO phase, 0 to 0.5 per cycle
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	lag		REG5		; centre delay, d / 1024
	equ	u		REG6		; read position of the current voice, d / 1024
	equ	tap0		REG7
	equ	diff		REG8
	equ	sum		REG9
	equ	lpin		REG10
	equ	lpout		REG11

	skp	RUN,main
	clr
	wrax	phase,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
	rdfx	lpin,K_LP
	wrax	lpin,1.0
	wra	bbd,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,1.0
	mulx	depthp
	sof	DEPTH_MAX,0
	wrax	depth,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,1.0
	sof	LAG_SPAN,LAG_MIN
	wrax	lag,0

	; Phase step per sample is f / 65536.
	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	0.0390625,0			; 0.0390625 * 0.00390625 = 10 / 65536
	sof	0.00390625,0
	rdax	phase,1.0
	and	0x3fffff			; wraps the phase at 0.5
	wrax	phase,1.0

	; Voice 1. The triangle runs from -1 to 1.
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	mulx	depth
	mulx	lag
	rdax	lag,1.0
	wrax	u,0.03125
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	1.0,0.0009765625		; one sample later
	sof	0.03125,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x001fff			; sub-sample part, times 2^-10
	log	1.0,0.625			; times 2^10, through log2 and back
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0
	wrax	sum,0

	; Voice 2, a third of a cycle later.
	ldax	phase
	sof	1.0,0.1669921875
	and	0x3fffff
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	mulx	depth
	mulx	lag
	rdax	lag,1.0
	wrax	u,0.03125
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	1.0,0.0009765625
	sof	0.03125,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x001fff
	log	1.0,0.625
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0
	rdax	sum,1.0
	wrax	sum,0

	; Voice 3, two thirds of a cycle later.
	ldax	phase
	sof	1.0,0.3330078125
	and	0x3fffff
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	mulx	depth
	mulx	lag
	rdax	lag,1.0
	wrax	u,0.03125
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	1.0,0.0009765625
	sof	0.03125,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x001fff
	log	1.0,0.625
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0
	rdax	sum,1.0

	sof	OUT_GAIN,0
	rdfx	lpout,K_LP
	wrax	lpout,1.0
	wrax	DACL,1.0
	wrax	DACR,0
