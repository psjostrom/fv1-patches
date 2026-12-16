; Tunnel: short loops that cycle into a drone, modelled on the Hologram
; Microcosm's Tunnel.
;
; A short loop of what you just played repeats over and over. Each pass feeds
; back through two diffusers and a lowpass, so the notes blur and darken into
; a drone, and new playing slowly replaces the old. A slow wander on the loop
; length keeps the drone moving. The program outputs only the loop. Mix at
; noon puts the drone under the guitar, and Mix fully wet is the drone alone.
;
; Controls
;   Control 1 (POT0)  Rate   loop length, 500 ms at 7:00 to 60 ms at full,
;                            exponential
;   Control 2 (POT1)  X      how fast the drone wanders, 0.05 Hz to 2 Hz
;   Control 3 (POT2)  Amount how long the loop holds: feedback from 50 % to
;                            99 %, which keeps a note for about a second at
;                            noon and many seconds at full
;
; The wander swings the loop length by 1 % with a sine, which bends the pitch
; of each pass a little. The feedback turns itself down as the loop gets loud,
; so a held drone settles below clipping.
;
; Delay positions are in units of 32768 samples, d / 32768, which is also
; seconds, and ADDR_PTR takes them as they are. RMPA reads the whole sample
; and ignores the sub-sample part in the low 8 bits. A read of the whole
; sample alone would jump a sample each time the wander crosses one, which
; adds a buzzy hash to bright playing on every pass. So the loop reads the
; two samples around its position and blends them by the sub-sample part.
; Fifteen exact doublings scale the sub-sample part up to a fraction.

	equ	LOOP_LO		-0.0626		; loop = 2 ^ (16 * (LOOP_LO + LOOP_SPAN * Rate)) s:
	equ	LOOP_SPAN	-0.1917		; 500 ms at 7:00 to 60 ms at full, 173 ms at noon
	equ	FB_LO		0.5
	equ	FB_SPAN		0.49
	equ	WANDER		0.01		; the wander swings the loop length +- 1 %
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz in the loop
	equ	RATE_LO		0.171		; f = 10 Hz * (RATE_LO + RATE_SPAN * X) ^ 3
	equ	RATE_SPAN	0.414		; 0.05 Hz to 2 Hz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.0		; the repeats add about 1 dB, which brings it to Julia's level

	mem	buf		16600		; the longest loop is 500 ms plus the wander
	mem	ap1		187
	mem	ap2		311

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	fb		REG4
	equ	loop		REG5		; loop length, d / 32768
	equ	lfo		REG6
	equ	out		REG7		; the loop's output, before the output gain
	equ	env		REG8
	equ	fbe		REG9
	equ	lp		REG10
	equ	pos		REG11		; where the loop reads, d / 32768
	equ	fr		REG12		; minus the sub-sample part, 0 to -1
	equ	tmp		REG13
	equ	one		REG14		; one sample, 1 / 32768

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	out,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT0
	wrax	lagp,0
	or	0x000100
	wrax	one,0

main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,FB_SPAN
	sof	1.0,FB_LO
	wrax	fb,0

	; Turn the feedback down once the loop gets loud, so it settles below
	; clipping: feedback * min(1, 2 * (0.65 - level)), never below zero. Below a
	; level of 0.15 the feedback is untouched, so quiet tails hold.
	ldax	out
	absa
	rdfx	env,0.002
	wrax	env,-1.0
	sof	1.0,0.65
	sof	1.9999,0
	skp	GEZ,fbok
	clr
fbok:	mulx	fb
	wrax	fbe,0

	; The input and the darkened, diffused loop go back into the buffer. The
	; diffusers run at half level, because an allpass swings well past its
	; input and would clip on loud, dense playing.
	ldax	out
	rdfx	lp,K_LP
	wrax	lp,0.5
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	mulx	fbe
	sof	1.9999,0
	rdax	ADCL,1.0
	wra	buf,0

	ldax	POT0
	rdfx	lagp,K_POT
	wrax	lagp,LOOP_SPAN
	sof	1.0,LOOP_LO
	exp	1.0,0
	wrax	loop,0

	ldax	POT1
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

	; Read the loop at loop * (1 + WANDER * lfo), between two samples.
	sof	WANDER,0
	mulx	loop
	rdax	loop,1.0
	wrax	pos,1.0
	wrax	ADDR_PTR,1.0
	and	0x0000ff
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0				; x -32768
	wrax	fr,0
	rmpa	1.0
	wrax	tmp,0				; the sample at pos
	ldax	pos
	rdax	one,1.0
	wrax	ADDR_PTR,0
	rmpa	-1.0				; minus the sample one further back
	rdax	tmp,1.0
	mulx	fr
	rdax	tmp,1.0
	wrax	out,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
