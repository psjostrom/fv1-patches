; Brake: random tape stops. Every so often the sound winds down like a tape
; machine losing power, then snaps back to the live signal.
;
; Time cuts the playing into slots of equal length. At the start of each slot
; a brake may begin, with the odds that Rate sets. During a brake a tape head
; reads the recent past and slows down steadily across the slot, so the pitch
; falls. Amount sets how slow the tape gets by the end of the slot, from no
; change to a full stop. The level falls with the speed, as a real tape head's
; does, so a full stop ends in silence. At the end of the slot the live signal
; comes back in a 16 ms crossfade. A brake never follows a brake. Between
; brakes the guitar passes straight through. The program outputs only this
; signal. Mix fully wet brakes the whole guitar. Mix at noon keeps the dry
; guitar going while a copy winds down under it.
;
; Controls
;   Control 1 (POT0)  Rate   the odds that a slot brakes, Rate squared, up to
;                            1 in 2
;   Control 2 (POT1)  Time   slot length, 100 ms to 1 s, exponential
;   Control 3 (POT2)  Amount how slow the tape gets: the speed at the end of a
;                            brake is 1 - Amount, so noon ends an octave down
;                            and full Amount ends in a stop
;
; The head starts on the live signal, so the brake starts without a seam. At
; speed v it moves v samples a sample, so it falls 1 - v samples further
; behind each sample. Its position has a sub-sample part, so the head reads
; the two samples around it and blends them. RMPA ignores the low 8 bits of
; ADDR_PTR, and fifteen exact doublings scale those bits up to a fraction.

	equ	INC_LO		-0.7924		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Time)):
	equ	INC_SPAN	-0.2076		; 100 ms to 1 s slots, 316 ms at noon
	equ	ODDS_MAX	0.5
	equ	FADE		2/1024		; the live signal comes back over 512 samples, 16 ms
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level by ear

	mem	buf		17000		; a full stop trails 1 s / 2, plus the crossfade

	equ	ph		REG0		; slot phase, 0 to 0.5 per slot
	equ	inc		REG1
	equ	rnd		REG2		; shift register, stepped every sample
	equ	on		REG3		; 0.999 while a brake runs, 0 otherwise
	equ	s		REG4		; how far the brake has got, 0 to 1
	equ	d		REG5		; how far the head trails, d / 32768
	equ	v		REG6		; tape speed
	equ	bs		REG7		; the brake's share of the output
	equ	tmp		REG8
	equ	fr		REG9		; minus the sub-sample part of d, 0 to -1
	equ	one		REG10		; one sample, 1 / 32768

	; The chip zeroes every register when a program loads, so only the
	; constant and the seed need setting.
	skp	RUN,main
	or	0x000100
	wrax	one,0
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

	ldax	POT1
	sof	INC_SPAN,INC_LO
	exp	1.0,0
	wrax	inc,0

	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,brake
	wrax	ph,0

	; A new slot. A brake never follows a brake, so each brake has faded out
	; before the next one starts from the live signal.
	ldax	on
	skp	ZRO,pick
	clr
	wrax	on,0
	skp	0,brake
	; Bits 15 to 9 are uniform below 2^-7, so the odds are scaled to match.
pick:	ldax	POT0
	mulx	POT0
	wrax	tmp,0
	ldax	rnd
	and	0x00fe00
	rdax	tmp,-ODDS_MAX/128
	skp	GEZ,brake
	sof	0,0.999
	wrax	on,0
	wrax	s,0
	wrax	d,0

	; s follows the slot from 0 to 1 while the brake runs, and holds after,
	; so the tape keeps its last speed while the live signal fades back in.
brake:	ldax	on
	skp	ZRO,coast
	ldax	ph
	sof	1.9999,0
	wrax	s,0
coast:	ldax	s
	mulx	POT2
	wrax	tmp,-1.0			; tmp = 1 - v
	sof	1.0,0.999
	wrax	v,0

	; The brake takes the whole output at once and gives it back over 16 ms.
	ldax	on
	skp	ZRO,fall
	skp	0,faded
fall:	ldax	bs
	sof	1.0,-FADE
	skp	GEZ,faded
	clr
faded:	wrax	bs,1.0

	; Once the brake has faded out, the head stays put until the next one.
	skp	ZRO,read
	ldax	tmp
	mulx	one
	rdax	d,1.0
	wrax	d,0

	; Read between the two samples around d.
read:	ldax	d
	wrax	ADDR_PTR,1.0
	and	0x0000ff
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0				; x -32768
	wrax	fr,0
	rmpa	1.0
	wrax	tmp,0				; the sample at d
	ldax	d
	rdax	one,1.0
	wrax	ADDR_PTR,0
	rmpa	-1.0				; minus the sample one further back
	rdax	tmp,1.0
	mulx	fr
	rdax	tmp,1.0
	mulx	v				; quieter as the tape slows

	; live + bs * (brake - live)
	rdax	ADCL,-1.0
	mulx	bs
	rdax	ADCL,1.0
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
