; Arp: grains of what you just played, replayed as a rising arpeggio,
; modelled on the Hologram Microcosm's Arp.
;
; Two grains take turns replaying the recent past. Each new grain takes the
; next step of a four-step pattern: the root, a fifth up, an octave up, a
; fifth up. A grain that plays faster sounds higher, so the steps come back as
; an arpeggio of whatever you are playing. Feedback sends the arpeggio back
; into the buffer, where the next grains raise it again into wider cascades.
; The program outputs only the grains. Mix at noon sets the arpeggio around
; the guitar, and Mix fully wet is the arpeggio alone.
;
; Controls
;   Control 1 (POT0)  Rate   how fast it steps: a step every 400 ms down to
;                            every 60 ms, about 155 ms at noon
;   Control 2 (POT1)  Time   how far back the grains reach, 0 to 150 ms
;   Control 3 (POT2)  Amount how much it repeats: feedback up to 60 %
;
; Grain A alternates the root and the octave, and grain B always plays the
; fifth, which makes the pattern root, fifth, octave, fifth. A grain at speed s
; that started q samples ago reads lag + (s - 1)(len - q) back, so it begins
; (s - 1) * len further back and ends at Time. Grain A keeps (s - 1) / 2, 0 or
; 0.5, so it fits in a register, and doubles it exactly when used. The fifth's
; read position lands halfway between samples on odd steps, where the program
; averages the two samples either side.

	equ	LEN_LO		-0.0201		; grain = 2 ^ (16 * (LEN_LO + LEN_SPAN * Rate)) seconds:
	equ	LEN_SPAN	-0.1711		; 800 ms down to 120 ms, a step every half grain
	equ	LAG_MAX		0.15		; seconds, as d / 32768 at Fs = 32768
	equ	FB_MAX		0.6
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz in the feedback
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.35		; +1 dB, plus 1.6 dB for the overlap of two unrelated grains

	mem	buf		32000		; the farthest read is 150 ms + 800 ms back, for the octave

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
	equ	ka		REG19		; grain A's (s - 1) / 2: 0 for the root, 0.5 for the octave
	equ	wa		REG20

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	wrax	pha,0
	wrax	qa,0
	wrax	qb,0
	wrax	out,0
	wrax	ka,0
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

	; Turn the feedback down as the arpeggio gets loud, so it settles below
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

	; Grain A, switching between the root and the octave at each start.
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
	ldax	ka
	sof	-1.0,0.5
	wrax	ka,0
runa:	ldax	len
	rdax	qa,-1.0
	mulx	ka
	wrax	addr,1.0
	rdax	addr,1.0
	rdax	lag,1.0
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
	wrax	wa,1.0
	mulx	tap
	wrax	sum,0

	; Grain B, the fifth, half a grain later: reads lag + (len - q) / 2 back.
	; Its window is 1 minus grain A's.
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
runb:	ldax	len
	rdax	qb,-1.0
	sof	0.5,0
	rdax	lag,1.0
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
wholeb:	ldax	wa
	sof	-1.0,0.999
	mulx	tap
	rdax	sum,1.0
	wrax	out,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
