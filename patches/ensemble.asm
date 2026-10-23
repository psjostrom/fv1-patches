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
;   Control 1 (POT0)  Rate   LFO speed
;   Control 2 (POT1)  Depth  delay swing as a fraction of Lag, squared taper
;   Control 3 (POT2)  Lag    centre delay of all three voices
;
; Delay positions are in units of 512 samples (d / 512), so the sub-sample
; part of a position sits in its low 14 bits. ADDR_PTR takes d / 32768.

	equ	LAG_MIN		0.0625		; 32 samples, 1 ms
	equ	LAG_SPAN	0.5		; full Lag is 288 samples, 8.8 ms
	equ	DEPTH_MAX	0.3		; swing at full Depth, as a fraction of Lag
	equ	RATE_LO		0.171		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.623		; 0.05 Hz to 5 Hz
	equ	K_LP		0.784		; one-pole lowpass at 8 kHz, like a BBD's filters
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	OUT_GAIN	0.5		; three voices that partly cancel, at Julia's level

	mem	bbd		512

	equ	phase		REG0		; LFO phase, 0 to 0.5 per cycle
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	lag		REG5		; centre delay, d / 512
	equ	u		REG6		; read position of the current voice, d / 512
	equ	tap0		REG7
	equ	diff		REG8
	equ	sum		REG9
	equ	lpin		REG10
	equ	lpout		REG11

	skp	RUN,main
	clr
	wrax	phase,0
	ldax	POT1
	wrax	depthp,0
	ldax	POT2
	wrax	lagp,0

main:	ldax	ADCL
	rdfx	lpin,K_LP
	wrax	lpin,1.0
	wra	bbd,0

	ldax	POT1
	rdfx	depthp,K_POT
	wrax	depthp,1.0
	mulx	depthp
	sof	DEPTH_MAX,0
	wrax	depth,0

	ldax	POT2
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
	wrax	u,0.015625
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	1.0,0.001953125			; one sample later
	sof	0.015625,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x003fff			; sub-sample part, times 2^-9
	log	1.0,0.5625			; times 2^9, through log2 and back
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
	wrax	u,0.015625
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	1.0,0.001953125
	sof	0.015625,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x003fff
	log	1.0,0.5625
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
	wrax	u,0.015625
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	1.0,0.001953125
	sof	0.015625,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x003fff
	log	1.0,0.5625
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0
	rdax	sum,1.0

	sof	OUT_GAIN,0
	rdfx	lpout,K_LP
	wrax	lpout,1.0
	wrax	DACL,1.0
	wrax	DACR,0
