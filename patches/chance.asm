; Chance: random slices of your playing are caught in an echo, modelled on the
; OBNE Parting's Chance.
;
; The input passes a gate before it enters the echo. A slice clock ticks every
; half echo time. At each tick the gate opens for one slice with the odds that
; Amount sets, so only random pieces of your playing are caught. Two grains read
; the echo, and each grain plays its slice forwards or backwards, 50/50. The
; echo feeds back through two diffusers and a lowpass, so each repeat smears
; further into a wash. The program outputs only the echo. Mix at noon layers
; the catches over the guitar. Mix fully wet is the catches alone, silent
; until something is caught.
;
; Controls
;   Control 1 (POT0)  Rate   echo time, 640 ms at 7:00 to 100 ms at full,
;                            exponential
;   Control 2 (POT1)  X      repeats and wash: feedback up to 85 %
;   Control 3 (POT2)  Amount the odds that a slice is caught: Amount squared,
;                            1 in 4 at noon, every slice at full
;
; A grain is half the echo time D long. A forward grain reads D back. A
; backward grain starts D / 2 back and moves two samples further back each
; sample, so it plays the same slice in reverse at normal speed. The two
; grains share one phase: grain A starts when it wraps and grain B when it
; passes a quarter, so their triangle windows always sum to one.

	equ	D_LO		-0.2076		; D = 2 ^ (16 * (D_LO + D_SPAN * (1 - Rate))) seconds:
	equ	D_SPAN		0.1674		; 640 ms at 7:00 to 100 ms at full, 253 ms at noon
	equ	FB_MAX		0.85
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz on the repeats
	equ	K_GATE		0.006		; 5 ms gate fades
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.35		; +1 dB, plus 1.6 dB for the overlap of two unrelated grains

	mem	buf		31500		; a backward grain reads up to 1.5 * 640 ms back
	mem	ap1		223
	mem	ap2		379

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	dly		REG2		; D, an even number of samples, d / 32768
	equ	half		REG3		; D / 2
	equ	lagp		REG4
	equ	depthp		REG5
	equ	fbk		REG6
	equ	env		REG7
	equ	fbe		REG8
	equ	rnd		REG9		; shift register, stepped every sample
	equ	tmp		REG10
	equ	chance		REG11
	equ	catch		REG12		; 1 while the current slice is caught
	equ	gate		REG13		; catch, smoothed
	equ	offa		REG14		; where each grain reads, d / 32768
	equ	offb		REG15
	equ	stpa		REG16		; how far each read moves back per sample
	equ	stpb		REG17
	equ	wa		REG18		; grain A's window. Grain B's is 1 - wa.
	equ	lp		REG19
	equ	fb		REG20		; last echo, before the output gain

	skp	RUN,main
	clr
	wrax	ph,0
	wrax	stpa,0
	wrax	stpb,0
	wrax	catch,0
	wrax	gate,0
	wrax	fb,0
	or	0x5a3c96
	wrax	rnd,0

main:	ldax	POT1
	rdfx	depthp,K_POT
	wrax	depthp,FB_MAX
	wrax	fbk,0

	; Turn the feedback down as the echo gets loud, so it settles below
	; clipping: feedback * (1 - 2 * output level), never below zero. The level
	; is measured after the output gain, because a forward and a backward grain
	; over the same slice add up to more than the average shows.
	ldax	fb
	absa
	sof	WET_GAIN,0
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	fbk
	wrax	fbe,0

	; The gated input and the diffused echo go into the buffer.
	ldax	catch
	rdfx	gate,K_GATE
	wrax	gate,0
	ldax	ADCL
	mulx	gate
	wrax	tmp,0
	ldax	fb
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	mulx	fbe
	rdax	tmp,1.0
	wra	buf,0

	; Step the 23-bit shift register: rnd << 1, with the taps added when bit
	; 22 falls out. rnd stays in [0, 1), so it is also a uniform random number.
	ldax	rnd
	sof	1.0,-0.5
	skp	NEG,rlo
	wrax	rnd,1.0
	rdax	rnd,1.0
	xor	0x040001
	skp	0,rdone
rlo:	ldax	rnd
	rdax	rnd,1.0
rdone:	wrax	rnd,0

	ldax	POT2
	mulx	POT2
	wrax	chance,0

	; The echo time, and the phase step for a grain of D / 2:
	; 0.5 / (D / 2) = 2 ^ (16 * (-1 - x + 1/16)).
	ldax	POT0
	xor	0x7fffff			; 1 - Rate, so the echo gets shorter clockwise
	rdfx	lagp,K_POT
	wrax	lagp,D_SPAN
	sof	1.0,D_LO
	wrax	tmp,1.0
	exp	1.0,0
	and	0x7ffe00
	wrax	dly,0.5
	wrax	half,0
	ldax	tmp
	sof	-1.0,-0.9375
	exp	1.0,0
	wrax	inc,0

	; Grain A starts when the phase wraps: forwards or backwards, 50/50.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,nowrap
	wrax	ph,0
	ldax	rnd
	sof	1.0,-0.5
	and	0x800000			; -1 backwards, 0 forwards
	wrax	stpa,1.0
	mulx	half
	rdax	dly,1.0
	wrax	offa,0
	ldax	stpa
	sof	-0.0078125,0
	sof	0.0078125,0			; 2^-14, two samples a sample, when backwards
	wrax	stpa,0

	; Grain B starts when the phase passes a quarter. The slice clock ticks
	; here too, and bits 15 to 9, uniform below 2^-7, decide the catch.
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	rnd
	sof	1.0,-0.5
	and	0x800000
	wrax	stpb,1.0
	mulx	half
	rdax	dly,1.0
	wrax	offb,0
	ldax	stpb
	sof	-0.0078125,0
	sof	0.0078125,0
	wrax	stpb,0
	ldax	rnd
	and	0x00fe00
	rdax	chance,-0.0078125
	and	0x800000
	sof	-1.0,0
	wrax	catch,0

nob:	ldax	offb
	rdax	stpb,1.0
	wrax	offb,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	wrax	wa,0
	ldax	offa
	rdax	stpa,1.0
	wrax	offa,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tmp,-1.0
	mulx	wa
	rdax	tmp,1.0				; B + wa * (A - B)

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
