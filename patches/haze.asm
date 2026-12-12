; Haze: a cloud of scattered grains, modelled on the Hologram Microcosm's
; Haze and the Chase Bliss Mood's Slip.
;
; Two grains take turns replaying slices of the last quarter second. Each
; grain starts at a random point around 134 ms behind the playhead, so the
; slices arrive out of order and blur into a wash. Each grain plays with the
; odds that Rate sets, so the cloud runs from sparse to dense. The cloud feeds
; back into the buffer through two allpass diffusers, so each pass smears it
; further. The program outputs only the cloud. Mix at noon floats it under
; the guitar, and Mix fully wet is the cloud alone.
;
; Controls
;   Control 1 (POT0)  Rate   density: the odds that a grain plays, 25 % to
;                            every grain
;   Control 2 (POT1)  Time   grain length, 40 ms to 600 ms, exponential
;   Control 3 (POT2)  Amount scatter: how far each grain's start can stray from
;                            134 ms, up to 90 %
;
; With no Amount every grain starts the same distance back, and the cloud is a
; plain delay with diffused repeats.
;
; A grain draws its odds when it starts. A grain that does not play has its
; window multiplied by 0, so it starts and ends at a window zero and never
; clicks.

	equ	INC_LO		-0.954		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * (1 - Time))):
	equ	INC_SPAN	0.244		; 40 ms grains to 600 ms grains, 155 ms at noon
	equ	REACH_S		0.1342984437942505	; how far back the grains reach: 134 ms, in seconds
	equ	P_LO		0.25		; odds that a grain plays: P_LO + P_SPAN * Rate,
	equ	P_SPAN		0.76		; every grain from Rate 0.99
	equ	SCATTER_MAX	0.9
	equ	FEEDBACK	0.4
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.75		; one-pole lowpass at 7 kHz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.2		; +1 dB, plus 0.6 dB for grains that partly cancel

	mem	buf		8400		; the farthest grain reads 134 ms * 1.9 back
	mem	ap1		223
	mem	ap2		379

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	depthp		REG3
	equ	ona		REG4		; 1 while grain A plays, 0 when silent
	equ	scat		REG5
	equ	reach		REG6		; in ADDR_PTR units, d / 32768
	equ	rnd		REG7		; shift register, stepped every sample
	equ	tmp		REG8
	equ	offa		REG9		; where each grain reads from, whole samples
	equ	offb		REG10
	equ	sum		REG11
	equ	lp		REG12
	equ	fb		REG13		; last cloud, before the output gain
	equ	env		REG14
	equ	fbe		REG15
	equ	onb		REG16
	equ	draw		REG17		; 1 or 0, drawn every sample with the odds

	skp	RUN,main
	clr
	or	0x5a3c96
	wrax	rnd,0
	wrax	pha,0
	wrax	fb,0
	or	0x7fffff
	wrax	ona,1.0
	wrax	onb,0				; the first grains play
	or	0x200000
	wrax	phb,0				; grain B starts half a grain later
	ldax	POT2
	wrax	depthp,0
	or	REACH_S
	wrax	reach,1.0
	and	0x7fff00
	wrax	offa,1.0
	wrax	offb,0				; the first grains read from the reach, not from now

	; Turn the feedback down as the cloud gets loud, so it settles below
	; clipping: FEEDBACK * (1 - 2 * level), never below zero.
main:	ldax	fb
	absa
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	sof	FEEDBACK,0
	wrax	fbe,0

	; The input and the diffused cloud go into the buffer.
	ldax	fb
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	mulx	fbe
	rdax	ADCL,1.0
	wra	buf,0

	; Step the shift register: rnd << 1, with the taps added when the sign bit
	; falls out. A doubling and two masks do the shift.
	ldax	rnd
	and	0x3fffff
	wrax	tmp,1.0
	rdax	tmp,1.0
	wrax	tmp,0
	ldax	rnd
	and	0x400000
	skp	ZRO,nob22
	ldax	tmp
	or	0x800000
	wrax	tmp,0
nob22:	ldax	rnd
	skp	GEZ,nob23
	ldax	tmp
	xor	0xc20001
	wrax	tmp,0
nob23:	ldax	tmp
	wrax	rnd,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,SCATTER_MAX
	wrax	scat,0

	ldax	POT1
	sof	-INC_SPAN,INC_LO+INC_SPAN
	exp	1.0,0
	wrax	inc,0

	; The draw: u, the register's low 16 bits on a scale of 2^-7, against the
	; odds. (P - u) / 128 has its sign bit clear when u <= P, and the OR turns
	; it into 1 for a grain that plays, or one step below 0 for a silent one.
	ldax	rnd
	and	0x00ffff
	sof	-1.0,P_LO/128
	rdax	POT0,P_SPAN/128
	or	0x7fffff
	wrax	draw,0

	; Grain A. A new grain picks reach * (1 + scatter * random) and takes
	; the draw.
	ldax	pha
	rdax	inc,1.0
	wrax	pha,1.0
	sof	1.0,-0.5
	skp	NEG,runa
	wrax	pha,0
	ldax	rnd
	mulx	scat
	mulx	reach
	rdax	reach,1.0
	and	0x7fff00
	wrax	offa,0
	ldax	draw
	wrax	ona,0
runa:	ldax	offa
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
	ldax	rnd
	mulx	scat
	mulx	reach
	rdax	reach,1.0
	and	0x7fff00
	wrax	offb,0
	ldax	draw
	wrax	onb,0
runb:	ldax	offb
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
