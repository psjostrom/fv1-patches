; Splinter: clean fragments of the last second, replayed out of order, some
; of them bent backwards or an octave up or down.
;
; It works like Shards. One voice plays fragments back to back. Each fragment
; starts at a random point 50 ms to 450 ms back. A fragment may stay silent,
; which leaves a gap. A fragment may also be bent, with the odds that X
; sets. Half of the bent fragments play backwards, a quarter play an octave
; up and a quarter an octave down, like the clock jumps in Parting. Each
; fragment fades in and out over a sixteenth of its length, so the cuts are
; clean but still heard. There is no feedback and no diffusion, so the
; fragments stay dry and defined. The program outputs only the fragments. Mix
; at noon scatters them over the guitar. Mix fully wet is the cut-up alone,
; silent in the gaps.
;
; Controls
;   Control 1 (POT0)  Rate   fragment length, 250 ms at 7:00 to 40 ms at
;                            full, exponential
;   Control 2 (POT1)  X      bend: the odds that a fragment is bent, up to
;                            3 in 4
;   Control 3 (POT2)  Amount density: the odds that a fragment plays, from
;                            1 in 4 to every fragment, 5 in 8 at noon
;
; A backwards fragment moves its read point two samples further back each
; sample, so it plays the stretch before its start in reverse at normal speed.
; An octave-up fragment starts one fragment length further back and moves one
; sample nearer each sample, so it reads two samples per sample and ends where
; it would have started. An octave-down fragment moves half a sample further
; back each sample, so it plays each sample twice, and a lowpass at 5 kHz
; smooths the steps. The start point, the gap, the bend and its kind each come
; from different bits of one random number, so the choices do not follow each
; other.

	equ	INC_LO		-0.875		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Rate)):
	equ	INC_SPAN	0.16486		; 250 ms fragments at 7:00 to 40 ms at full, 100 ms at noon
	equ	NEAR		0.05		; fragments start 50 ms back,
	equ	SPREAD		0.4		; up to 450 ms back
	equ	BEND_MAX	0.75
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz
	equ	WET_GAIN	1.2		; +1 dB, plus 0.6 dB for the fades between fragments

	mem	buf		31500		; a backwards fragment reads up to 450 ms + 2 * 250 ms back

	equ	ph		REG0		; fragment phase, 0 to 0.5 per fragment
	equ	inc		REG1
	equ	rnd		REG2		; shift register, stepped every sample
	equ	off		REG3		; read point, d / 32768
	equ	stp		REG4		; how far the read point moves back per sample
	equ	on		REG5		; 1 while the fragment plays, 0 for a gap
	equ	tmp		REG6
	equ	lp		REG7

	; The chip zeroes every register when a program loads, so only the seed
	; needs setting.
	skp	RUN,main
	or	0x5a3c96
	wrax	rnd,0

main:	ldax	ADCL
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

	ldax	POT0
	sof	INC_SPAN,INC_LO
	exp	1.0,0
	wrax	inc,0

	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,play
	wrax	ph,0

	; A new fragment. The top bits pick where it starts.
	ldax	rnd
	sof	SPREAD,NEAR
	and	0x7fff00
	wrax	off,0
	; Bits 8 to 2 are uniform below 2^-14. The fragment plays with odds
	; 1/4 + 3/4 * Amount.
	ldax	POT2
	sof	0.75,0.25
	wrax	tmp,0
	ldax	rnd
	and	0x0001fc
	rdax	tmp,-1/16384
	and	0x800000
	sof	-1.0,0
	wrax	on,0
	; Bits 15 to 9 are uniform below 2^-7, so the odds of a bend are scaled to
	; match. Bit 1 picks backwards or an octave, and bit 0 picks up or down.
	ldax	rnd
	and	0x00fe00
	rdax	POT1,-BEND_MAX/128
	skp	GEZ,flat
	ldax	rnd
	and	0x000002
	skp	ZRO,back
	ldax	rnd
	and	0x000001
	skp	ZRO,down
	; Up: one fragment length further back, 2 ^ (16 * (-1 - INC_LO -
	; INC_SPAN * Rate)), then one sample nearer each sample.
	ldax	POT0
	sof	-INC_SPAN,-1.0-INC_LO
	exp	1.0,0
	rdax	off,1.0
	and	0x7fff00
	wrax	off,0
	or	0xffff00
	skp	0,bent
down:	clr
	or	0x000080			; half a sample further back each sample
	skp	0,bent
back:	clr
	or	0x000200			; two samples further back each sample
	skp	0,bent
flat:	clr
bent:	wrax	stp,0

play:	ldax	off
	rdax	stp,1.0
	wrax	off,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0

	; The window is a triangle times 8, clipped at 1 by EXP: a flat top with
	; fades over the first and last sixteenth of the fragment.
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999
	log	1.0,0.1875
	exp	1.0,0
	mulx	on
	mulx	tmp
	rdfx	lp,K_LP
	wrax	lp,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
