; Arp: grains of what you just played, replayed as a rising arpeggio,
; modelled on the Hologram Microcosm's Arp.
;
; Two grains take turns replaying the recent past. Each new grain takes the
; next step of a four-step pattern: the root, a fifth up, an octave up, a
; fifth up. A grain that plays faster sounds higher, so the steps come back as
; an arpeggio of whatever you are playing. Each step plays with the odds that
; Amount sets, and a step that does not play is a rest. The pattern goes on
; through the rests. Feedback sends the arpeggio back into the buffer, where
; the next grains raise it again into wider cascades. The program outputs
; only the grains. Mix at noon sets the arpeggio around the guitar, and Mix
; fully wet is the arpeggio alone.
;
; Controls
;   Control 1 (POT0)  Rate   step length: a step every 400 ms down to every
;                            60 ms, about 155 ms at noon
;   Control 2 (POT1)  X      how much it repeats: feedback up to 60 %
;   Control 3 (POT2)  Amount the odds that a step plays, 25 % up to every step
;
; Grain A alternates the root and the octave, and grain B always plays the
; fifth, which makes the pattern root, fifth, octave, fifth. A grain at speed s
; that started q samples ago reads 75 ms + (s - 1)(len - q) back, so it begins
; (s - 1) * len further back and ends 75 ms back. Grain A keeps 1 - s, 0 or -1,
; so it fits in a register, and multiplies q - len by it. The fifth's read
; position lands halfway between samples on odd steps, where the program
; averages the two samples either side. Each grain decides at its start
; whether it plays: it plays when the shift register rnd is below P_LO +
; P_SPAN * Amount. A silent grain multiplies its window by 0, so it starts and
; ends at window zeros.

	equ	LEN_HI		-0.0201		; grain = 2 ^ (16 * (LEN_HI - LEN_SPAN * Rate)) seconds:
	equ	LEN_SPAN	0.1711		; 800 ms at 7:00 down to 120 ms at full, a step every half grain
	equ	LAG		0.075		; how far back the grains reach, 75 ms, as d / 32768 at Fs = 32768
	equ	P_LO		0.25		; odds that a grain plays: P_LO + P_SPAN * Amount,
	equ	P_SPAN		0.76		; every grain from Amount 0.99
	equ	FB_MAX		0.6
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz in the feedback
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.35		; +1 dB, plus 1.6 dB for the overlap of two unrelated grains

	mem	buf		32000		; the farthest read is 75 ms + 800 ms back, for the octave

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	len		REG3		; grain length, d / 32768
	equ	depthp		REG4
	equ	rnd		REG5		; shift register, stepped every sample
	equ	fb		REG6
	equ	ga		REG7		; -1 while the grain plays, 0 when silent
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
	equ	ka		REG19		; grain A's 1 - s: 0 for the root, -1 for the octave
	equ	wa		REG20
	equ	gb		REG21

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	wrax	pha,0
	wrax	qa,0
	wrax	qb,0
	wrax	out,0
	wrax	ka,0
	wrax	ga,0				; the first grains are silent
	wrax	gb,0
	or	0x200000
	wrax	phb,1.0				; grain B starts half a grain later
	wrax	rnd,0
	ldax	POT1
	wrax	depthp,0

main:	ldax	POT1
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

	; The grain length, and the phase step 0.5 / length = 2 ^ (16 * (-1 - xlen)).
	ldax	POT0
	sof	-LEN_SPAN,LEN_HI
	wrax	xlen,1.0
	exp	1.0,0
	and	0x7fff00
	wrax	len,0
	ldax	xlen
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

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

	; Grain A, switching between the root and the octave at each start. At
	; its start it also decides whether it plays.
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
	xor	0x800000
	wrax	ka,0
	ldax	rnd
	rdax	POT2,-P_SPAN
	sof	1.0,-P_LO
	and	0x800000
	wrax	ga,0
runa:	ldax	qa
	rdax	len,-1.0
	mulx	ka
	sof	1.0,LAG
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap,0
	ldax	pha
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	wrax	wa,1.0
	mulx	tap
	mulx	ga				; grain A negated, or 0 when silent
	wrax	sum,0

	; Grain B, the fifth, half a grain later: reads LAG + (len - q) / 2 back.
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
	ldax	rnd
	rdax	POT2,-P_SPAN
	sof	1.0,-P_LO
	and	0x800000
	wrax	gb,0
runb:	ldax	len
	rdax	qb,-1.0
	sof	0.5,LAG
	wrax	addr,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap,0
	ldax	addr
	and	0x000080			; halfway between two samples?
	skp	ZRO,wholeb
	rdax	addr,1.0			; half a sample on rounds up to the next sample
	wrax	ADDR_PTR,0
	rmpa	0.5
	rdax	tap,0.5
	wrax	tap,0
wholeb:	ldax	gb
	skp	ZRO,silb
	ldax	wa
	sof	-1.0,0.999
	mulx	tap
silb:	rdax	sum,-1.0
	wrax	out,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
