; Glitch: random stutters that interrupt the dry signal, modelled on the OBNE
; Parting and the Hologram Microcosm's Interrupt.
;
; A slice clock ticks once per slice, and Time sets the slice length. At each
; tick a glitch may fire. A glitch replays the slice that just ended, several
; times in a row, and after the first repeat each repeat may flip to reversed.
; Between glitches the program passes the dry signal through, so Mix fully wet
; is the interrupt effect. Mix below full also adds the Arachnid's analog dry,
; which doubles the steady signal with the FV-1's slightly delayed copy and
; sounds a little phasey.
;
; Controls
;   Control 1 (POT0)  Rate   how often a glitch fires, up to 2 per second
;   Control 2 (POT1)  Time   slice length, 15 ms to 200 ms, exponential
;   Control 3 (POT2)  Amount how wild: up to 8 repeats, and up to 60 % of
;                            repeats reversed
;
; Repeat k replays the slice k slices back, so the read moves back a whole
; slice each repeat. A reversed repeat reads (k - 1) slices plus twice the
; time into the slice. A repeat that would read past 0.55 s ends the glitch.

	equ	SLICE_LO	-0.3787		; slice = 2 ^ (16 * (SLICE_LO + SLICE_SPAN * Time)) seconds:
	equ	SLICE_SPAN	0.2336		; 15 ms to 200 ms, 55 ms at noon
	equ	REV_MAX		0.6		; share of repeats reversed at full Amount
	equ	LIMIT		0.55		; seconds back, as d / 32768 at Fs = 32768
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	mem	buf		32000		; the farthest read is 0.55 s plus one slice

	equ	phase		REG0		; slice clock, 0 to 0.5 per slice
	equ	inc		REG1
	equ	slice		REG2		; slice length, whole samples, d / 32768
	equ	depthp		REG3
	equ	lagp		REG4
	equ	chance		REG5		; odds that a glitch fires at a tick
	equ	revp		REG6		; odds that a repeat is reversed
	equ	rnd		REG7		; shift register, stepped every sample
	equ	tmp		REG8
	equ	count		REG9		; repeats left, in 64ths
	equ	back		REG10		; how far back the current repeat starts
	equ	rev		REG11		; negative while the repeat is reversed
	equ	q		REG12		; samples since the tick
	equ	onesmp		REG13		; one sample in ADDR_PTR units
	equ	xs		REG14
	equ	fade		REG15

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	or	0x5a3c96
	wrax	rnd,0
	wrax	phase,0
	wrax	count,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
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
	wrax	depthp,REV_MAX
	wrax	revp,0

	; The slice length, and the phase step 0.5 / slice = 2 ^ (16 * (-1 - xs)).
	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,SLICE_SPAN
	sof	1.0,SLICE_LO
	wrax	xs,1.0
	exp	1.0,0
	and	0x7fff00
	wrax	slice,0
	ldax	xs
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

	; Rate^2 * 2 glitches per second, as odds per tick: times the slice in seconds.
	ldax	POT0
	mulx	POT0
	mulx	slice
	sof	1.9999,0
	wrax	chance,0

	ldax	q
	rdax	onesmp,1.0
	wrax	q,0
	ldax	phase
	rdax	inc,1.0
	wrax	phase,1.0
	sof	1.0,-0.5
	skp	NEG,play
	wrax	phase,0
	wrax	q,0
	ldax	count
	skp	ZRO,idle

	; A glitch is running: one repeat is done.
	sof	1.0,-0.015625
	wrax	count,1.0
	skp	ZRO,play
	ldax	back
	rdax	slice,1.0
	wrax	back,1.0
	sof	1.0,-LIMIT
	skp	NEG,dir
	clr
	wrax	count,0
	skp	0,play
dir:	ldax	rnd
	and	0x7fffff
	rdax	revp,-1.0			; negative, so reversed, with odds revp
	wrax	rev,0
	skp	0,play

	; No glitch running: fire one with the given odds. Its repeat count is
	; 1 + floor(8 * depth * random), at most 8, in 64ths. The first repeat
	; plays forwards.
idle:	ldax	rnd
	and	0x7fffff
	rdax	chance,-1.0
	skp	GEZ,play
	ldax	rnd
	absa
	mulx	depthp
	sof	0.125,0
	and	0x7e0000
	sof	1.0,0.015625
	wrax	count,0
	ldax	slice
	wrax	back,0
	wrax	rev,0

	; Read the repeat: back, or for a reversed one back - slice + 2q.
play:	ldax	rev
	skp	GEZ,fwd
	ldax	q
	rdax	q,1.0
	rdax	back,1.0
	rdax	slice,-1.0
	skp	0,rd
fwd:	ldax	back
rd:	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	ADCL,-1.0
	wrax	tmp,0

	; Fade each repeat in and out over the first and last 1/16 of the slice:
	; min(1, 32 phase) - 1 + min(1, 32 (0.5 - phase)). Times 32 goes through
	; log2 and back, and EXP clips at 1. The 1 comes off before the second
	; term goes on, because the accumulator would clip the sum of two ones.
	ldax	phase
	log	1.0,0.3125
	exp	1.0,0
	wrax	fade,0
	ldax	phase
	sof	-1.0,0.5
	log	1.0,0.3125
	exp	1.0,0
	sof	1.0,-1.0
	rdax	fade,1.0
	mulx	tmp

	; dry + fade * (repeat - dry) while a glitch runs. With no glitch, count
	; is zero and only the dry is added.
	wrax	tmp,0
	ldax	count
	skp	ZRO,dry
	ldax	tmp
dry:	rdax	ADCL,1.0
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
