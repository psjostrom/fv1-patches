; Pattern: a cut-up of the last second that loops as a rhythm and mutates now
; and then.
;
; One voice plays fragments back to back, in bars of eight steps. Each step
; plays a fragment from a random point 50 ms to 450 ms back, forwards or
; backwards, or stays silent. The random choices repeat every bar, so the
; cut-up locks into a looping rhythm that keeps re-slicing what you play. At
; the start of each bar the pattern may mutate into a new one, with the odds
; that Rate sets. Each fragment fades in and out over a sixteenth of its
; length, and there is no feedback or wash, so the steps stay dry and defined.
; The program outputs only the fragments. Mix at noon sets the pattern over
; the guitar. Mix fully wet is the pattern alone, silent on its rests.
;
; Controls
;   Control 1 (POT0)  Rate   mutation: the odds of a new pattern at each bar,
;                            Rate squared: never, 1 in 4 at noon, every bar
;                            at full
;   Control 2 (POT1)  Time   step length, 50 ms to 244 ms, exponential, in 64
;                            steps so knob noise cannot shift the timing
;   Control 3 (POT2)  Amount density: the share of steps that play, from none
;                            to all, half at noon
;
; Two shift registers run every sample. pat makes the pattern's choices, and
; it restarts from a stored seed at the start of every bar. The phase restarts
; from zero there too, so each step falls on the same sample of the bar and
; draws the same numbers. rnd never restarts, and it decides the mutations and
; picks each new seed. About 3 in 8 steps play backwards. A backwards step
; moves its read point two samples further back each sample, so it plays the
; stretch before its start in reverse at normal speed. The start point, the
; direction and the rest each come from different bits of pat.

	equ	INC_LO		-0.7299		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Time)):
	equ	INC_SPAN	-0.1451		; 50 ms to 244 ms steps (the top 64th is cut off), 112 ms at noon
	equ	NEAR		0.05		; fragments start 50 ms back,
	equ	SPREAD		0.4		; up to 450 ms back
	equ	REV		0.0029296875	; 3/1024 against bits uniform below 2^-7: 3 in 8 backwards
	equ	WET_GAIN	1.2		; +1 dB, plus 0.6 dB for the fades between fragments

	mem	buf		31500		; a backwards step reads up to 450 ms + 2 * 250 ms back

	equ	ph		REG0		; step phase, 0 to 0.5 per step
	equ	inc		REG1
	equ	rnd		REG2		; free shift register
	equ	pat		REG3		; pattern shift register
	equ	seed		REG4
	equ	step		REG5		; steps left in the bar, in eighths
	equ	off		REG6		; read point, d / 32768
	equ	stp		REG7		; how far the read point moves back per sample
	equ	on		REG8		; 1 while the step plays, 0 for a rest
	equ	tmp		REG9

	skp	RUN,main
	clr
	wrax	ph,0
	wrax	stp,0
	wrax	on,0
	wrax	step,0				; the first step starts a bar
	or	0x5a3c96
	wrax	rnd,0
	or	0x2b5c3d
	wrax	seed,0

main:	ldax	ADCL
	wra	buf,0

	; Step both 23-bit shift registers: x << 1, with the taps added when bit
	; 22 falls out. Each stays in [0, 1), so it is also a uniform random number.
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
	ldax	pat
	sof	1.0,-0.5
	skp	NEG,plo
	wrax	pat,1.0
	rdax	pat,1.0
	xor	0x040001
	skp	0,pdone
plo:	ldax	pat
	rdax	pat,1.0
pdone:	wrax	pat,0

	ldax	POT1
	and	0x7e0000
	sof	INC_SPAN,INC_LO
	exp	1.0,0
	wrax	inc,0

	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,play
	wrax	ph,0

	; A new step. After the eighth, a new bar starts clean: the phase from
	; zero, a new seed with odds Rate squared, and pat from the seed.
	ldax	step
	sof	1.0,-0.125
	skp	NEG,bar
	wrax	step,0
	skp	0,draw
bar:	clr
	or	0x700000			; seven steps to go
	wrax	step,0
	wrax	ph,0
	ldax	POT0
	mulx	POT0
	sof	-1.0,0
	rdax	rnd,1.0
	skp	GEZ,same
	ldax	rnd
	wrax	seed,0
same:	ldax	seed
	wrax	pat,0

	; The top bits of pat pick where the step starts.
draw:	ldax	pat
	sof	SPREAD,NEAR
	and	0x7fff00
	wrax	off,0
	; Bits 15 to 9 are uniform below 2^-7. Backwards moves the read point
	; 2^-14, two samples, per sample.
	ldax	pat
	and	0x00fe00
	sof	1.0,-REV
	and	0x800000
	sof	-0.0078125,0
	sof	0.0078125,0
	wrax	stp,0
	; Bits 8 to 2 are uniform below 2^-14.
	ldax	pat
	and	0x0001fc
	rdax	POT2,-1/16384
	and	0x800000
	sof	-1.0,0
	wrax	on,0

play:	ldax	off
	rdax	stp,1.0
	wrax	off,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0

	; The window is a triangle times 8, clipped at 1 by EXP: a flat top with
	; fades over the first and last sixteenth of the step.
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
