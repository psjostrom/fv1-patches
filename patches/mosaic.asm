; Mosaic: octave fragments, modelled on the Hologram Microcosm's Mosaic.
;
; Two grains take turns replaying the recent past. Grain A plays it at double
; speed, an octave up, and grain B at half speed, an octave down. Their
; windows overlap by half, so the output trades octave-up and octave-down
; fragments of what you just played. Feedback sends the fragments back into
; the buffer, where the next grains shift them again into wider octaves. The
; program outputs only the fragments. Mix at noon sets them around the guitar,
; and Mix fully wet is the fragments alone.
;
; Controls
;   Control 1 (POT0)  Rate   fragment rate: grain length 400 ms down to 50 ms
;   Control 2 (POT1)  Time   how far back the fragments start, 0 to 400 ms
;   Control 3 (POT2)  Amount cascade: how much feeds back into more octaves
;
; A double-speed grain that started q samples ago reads (start - q) back, so it
; begins a grain length plus Time back and ends Time back. A half-speed grain
; reads (Time + q / 2) back. That lands halfway between samples on odd q, where
; the program averages the two samples.

	equ	LEN_LO		-0.0826		; grain = 2 ^ (16 * (LEN_LO + LEN_SPAN * Rate)) seconds:
	equ	LEN_SPAN	-0.1875		; 400 ms down to 50 ms, 141 ms at noon
	equ	LAG_MAX		0.4		; seconds, as d / 32768 at Fs = 32768
	equ	FB_MAX		0.6
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz in the feedback
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.35		; +1 dB, plus 1.6 dB for the overlap of two unrelated grains

	mem	buf		32000		; the farthest read is 400 ms + 400 ms back

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	len		REG3		; grain length, d / 32768
	equ	depthp		REG4
	equ	lagp		REG5
	equ	fb		REG6
	equ	lag		REG7
	equ	qa		REG8		; samples since each grain started
	equ	qb		REG9
	equ	onesmp		REG10		; one sample in ADDR_PTR units
	equ	addr		REG11
	equ	tap		REG12
	equ	sum		REG13
	equ	out		REG14
	equ	lp		REG15
	equ	xlen		REG16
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

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,LAG_MAX
	and	0x7fff00
	wrax	lag,0

	; The grain length, and the phase step 0.5 / length = 2 ^ (16 * (-1 - xlen)).
	ldax	POT0
	sof	LEN_SPAN,LEN_LO
	wrax	xlen,1.0
	exp	1.0,0
	and	0x7fff00
	wrax	len,0
	ldax	xlen
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

	; Grain A, an octave up: reads len + lag - q back.
	ldax	qa
	rdax	onesmp,1.0
	wrax	qa,0
	ldax	pha
	rdax	inc,1.0
	wrax	pha,1.0
	sof	1.0,-0.5
	skp	NEG,runa
	wrax	pha,0
	wrax	qa,0
runa:	ldax	len
	rdax	lag,1.0
	rdax	qa,-1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap,0
	ldax	pha
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	mulx	tap
	wrax	sum,0

	; Grain B, an octave down, half a grain later: reads lag + q / 2 back.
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
	sof	0.5,0
	rdax	lag,1.0
	wrax	addr,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap,0
	ldax	addr
	and	0x000080			; halfway between two samples?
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
