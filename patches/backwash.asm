; Backwash: a grain cloud where every grain plays backwards.
;
; Two grains take turns replaying slices of the last second, each from a
; random point behind the playhead. Every grain plays its slice backwards with
; a long fade in and out, so notes swell in reversed and blur into each other.
; Each grain plays with the odds that Amount sets, so the cloud runs from
; sparse swells to a full cloud. X feeds the cloud back through two diffusers,
; so the reversed swells smear into a wash. A slow wow drifts the pitch a few
; cents, like tape. The program outputs only the cloud. Mix at noon floats it
; under the guitar, and Mix fully wet is the cloud alone.
;
; Controls
;   Control 1 (POT0)  Rate   grain length, 300 ms at 7:00 to 72 ms at full,
;                            exponential
;   Control 2 (POT1)  X      wash: feedback up to 90 %
;   Control 3 (POT2)  Amount density: the odds that a grain plays, 50 %
;                            to 100 %, 75 % at noon
;
; The cloud reaches 86 ms back, and grains start up to 40 % either side of
; that. A grain starts at its scattered point and moves two samples further
; back each sample, which plays the stretch before that point in reverse at
; normal speed. The two grains share one phase: grain A starts when it wraps
; and grain B when it passes a quarter, so their triangle windows always sum
; to one. A grain decides at its start whether it plays, and a silent grain
; reads as zero. Its window is zero at its start and its end, so a silent
; grain makes no click. The wow moves a short delay on the output with a
; 0.7 Hz sine, read between samples. Its positions are in units of 2048 samples (d / 2048), so
; the sub-sample part sits in the low 12 bits. The wow line sits at the top
; of delay memory.

	equ	INC_LO		-0.8906		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Rate)):
	equ	INC_SPAN	0.12854		; 300 ms grains at 7:00 to 72 ms grains at full, 147 ms at noon
	equ	REACH		0.08641		; how far back the cloud reaches, 86 ms
	equ	SCATTER		0.4
	equ	P_LO		0.5		; odds that a grain plays: P_LO + P_SPAN * Amount,
	equ	P_SPAN		0.51		; every grain from Amount 0.99
	equ	FB_MAX		0.9
	equ	WOW_INC		90		; 0.7 Hz: 0.7 / 32768 * 0.5 * 2^23
	equ	CENTRE		0.0234375	; 48 samples, d / 2048
	equ	SWING		0.0088		; 18 samples either way: 4 cents at 0.7 Hz
	equ	WOWBASE		0.9921875	; the wow line's address, d / 32768
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz
	equ	WET_GAIN	1.35

	mem	buf		31907		; a grain reads up to 121 ms + 2 * 300 ms back
	mem	ap1		223
	mem	ap2		379
	mem	wow		255

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	on		REG2		; 1 if a grain that starts now plays, else 0
	equ	two		REG3		; two samples, d / 32768
	equ	env		REG4
	equ	rnd		REG5		; shift register, stepped every sample
	equ	offa		REG6		; where each grain reads, d / 32768
	equ	offb		REG7
	equ	ona		REG8		; 1 while each grain plays, 0 while it is silent
	equ	onb		REG9
	equ	tmp		REG10
	equ	wa		REG11		; grain A's window. Grain B's is 1 - wa.
	equ	wph		REG12		; wow phase, 0 to 0.5 per cycle
	equ	lfo		REG13
	equ	u		REG14		; wow read position, d / 2048
	equ	tap0		REG15
	equ	diff		REG16
	equ	lp		REG17
	equ	fb		REG18		; last cloud, before the output gain

	skp	RUN,main
	clr
	wrax	ph,0
	or	0x000200
	wrax	two,0
	or	0x5a3c96
	wrax	rnd,0

	; The input and the diffused cloud go into the buffer. The feedback turns
	; down as the cloud gets loud: X * FB_MAX * (1 - 2 * output level),
	; never below zero.
main:	ldax	fb
	absa
	sof	WET_GAIN,0
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	POT1
	sof	FB_MAX,0
	mulx	fb
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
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

	ldax	POT0
	sof	INC_SPAN,INC_LO
	exp	1.0,0
	wrax	inc,0

	; Grain A starts when the phase wraps, at reach * (1 + scatter * random),
	; and takes its gate from on.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,nowrap
	wrax	ph,0
	ldax	rnd
	sof	2*SCATTER*REACH,(1-SCATTER)*REACH
	and	0x7fff00
	wrax	offa,0
	ldax	on
	wrax	ona,0

	; Grain B starts when the phase passes a quarter.
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	rnd
	sof	2*SCATTER*REACH,(1-SCATTER)*REACH
	and	0x7fff00
	wrax	offb,0
	ldax	on
	wrax	onb,0

nob:	ldax	offb
	rdax	two,1.0
	wrax	offb,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	onb
	wrax	tmp,0
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	wrax	wa,0
	ldax	offa
	rdax	two,1.0
	wrax	offa,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	ona
	rdax	tmp,-1.0
	mulx	wa
	rdax	tmp,1.0				; B + wa * (A - B)
	wra	wow,0

	; Wow: a sine, t * (1.5 - 0.5 t^2) from a triangle t.
	or	WOW_INC
	rdax	wph,1.0
	and	0x3fffff
	wrax	wph,1.0
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	wrax	lfo,1.0
	mulx	lfo
	sof	-0.25,0.75
	mulx	lfo
	sof	2*SWING,CENTRE

	; Read the wow line between two samples.
	wrax	u,0.0625
	sof	1.0,WOWBASE
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	0.0625,WOWBASE
	rdax	two,0.5
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x000fff			; sub-sample part, times 2^-11
	log	1.0,0.6875			; times 2^11
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
