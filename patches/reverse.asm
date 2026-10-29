; Reverse: reversed grains with repeats, like a reverse delay.
;
; Each grain plays the last stretch of audio backwards. Two grains overlap by
; half, with triangle windows that sum to one, so the reversed stream never
; gaps. Feedback sends the reversed sound back into the buffer, so each repeat
; swells in again. The program outputs only the reversed sound. Mix at noon
; layers reversed swells under the guitar, and Mix fully wet is reverse only.
;
; Controls
;   Control 1 (POT0)  Rate   playback speed in three zones: an octave down,
;                            normal, or an octave up, all reversed
;   Control 2 (POT1)  Time   grain length, exponential
;   Control 3 (POT2)  Amount repeats: how much of each grain feeds back
;
; A grain that started q samples ago at speed s reads (1 + s) * q samples
; back. q counts whole samples, so the speeds 2 and 1 read whole samples, and
; the octave-down speed 0.5 reads every other position halfway between two
; samples, which the program averages.

	equ	LEN_LO		-0.244		; grain = 2 ^ (16 * (LEN_LO + LEN_SPAN * Time)) seconds: 67 ms
	equ	LEN_SPAN	0.141		; to 320 ms, 146 ms at noon
	equ	FB_MAX		0.7
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz on the repeats
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.35		; +1 dB, plus 1.6 dB for the overlap of two unrelated grains

	mem	buf		32000		; the octave-up zone reads 3 * 320 ms back

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	depthp		REG3
	equ	lagp		REG4
	equ	fb		REG5
	equ	kq		REG6		; (1 + speed) / 4
	equ	qa		REG7		; samples since each grain started
	equ	qb		REG8
	equ	onesmp		REG9		; one sample in ADDR_PTR units
	equ	addr		REG10
	equ	tap		REG11
	equ	sum		REG12
	equ	out		REG13
	equ	lp		REG14
	equ	xlen		REG15
	equ	env		REG17
	equ	fbe		REG18

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	wrax	pha,0
	wrax	qa,0
	wrax	qb,0
	wrax	out,0
	or	0x200000
	wrax	phb,0				; grain B starts half a grain later
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,FB_MAX
	wrax	fb,0

	; Turn the feedback down as the repeats get loud, so they settle below
	; clipping: feedback * (1 - 2 * level), never below zero.
	ldax	out
	absa
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	fb
	wrax	fbe,0

	ldax	out
	rdfx	lp,K_LP
	wrax	lp,1.0
	mulx	fbe
	rdax	ADCL,1.0
	wra	buf,0

	; The phase step is 0.5 / length = 2 ^ (16 * (-1 - xlen)) per sample.
	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,LEN_SPAN
	sof	1.0,LEN_LO
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

	; Speed zone: (1 + s) / 4 is 0.375, 0.5 or 0.75.
	clr
	or	0x300000
	wrax	kq,0
	ldax	POT0
	sof	1.0,-0.3330078125
	skp	NEG,zoned
	clr
	or	0x400000
	wrax	kq,0
	ldax	POT0
	sof	1.0,-0.6669921875
	skp	NEG,zoned
	clr
	or	0x600000
	wrax	kq,0
	; Grain A
zoned:	ldax	qa
	rdax	onesmp,1.0
	wrax	qa,0
	ldax	pha
	rdax	inc,1.0
	wrax	pha,1.0
	sof	1.0,-0.5
	skp	NEG,runa
	wrax	pha,0
	wrax	qa,0
runa:	ldax	qa
	mulx	kq
	wrax	addr,1.0
	rdax	addr,1.0
	wrax	addr,1.0
	rdax	addr,1.0
	wrax	addr,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap,0
	ldax	addr
	and	0x000080			; halfway between two samples?
	skp	ZRO,wholea
	ldax	addr
	rdax	onesmp,1.0
	wrax	ADDR_PTR,0
	rmpa	0.5
	rdax	tap,0.5
	wrax	tap,0
wholea:	ldax	pha
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	mulx	tap
	wrax	sum,0

	; Grain B, half a grain later.
	ldax	qb
	rdax	onesmp,1.0
	wrax	qb,0
	ldax	phb
	rdax	inc,1.0
	wrax	phb,1.0
	sof	1.0,-0.5
	skp	NEG,runb
	wrax	phb,0
	wrax	qb,0
runb:	ldax	qb
	mulx	kq
	wrax	addr,1.0
	rdax	addr,1.0
	wrax	addr,1.0
	rdax	addr,1.0
	wrax	addr,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap,0
	ldax	addr
	and	0x000080
	skp	ZRO,wholeb
	ldax	addr
	rdax	onesmp,1.0
	wrax	ADDR_PTR,0
	rmpa	0.5
	rdax	tap,0.5
	wrax	tap,0
wholeb:	ldax	phb
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999
	mulx	tap
	rdax	sum,1.0
	wrax	out,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
