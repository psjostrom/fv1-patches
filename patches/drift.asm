; Drift: a grain cloud on worn tape.
;
; Two grains take turns replaying slices of the last quarter second, each
; from a random point 59 ms to 238 ms behind the playhead, as in Haze. Each
; grain plays with the odds that Rate sets, so the cloud runs from sparse to
; dense. The cloud feeds back through two diffusers and a dark lowpass, so
; every pass smears and dulls it like a tape copied again. A slow wow drifts
; its pitch a few cents. Now and then the tape drops out for half a grain,
; and the gap carries into the repeats. The program outputs only the cloud.
; Mix at noon floats it under the guitar, and Mix fully wet is the cloud
; alone.
;
; Controls
;   Control 1 (POT0)  Rate   density: the odds that a grain plays, 25 % to
;                            every grain
;   Control 2 (POT1)  Time   grain length, 40 ms to 600 ms, exponential
;   Control 3 (POT2)  Amount wear: wow up to 8 cents either way, and up to
;                            3 in 10 half grains dropped out
;
; The two grains share one phase: grain A starts when it wraps and grain B
; when it passes a quarter, so their triangle windows always sum to one. A
; grain draws its odds when it starts. A grain that does not play has its
; samples multiplied by 0 until its next start, so it starts and ends at a
; window zero and never clicks.
;
; The wow moves a short delay on the output with a 0.7 Hz sine, read between
; samples. Its positions are in units of 2048 samples (d / 2048), so the
; sub-sample part sits in the low 12 bits. The wow line sits at the top of
; delay memory.

	equ	INC_LO		-0.954		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * (1 - Time))):
	equ	INC_SPAN	0.244		; 40 ms grains to 600 ms grains, 155 ms at noon
	equ	REACH_S		0.1486508846282959	; how far back the grains reach: 149 ms, in seconds
	equ	SCATTER		0.6		; grains start up to 60 % either side of the reach
	equ	P_LO		0.25		; odds that a grain plays: P_LO + P_SPAN * Rate,
	equ	P_SPAN		0.76		; every grain from Rate 0.99
	equ	FEEDBACK	0.5
	equ	DROP_MAX	0.3
	equ	WOW_INC		90		; 0.7 Hz: 0.7 / 32768 * 0.5 * 2^23
	equ	CENTRE		0.0234375	; 48 samples, d / 2048
	equ	SWING_MAX	0.0176		; 36 samples either way: 8 cents at 0.7 Hz
	equ	WOWBASE		0.9921875	; the wow line's address, d / 32768
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.5		; one-pole lowpass at 3.6 kHz
	equ	K_DROP		0.003		; 10 ms dropout fades
	equ	WET_GAIN	1.35		; +1 dB, plus 1.6 dB for grains that partly cancel

	mem	buf		31907		; fills memory below the diffusers and the wow line
	mem	ap1		223
	mem	ap2		379
	mem	wow		255

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	draw		REG2		; 1 or 0, drawn every sample with the odds
	equ	two		REG3		; two samples, d / 32768
	equ	env		REG4
	equ	rnd		REG5		; shift register, stepped every sample
	equ	offa		REG6		; where each grain reads, d / 32768
	equ	offb		REG7
	equ	keep		REG8		; 1, or 0 while the tape drops out
	equ	keeps		REG9		; keep, smoothed
	equ	tmp		REG10
	equ	wa		REG11		; grain A's window. Grain B's is 1 - wa.
	equ	wph		REG12		; wow phase, 0 to 0.5 per cycle
	equ	lfo		REG13
	equ	u		REG14		; wow read position, d / 2048
	equ	tap0		REG15
	equ	diff		REG16
	equ	lp		REG17
	equ	fb		REG18		; last cloud, before the output gain
	equ	ona		REG19		; 1 while grain A plays, 0 when silent
	equ	onb		REG20

	skp	RUN,main
	clr
	wrax	ph,0
	or	0x000200
	wrax	two,0
	or	0x5a3c96
	wrax	rnd,0

	; The input and the diffused cloud go into the buffer. The feedback turns
	; down as the cloud gets loud: FEEDBACK * (1 - 2 * level), never below zero.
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

	ldax	keep
	rdfx	keeps,K_DROP
	wrax	keeps,0

	; Grain A starts when the phase wraps, at reach * (1 + scatter * random),
	; and takes the draw. With odds Amount * DROP_MAX the tape drops out until
	; grain B starts. rmpa reads whole samples and ignores the low 8 bits of
	; ADDR_PTR.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,nowrap
	wrax	ph,0
	ldax	rnd
	sof	2*SCATTER*REACH_S,(1-SCATTER)*REACH_S
	wrax	offa,0
	ldax	draw
	wrax	ona,0
	ldax	rnd
	rdax	POT2,-DROP_MAX
	and	0x800000			; -1 for a dropout
	sof	1.0,0.999
	wrax	keep,0

	; Grain B starts when the phase passes a quarter.
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	rnd
	sof	2*SCATTER*REACH_S,(1-SCATTER)*REACH_S
	wrax	offb,0
	ldax	draw
	wrax	onb,0

nob:	ldax	offb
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
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	ona
	rdax	tmp,-1.0
	mulx	wa
	rdax	tmp,1.0				; B + wa * (A - B)
	mulx	keeps
	wra	wow,0

	; Wow: a sine, t * (1.5 - 0.5 t^2) from a triangle t, times Amount.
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
	mulx	POT2
	sof	2*SWING_MAX,CENTRE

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
