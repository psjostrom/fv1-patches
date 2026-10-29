; Sparkle: a diffuse grain wash where a rare grain plays an octave up.
;
; Two grains take turns replaying slices of the last second, each from a
; random point behind the playhead, as in Haze. Each new grain may play at
; double speed instead, an octave up, with the odds that Amount sets. The wash
; feeds back through four diffusers, so the grains blur into a smooth bed, and
; an octave grain that feeds back can sparkle once more, two octaves up. The
; program outputs only the wash. Mix at noon floats it under the guitar, and
; Mix fully wet is the wash alone.
;
; Controls
;   Control 1 (POT0)  Rate   how often a new grain starts: grain length
;                            400 ms down to 50 ms
;   Control 2 (POT1)  Time   how far back the wash reaches, 40 ms to 280 ms,
;                            exponential. Grains start up to 80 % either side.
;   Control 3 (POT2)  Amount the odds that a grain plays an octave up: none,
;                            1 in 8 at noon, 1 in 4 at full
;
; Every grain starts one grain length further back than its scattered point.
; A normal grain reads that point the whole time. An octave grain moves its
; read point one sample nearer each sample, so it reads two samples per
; sample, whole samples only, and ends at the scattered point.

	equ	LEN_LO		-0.0826		; grain = 2 ^ (16 * (LEN_LO + LEN_SPAN * Rate)) seconds:
	equ	LEN_SPAN	-0.1875		; 400 ms down to 50 ms, 141 ms at noon
	equ	REACH_LO	-0.2902		; reach = 2 ^ (16 * (REACH_LO + REACH_SPAN * Time)) seconds:
	equ	REACH_SPAN	0.1754		; 40 ms to 280 ms, 106 ms at noon
	equ	SCATTER		0.8
	equ	ODDS_MAX	0.25
	equ	FEEDBACK	0.5
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.75		; one-pole lowpass at 7 kHz
	equ	WET_GAIN	1.31		; +1 dB, plus 0.3 dB for grains that partly cancel

	mem	buf		30800		; the farthest grain starts 400 ms + 280 ms * 1.8 back
	mem	ap1		223
	mem	ap2		379
	mem	ap3		557
	mem	ap4		773

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	len		REG3		; grain length, d / 32768
	equ	reach		REG4
	equ	env		REG5
	equ	rnd		REG6		; shift register, stepped every sample
	equ	tmp		REG7
	equ	offa		REG8		; where each grain reads, whole samples
	equ	offb		REG9
	equ	stpa		REG10		; minus one sample for an octave grain, else 0
	equ	stpb		REG11
	equ	sum		REG12
	equ	lp		REG13
	equ	fb		REG14		; last wash, before the output gain

	skp	RUN,main
	clr
	wrax	pha,0
	wrax	stpa,0
	wrax	stpb,0
	or	0x5a3c96
	wrax	rnd,0
	or	0x200000
	wrax	phb,0				; grain B starts half a grain later

	; The input and the diffused wash go into the buffer. The feedback turns
	; down as the wash gets loud: FEEDBACK * (1 - 2 * level), never below zero.
main:	ldax	fb
	absa
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	sof	FEEDBACK,0
	mulx	fb
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	rda	ap3#,K_AP
	wrap	ap3,-K_AP
	rda	ap4#,K_AP
	wrap	ap4,-K_AP
	rdax	ADCL,1.0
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

	; The grain length, and the phase step 0.5 / length = 2 ^ (16 * (-1 - x)).
	ldax	POT0
	sof	LEN_SPAN,LEN_LO
	wrax	tmp,1.0
	exp	1.0,0
	wrax	len,0
	ldax	tmp
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

	ldax	POT1
	sof	REACH_SPAN,REACH_LO
	exp	1.0,0
	wrax	reach,0

	; Grain A. A new grain starts len + reach * (1 + scatter * random) back,
	; and plays an octave up with odds Amount * ODDS_MAX.
	ldax	pha
	rdax	inc,1.0
	wrax	pha,1.0
	sof	1.0,-0.5
	skp	NEG,runa
	wrax	pha,0
	ldax	rnd
	sof	2*SCATTER,-SCATTER
	mulx	reach
	rdax	reach,1.0
	rdax	len,1.0
	and	0x7fff00
	wrax	offa,0
	ldax	rnd
	rdax	POT2,-ODDS_MAX
	and	0x800000			; -1 for an octave grain
	sof	0.0078125,0
	sof	0.00390625,0			; -2^-15, minus one sample
	wrax	stpa,0
runa:	ldax	offa
	rdax	stpa,1.0
	wrax	offa,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	pha
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	mulx	tmp
	wrax	sum,0

	; Grain B, half a grain later.
	ldax	phb
	rdax	inc,1.0
	wrax	phb,1.0
	sof	1.0,-0.5
	skp	NEG,runb
	wrax	phb,0
	ldax	rnd
	sof	2*SCATTER,-SCATTER
	mulx	reach
	rdax	reach,1.0
	rdax	len,1.0
	and	0x7fff00
	wrax	offb,0
	ldax	rnd
	rdax	POT2,-ODDS_MAX
	and	0x800000
	sof	0.0078125,0
	sof	0.00390625,0
	wrax	stpb,0
runb:	ldax	offb
	rdax	stpb,1.0
	wrax	offb,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	phb
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999
	mulx	tmp
	rdax	sum,1.0

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
