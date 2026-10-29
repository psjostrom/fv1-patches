; Tide: a grain cloud that breathes at random between sparse fragments and a
; dense wash.
;
; Two grains take turns replaying slices of the last second, each from a
; random point behind the playhead, as in Drift. A slow random tide sets how
; full the cloud is. At low tide most grains stay silent, and the feedback is
; low, so you hear sparse, separate fragments. At high tide every grain plays
; and the cloud feeds back through two diffusers into a wash. The tide wanders
; on its own, so the texture swells and thins without a pattern. The program
; outputs only the cloud. Mix at noon floats it under the guitar, and Mix
; fully wet is the cloud alone.
;
; Controls
;   Control 1 (POT0)  Rate   how fast the tide moves: its wander smooths
;                            over 2 s at 7:00 down to 80 ms at full
;   Control 2 (POT1)  Time   how far back the cloud reaches, 40 ms to 550 ms,
;                            exponential. Grains start up to 60 % either side.
;   Control 3 (POT2)  Amount how far the tide ebbs: none holds it full, a
;                            dense wash, and full lets it fall to sparse
;                            fragments
;
; Grains last 150 ms. When grain A starts, the tide may pick a new random
; target, with odds that match the smoothing, so a slow tide also changes its
; mind rarely. The target w, from -1 to 1, passes two one-pole filters, and
; the tide is 1 - Amount * (w + 0.5), clipped at 1. At tide t, a grain plays
; with odds 0.15 + 0.85 t, and the feedback is FB_MAX * t. The two grains
; share one phase: grain A starts when it wraps and grain B when it passes a
; quarter, so their triangle windows always sum to one. The level is set at
; full tide, so an ebbing tide sounds quieter as well as sparser.

	equ	GRAIN_INC	853		; 150 ms grains: 0.5 / (0.15 * 32768) * 2^23
	equ	R_LO		-0.999		; smoothing k = 2 ^ (16 * (R_LO + R_SPAN * Rate)) per sample:
	equ	R_SPAN		0.2898		; a 2 s time constant down to 80 ms
	equ	Q_OFF		0.7664		; a new target with odds k * 4915, one 150 ms grain in samples
	equ	REACH_LO	-0.2902		; reach = 2 ^ (16 * (REACH_LO + REACH_SPAN * Time)) seconds:
	equ	REACH_SPAN	0.2363		; 40 ms to 550 ms, 148 ms at noon
	equ	SCATTER		0.6
	equ	FB_MAX		0.7
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz
	equ	WET_GAIN	1.29		; +1 dB at full tide

	mem	buf		31500		; the farthest grain starts 550 ms * 1.6 back
	mem	ap1		223
	mem	ap2		379

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	reach		REG2		; d / 32768
	equ	env		REG3
	equ	rnd		REG4		; shift register, stepped every sample
	equ	offa		REG5		; where each grain reads, whole samples
	equ	offb		REG6
	equ	ona		REG7		; 1 while a grain plays, 0 while it rests
	equ	onb		REG8
	equ	tmp		REG9
	equ	wa		REG10		; grain A's window. Grain B's is 1 - wa.
	equ	lp		REG11
	equ	fb		REG12		; last cloud, before the output gain
	equ	kb		REG13		; tide smoothing
	equ	q		REG14		; odds of a new target per grain
	equ	tgt		REG15
	equ	w1		REG16
	equ	w2		REG17
	equ	tide		REG18
	equ	dens		REG19		; odds that a grain plays

	skp	RUN,main
	clr
	wrax	ph,0
	wrax	fb,0
	or	GRAIN_INC
	wrax	inc,0
	or	0x5a3c96
	wrax	rnd,0

	; The tide: the target through two one-pole filters, then
	; 1 - Amount * (w2 + 0.5). The accumulator clips it at 1.
main:	ldax	POT0
	sof	R_SPAN,R_LO
	wrax	tmp,1.0
	exp	1.0,0
	wrax	kb,0
	ldax	tmp
	sof	1.0,Q_OFF
	exp	1.0,0
	wrax	q,0
	ldax	tgt
	rdax	w1,-1.0
	mulx	kb
	rdax	w1,1.0
	wrax	w1,1.0
	rdax	w2,-1.0
	mulx	kb
	rdax	w2,1.0
	wrax	w2,1.0
	sof	1.0,0.5
	mulx	POT2
	sof	-1.0,0.999
	wrax	tide,1.0
	sof	0.85,0.15
	wrax	dens,0

	; The input and the diffused cloud go into the buffer. The feedback turns
	; down as the cloud gets loud: tide * FB_MAX * (1 - 2 * output level),
	; never below zero.
	ldax	fb
	absa
	sof	WET_GAIN,0
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	tide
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

	ldax	POT1
	sof	REACH_SPAN,REACH_LO
	exp	1.0,0
	wrax	reach,0

	; Grain A starts when the phase wraps. The top bits of rnd pick where it
	; starts, bits 8 to 2 (uniform below 2^-14) whether it plays, and bits 15
	; to 9 (uniform below 2^-7) whether the tide picks a new target.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,nowrap
	wrax	ph,0
	ldax	rnd
	sof	2*SCATTER,-SCATTER
	mulx	reach
	rdax	reach,1.0
	and	0x7fff00
	wrax	offa,0
	ldax	rnd
	and	0x0001fc
	rdax	dens,-1/16384
	and	0x800000
	sof	-1.0,0
	wrax	ona,0
	ldax	rnd
	and	0x00fe00
	rdax	q,-0.0078125
	skp	GEZ,nowrap
	ldax	rnd
	sof	1.9999,-1.0
	wrax	tgt,0

	; Grain B starts when the phase passes a quarter.
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	rnd
	sof	2*SCATTER,-SCATTER
	mulx	reach
	rdax	reach,1.0
	and	0x7fff00
	wrax	offb,0
	ldax	rnd
	and	0x0001fc
	rdax	dens,-1/16384
	and	0x800000
	sof	-1.0,0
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

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
