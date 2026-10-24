; Tunnel: short loops that cycle into a drone, modelled on the Hologram
; Microcosm's Tunnel.
;
; A loop of the last Lag milliseconds plays over and over. Each pass feeds
; back through two diffusers and a lowpass, so the notes blur and darken into
; a drone, and new playing slowly replaces the old. A slow wander on the loop
; length keeps the drone moving. The program outputs only the loop. Mix at
; noon puts the drone under the guitar, and Mix fully wet is the drone alone.
;
; Controls
;   Control 1 (POT0)  Rate   how fast the drone wanders, 0.05 Hz to 2 Hz
;   Control 2 (POT1)  Depth  how long the loop holds: feedback from 50 % to
;                            99 %, which keeps a note for about a second at
;                            noon and many seconds at full
;   Control 3 (POT2)  Lag    loop length, 60 ms to 500 ms, exponential
;
; The wander swings the loop length by 1 % with a sine, which bends the pitch
; of each pass a little. The feedback turns itself down as the loop gets loud,
; so a held drone settles below clipping.
;
; Delay positions are in units of 32768 samples, d / 32768, which is also
; seconds, and ADDR_PTR takes them as they are. The sub-sample part is in the
; low 8 bits, which fifteen exact doublings would scale, so this patch reads
; the whole sample below instead: a 1 % swing moves the loop by at most
; 1.6 samples per cycle, and the diffusers smooth the steps.

	equ	LOOP_LO		-0.2537		; loop = 2 ^ (16 * (LOOP_LO + LOOP_SPAN * Lag)) s:
	equ	LOOP_SPAN	0.1911		; 60 ms to 500 ms, 173 ms at noon
	equ	FB_LO		0.5
	equ	FB_SPAN		0.49
	equ	WANDER		0.01		; the wander swings the loop length +- 1 %
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz in the loop
	equ	RATE_LO		0.171		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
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

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	out,0
	ldax	POT1
	wrax	depthp,0
	ldax	POT2
	wrax	lagp,0

main:	ldax	POT1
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

	; The input and the darkened, diffused loop go back into the buffer.
	ldax	out
	rdfx	lp,K_LP
	wrax	lp,1.0
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	mulx	fbe
	rdax	ADCL,1.0
	wra	buf,0

	ldax	POT2
	rdfx	lagp,K_POT
	wrax	lagp,LOOP_SPAN
	sof	1.0,LOOP_LO
	exp	1.0,0
	wrax	loop,0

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

	; Read the loop at loop * (1 + WANDER * lfo), the whole sample below.
	sof	WANDER,0
	mulx	loop
	rdax	loop,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	out,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
