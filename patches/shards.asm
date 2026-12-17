; Shards: clean fragments of the last second, replayed out of order.
;
; One voice plays fragments back to back. Each fragment starts at a random
; point 50 ms to 450 ms back, and some fragments play backwards. Each fragment
; fades in and out over a sixteenth of its length, so the cuts are clean but
; still heard. A fragment may also stay silent, which leaves a gap. There is
; no feedback and no diffusion, so the fragments stay dry and defined. The
; program outputs only the fragments. Mix at noon scatters them over the
; guitar. Mix fully wet is the cut-up alone, silent in the gaps.
;
; Controls
;   Control 1 (POT0)  Rate   fragment length, 250 ms at 7:00 to 40 ms at
;                            full, exponential
;   Control 2 (POT1)  X      the odds that a fragment plays backwards, from
;                            3 in 8 to 3 in 4
;   Control 3 (POT2)  Amount density: the odds that a fragment plays, from
;                            half to every fragment, 3 in 4 at noon
;
; A backwards fragment moves its read point two samples further back each
; sample, so it plays the stretch before its start in reverse at normal speed.
; The start point, the direction and the gap each come from different bits of
; one random number, so the three choices do not follow each other. Bit 1
; plays half the fragments, and bits 8 to 2 play the rest with the odds that
; Amount sets.

	equ	INC_LO		-0.875		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Rate)):
	equ	INC_SPAN	0.16486		; 250 ms fragments at 7:00 to 40 ms at full, 100 ms at noon
	equ	NEAR		0.05		; fragments start 50 ms back,
	equ	SPREAD		0.4		; up to 450 ms back
	equ	REV_HALF	0.375		; backwards: REV_HALF + REV_HALF * X
	equ	WET_GAIN	1.2		; +1 dB, plus 0.6 dB for the fades between fragments

	mem	buf		31500		; a backwards fragment reads up to 450 ms + 2 * 250 ms back

	equ	ph		REG0		; fragment phase, 0 to 0.5 per fragment
	equ	inc		REG1
	equ	rnd		REG2		; shift register, stepped every sample
	equ	off		REG3		; read point, d / 32768
	equ	stp		REG4		; how far the read point moves back per sample
	equ	on		REG5		; 1 while the fragment plays, 0 for a gap
	equ	tmp		REG6

	skp	RUN,main
	clr
	wrax	ph,0
	wrax	stp,0
	wrax	on,0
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
	; Bits 15 to 9 are uniform below 2^-7, so the odds are scaled to match.
	; Backwards moves the read point 2^-14, two samples, per sample.
	ldax	rnd
	and	0x00fe00
	rdax	POT1,-REV_HALF/128
	sof	1.0,-REV_HALF/128
	and	0x800000
	sof	-0.0078125,0
	sof	0.0078125,0
	wrax	stp,0
	; Bit 1 plays half the fragments. Bits 8 to 2 are uniform below 2^-14.
	ldax	rnd
	and	0x000002
	skp	ZRO,odds
	clr
	or	0x7fffff
	skp	0,seton
odds:	ldax	rnd
	and	0x0001fc
	rdax	POT2,-1/16384
	and	0x800000
	sof	-1.0,0
seton:	wrax	on,0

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
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
