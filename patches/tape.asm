; Tape: wow and flutter, modelled on the Strymon Deco's lag deck.
;
; A tape machine's speed wavers in two ways. Wow is a slow drift from the reel
; and the pinch roller, and flutter is a fast, small shake from the capstan.
; This program plays the signal back from a moving tape head: a slow sine for
; the wow and a fixed 7 Hz triangle for the flutter. Two lowpass stages dull
; the top end like worn tape. The program outputs only the tape signal. Mix at
; noon doubles the guitar with a wavering copy, and Mix fully wet is a warped
; record.
;
; Controls
;   Control 1 (POT0)  Rate   wow speed
;   Control 2 (POT1)  X      how far the playback head trails, 5 ms to 30 ms,
;                            exponential. It always trails further than the
;                            swing reaches.
;   Control 3 (POT2)  Amount how far the tape speed wavers, up to 4 ms
;
; Unlike the chorus patches, the swing here is a fixed number of samples, not
; a fraction of the trail, so turning X up doubles the guitar without more
; wobble.
;
; Delay positions are in units of 2048 samples (d / 2048), so the sub-sample
; part of a position sits in its low 12 bits. ADDR_PTR takes d / 32768.

	equ	LAG_LO		-0.2277		; trail = 2 ^ (16 * (LAG_LO + LAG_SPAN * knob)) * 2048 samples
	equ	LAG_SPAN	0.1615		; 164 samples (5 ms) to 983 samples (30 ms), 12 ms at noon
	equ	SWING_MAX	0.064		; full Amount swings 131 samples, 4 ms
	equ	FLUTTER		0.1		; share of the swing that is flutter
	equ	FLUTTER_INC	896		; 7 Hz phase step: 7 / 65536 * 2^23
	equ	RATE_LO		0.215		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.5		; 0.1 Hz to 3.6 Hz
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz, twice
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	mem	tape		1200		; the longest delay is 983 + 131 samples

	equ	phase		REG0		; wow phase, 0 to 0.5 per cycle
	equ	fphase		REG1		; flutter phase
	equ	ratep		REG2
	equ	depthp		REG3
	equ	lagp		REG4
	equ	swing		REG5
	equ	lag		REG6		; d / 2048
	equ	lfo		REG7
	equ	flut		REG8
	equ	u		REG9
	equ	tap0		REG10
	equ	diff		REG11
	equ	onesmp		REG12		; one sample in ADDR_PTR units
	equ	finc		REG13
	equ	lp1		REG14
	equ	lp2		REG15

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	or	FLUTTER_INC
	wrax	finc,0
	wrax	phase,0
	wrax	fphase,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
	rdfx	lp1,K_LP
	wrax	lp1,1.0
	wra	tape,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,SWING_MAX
	wrax	swing,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,LAG_SPAN
	sof	1.0,LAG_LO
	exp	1.0,0
	wrax	lag,0

	; Flutter: a 7 Hz triangle, scaled to +- FLUTTER.
	ldax	fphase
	rdax	finc,1.0
	and	0x3fffff
	wrax	fphase,1.0
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	2*FLUTTER,0
	wrax	flut,0

	; Wow: a sine at the Rate frequency.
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

	; Read position is lag + swing * ((1 - FLUTTER) * wow + flutter).
	sof	1-FLUTTER,0
	rdax	flut,1.0
	mulx	swing
	rdax	lag,1.0
	wrax	u,0.0625
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	0.0625,0
	rdax	onesmp,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x000fff			; sub-sample part, times 2^-11
	log	1.0,0.6875			; times 2^11
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0

	rdfx	lp2,K_LP
	wrax	lp2,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
