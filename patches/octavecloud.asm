; Octave Down Cloud: a diffuse grain wash where a rare grain plays an octave down.
;
; Two grains take turns replaying slices of the last second, each from a
; random point behind the playhead. Each grain plays with the odds that Amount
; sets, so the wash runs from sparse grains to a full bed. Each new grain may
; play at half speed instead, an octave down, with the odds that X sets.
; One octave grain in eight plays at double speed instead, an octave up, as a
; glitch. The wash feeds back through four diffusers, so the grains blur into
; a smooth bed, and an octave grain that feeds back can drop once more, two
; octaves down. The program outputs only the wash. Mix at noon floats it under
; the guitar, and Mix fully wet is the wash alone.
;
; Controls
;   Control 1 (POT0)  Rate   grain length, 400 ms at 7:00 to 50 ms at full,
;                            exponential
;   Control 2 (POT1)  X      the odds that a grain is an octave grain: none,
;                            1 in 8 at noon, 1 in 4 at full. One octave
;                            grain in eight plays up, the rest play down.
;   Control 3 (POT2)  Amount density: the odds that a grain plays, 25 %
;                            to 100 %
;
; The wash reaches 106 ms back, and grains start up to 80 % either side of
; that. Every grain starts one grain length further back than its scattered
; point. A normal grain reads that point the whole time. An octave-down
; grain moves its read point half a sample further back each sample, so it
; reads each sample twice and ends half a grain length further back. An
; octave-up grain moves its read point one sample nearer each sample, so it
; reads two samples per sample and ends at the scattered point. Every
; sample, the program works out where a grain that starts now reads, how its
; read point moves, and whether it plays. A grain copies those three at its
; start. A silent grain's window is multiplied by zero. The window is zero
; at the start and the end of a grain, so a silent grain makes no click.

	equ	LEN_LO		-0.0826		; grain = 2 ^ (16 * (LEN_LO + LEN_SPAN * Rate)) seconds:
	equ	LEN_SPAN	-0.1875		; 400 ms at 7:00 to 50 ms at full, 141 ms at noon
	equ	REACH		0.10604		; how far back the wash reaches, 106 ms
	equ	SCATTER		0.8
	equ	P_LO		0.25		; odds that a grain plays: P_LO + P_SPAN * Amount,
	equ	P_SPAN		0.76		; every grain from Amount 0.99
	equ	ODDS_MAX	0.25
	equ	FEEDBACK	0.5
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.75		; one-pole lowpass at 7 kHz
	equ	WET_GAIN	1.2		; +1.6 dB, matches Julia at noon

	mem	buf		26000		; an octave-down grain reads at most 1.5 * 400 ms + 106 ms * 1.8 back
	mem	ap1		223
	mem	ap2		379
	mem	ap3		557
	mem	ap4		773

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	len		REG3		; grain length, d / 32768
	equ	on		REG4		; 1 if a grain that starts now plays, else 0
	equ	env		REG5
	equ	rnd		REG6		; shift register, stepped every sample
	equ	tmp		REG7
	equ	offa		REG8		; where each grain reads, whole samples
	equ	offb		REG9
	equ	stpa		REG10		; how far each read point moves back per sample
	equ	stpb		REG11
	equ	sum		REG12
	equ	lp		REG13
	equ	fb		REG14		; last wash, before the output gain
	equ	ona		REG15		; 1 while each grain plays, 0 while it is silent
	equ	onb		REG16
	equ	noff		REG17		; where a grain that starts now reads
	equ	nstp		REG18		; how a grain that starts now moves

	skp	RUN,main
	clr
	wrax	pha,0
	wrax	stpa,0
	wrax	stpb,0
	or	0x5a3c96
	wrax	rnd,0
	or	0x7fffff
	wrax	ona,1.0				; the first grains play
	wrax	onb,0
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

	; on is 1 when bits 15 to 9 of rnd fall below the odds that a grain
	; plays, else 0. Those bits are uniform below 2^-7, so the odds are
	; scaled to match.
	ldax	rnd
	and	0x00fe00
	rdax	POT2,-P_SPAN/128
	sof	1.0,-P_LO/128
	and	0x800000
	sof	-1.0,0
	wrax	on,0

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

	; A grain that starts now reads len + reach * (1 + scatter * random) back.
	ldax	rnd
	sof	2*SCATTER*REACH,(1-SCATTER)*REACH
	rdax	len,1.0
	and	0x7fff00
	wrax	noff,0

	; With p = X * ODDS_MAX, a grain that starts now plays an octave up
	; when rnd < p / 8 and an octave down when rnd < p.
	ldax	rnd
	rdax	POT1,-ODDS_MAX/8
	skp	NEG,up
	rdax	POT1,-ODDS_MAX*7/8
	and	0x800000			; -1 for an octave-down grain, else 0
	sof	-0.00390625,0
	sof	0.00390625,0			; 2^-16: half a sample further back each sample
	skp	0,setk
up:	clr
	or	0xffff00			; -2^-15: one sample nearer each sample
setk:	wrax	nstp,0

	; Grain A.
	ldax	pha
	rdax	inc,1.0
	wrax	pha,1.0
	sof	1.0,-0.5
	skp	NEG,runa
	wrax	pha,0
	ldax	noff
	wrax	offa,0
	ldax	nstp
	wrax	stpa,0
	ldax	on
	wrax	ona,0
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
	mulx	ona
	mulx	tmp
	wrax	sum,0

	; Grain B, half a grain later.
	ldax	phb
	rdax	inc,1.0
	wrax	phb,1.0
	sof	1.0,-0.5
	skp	NEG,runb
	wrax	phb,0
	ldax	noff
	wrax	offb,0
	ldax	nstp
	wrax	stpb,0
	ldax	on
	wrax	onb,0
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
	mulx	onb
	mulx	tmp
	rdax	sum,1.0

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
