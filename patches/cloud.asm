; Grain Cloud: grains fired at random from the last second, each at its own
; speed, modelled on the Walrus Audio Qi's Grain Cloud with its RNDM and x2
; playback.
;
; Two grains take turns, and each new grain draws three things at random.
; Whether it plays at all, with the odds that Amount sets, so the cloud runs
; from sparse accents to a dense swarm. Where it starts, anywhere from just
; behind the playhead to almost a second back, so the cloud scrambles your
; last phrase instead of echoing it. And how it plays, chosen by X:
; forwards (x1), backwards, at half speed an octave down (x0.5), or at double
; speed an octave up (x2), like a tape. Each grain fades in and out over an
; eighth of its length, so it is a clean, defined fragment, not a swell. The cloud also feeds back into the
; buffer through a dark lowpass and two diffusers, so later grains catch
; earlier ones and the swarm builds on itself. The program outputs only the
; cloud. Mix at noon sets it around the guitar, and Mix fully wet is the cloud
; alone, silent between sparse grains.
;
; Controls
;   Control 1 (POT0)  Rate   grain length, 250 ms at 7:00 to 50 ms at full,
;                            exponential
;   Control 2 (POT1)  X      playback: all x1 at zero, each of x1, backwards,
;                            x0.5 and x2 a quarter of the grains at noon (the
;                            Qi's RNDM), all x2 at full (the Qi's x2)
;   Control 3 (POT2)  Amount density: the odds that a grain plays, 1 in 10 to
;                            every grain, 55 % at noon
;
; The shares follow X a: x1 takes (1 - a)^2, backwards and x0.5 take
; 2 a (1 - a) between them, half each, and x2 takes a^2. A grain starts len + a random part of 0.955 - 3 len back, so a
; backwards grain, which reads up to 2 len further back, stays in the buffer,
; and an x2 grain, which reads up to len nearer, never reaches the playhead.
; The two grains share one phase: grain A starts when it wraps and grain B when
; it passes a quarter, so each grain overlaps half of the other.
; Each start draws its choices from the shift register as it stood at the
; previous start, and the start point from the register as it stands now, so
; the speed does not follow the start point.

	equ	LEN_LO		-0.125		; len = 2 ^ (16 * (LEN_LO + LEN_SPAN * Rate)) seconds:
	equ	LEN_SPAN	-0.14594	; 250 ms at 7:00 to 50 ms at full, 112 ms at noon
	equ	P_LO		0.1		; odds that a grain plays: P_LO + P_SPAN * Amount
	equ	P_SPAN		0.9
	equ	FEEDBACK	0.45
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.5		; one-pole lowpass at 3.6 kHz
	equ	WET_GAIN	0.78		; matches Julia with every grain playing

	mem	buf		31900		; the farthest grain reads 0.955 s back
	mem	ap1		223
	mem	ap2		379

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	len		REG2		; grain length, d / 32768
	equ	span		REG3		; the random part of a start point
	equ	q2		REG5		; share of x2, X squared
	equ	rnd		REG6		; shift register, stepped every sample
	equ	nxt		REG7		; the register at the previous start
	equ	who		REG8		; not negative when grain A starts, negative for B
	equ	nstp		REG9		; the new grain's step and gate
	equ	non		REG10
	equ	noff		REG11
	equ	offa		REG12		; where each grain reads, d / 32768
	equ	stpa		REG13		; how far each read moves back per sample
	equ	ona		REG14		; -1 while the grain plays, 0 when it is silent.
						; Every grain is inverted alike.
	equ	offb		REG15
	equ	stpb		REG16
	equ	onb		REG17
	equ	tmp		REG18
	equ	wa		REG19		; the grains' windows
	equ	wb		REG4
	equ	lp		REG20
	equ	fb		REG21		; last cloud, before the output gain

	skp	RUN,main
	or	0x5a3c96
	wrax	rnd,0

	; The input and the diffused cloud go into the buffer. The loop gain stays
	; under FEEDBACK, so the cloud cannot run away.
main:	ldax	fb
	sof	FEEDBACK,0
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
	mulx	POT1
	wrax	q2,0

	; The grain length, the random part of a start, 0.955 - 3 len, and the
	; phase step 0.5 / len = 2 ^ (16 * (-1 - x)).
	ldax	POT0
	sof	LEN_SPAN,LEN_LO
	wrax	tmp,1.0
	exp	1.0,0
	wrax	len,-1.5
	sof	1.0,0.4775
	sof	1.9999,0
	wrax	span,0
	ldax	tmp
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

	; Grain A starts when the phase wraps, grain B when it passes a quarter.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,chkb
	wrax	ph,1.0
	skp	0,start
chkb:	sof	1.0,0.25
	skp	NEG,play
	rdax	inc,-1.0
	skp	GEZ,play
start:	wrax	who,0

	; Bits 22 to 16 decide whether the grain plays. Bits 15 to 9, u, pick the
	; speed, on a scale of 2^-7: x2 when u < a^2, backwards or x0.5 when
	; u < 1 - (1 - a)^2. Of those two, grain A plays backwards and grain B
	; at x0.5.
	ldax	nxt
	and	0x7f0000
	rdax	POT2,-P_SPAN
	sof	1.0,-P_LO
	and	0x800000			; -1 to play, 0 for silence
	wrax	non,0
	ldax	nxt
	and	0x00fe00
	rdax	q2,-0.0078125
	skp	NEG,up
	rdax	POT1,-0.015625
	rdax	q2,0.015625			; u - (2 a - a^2) / 128
	skp	GEZ,norm
	ldax	who
	skp	NEG,half
	clr
	or	0x000200			; backwards: two samples further back each sample
	skp	0,setk
half:	clr
	or	0x000080			; x0.5: half a sample further back each sample
	skp	0,setk
up:	clr
	or	0xffff00			; x2: one sample nearer each sample
	skp	0,setk
norm:	clr
setk:	wrax	nstp,0
	ldax	rnd
	wrax	nxt,1.0
	mulx	span
	rdax	len,1.0
	and	0x7fff00
	wrax	noff,0

	ldax	who
	skp	NEG,setb
	ldax	noff
	wrax	offa,0
	ldax	nstp
	wrax	stpa,0
	ldax	non
	wrax	ona,0
	skp	0,play
setb:	ldax	noff
	wrax	offb,0
	ldax	nstp
	wrax	stpb,0
	ldax	non
	wrax	onb,0

	; Each window is the grain's triangle times 4, clipped at 1 by the
	; accumulator: a trapezoid that fades over an eighth of the grain.
play:	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; grain A's triangle, 1 - |4 phase - 1|
	wrax	wa,-1.0
	sof	1.0,0.999			; grain B's triangle
	sof	1.9999,0
	sof	1.9999,0
	mulx	onb
	wrax	wb,0
	ldax	wa
	sof	1.9999,0
	sof	1.9999,0
	mulx	ona
	wrax	wa,0
	ldax	offb
	rdax	stpb,1.0
	wrax	offb,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	wb
	wrax	tmp,0
	ldax	offa
	rdax	stpa,1.0
	wrax	offa,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	wa
	rdax	tmp,1.0

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	wrax	DACL,0
