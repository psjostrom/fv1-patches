; Flanger: slow, soft flanger, modelled on the EHX Electric Mistress.
;
; A flanger is a chorus with a very short delay and some feedback. Mixed with
; the dry signal, the delayed copy cancels at a comb of frequencies, and the
; LFO sweeps the comb up and down. The program outputs only the delayed,
; fed-back signal. Mix at noon is the jet sweep, and Mix fully wet is a
; resonant vibrato.
;
; Controls
;   Control 1 (POT0)  Rate   LFO speed, slow enough for long ambient sweeps
;   Control 2 (POT1)  X      centre delay, the flanger's Manual control
;   Control 3 (POT2)  Amount delay swing as a fraction of the centre delay. All knobs at
;                            noon sweep 1.9 ms to 4.7 ms, like a Mistress.
;
; Delay positions are in units of 512 samples (d / 512).

	equ	LAG_MIN		0.03125		; 16 samples, 0.5 ms
	equ	LAG_SPAN	0.3535		; full X is 197 samples, 6 ms
	equ	DEPTH_MAX	0.85		; swing at full Amount, as a fraction of the centre delay
	equ	RATE_LO		0.126		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.543		; 0.02 Hz to 3 Hz
	equ	FEEDBACK	0.35		; low notes peak at 1 / (1 - 0.35) = 1.5 times
	equ	K_LP		0.784		; one-pole lowpass at 8 kHz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.06		; with the feedback's 0.5 dB, this matches Julia's level

	mem	bbd		512

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	lag		REG5
	equ	u		REG6
	equ	tap0		REG7
	equ	diff		REG8
	equ	fb		REG9		; last output, fed back into the delay
	equ	lpin		REG10

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	fb,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
	rdax	fb,FEEDBACK
	rdfx	lpin,K_LP
	wrax	lpin,1.0
	wra	bbd,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_MAX
	wrax	depth,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,1.0
	sof	LAG_SPAN,LAG_MIN
	wrax	lag,0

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

	; Triangle LFO, like a BBD flanger's sweep generator.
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
	wrax	fb,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
