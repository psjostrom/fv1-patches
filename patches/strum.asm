; Strum: the last three notes you played come back as a rhythmic chain of
; their attacks, modelled on the Hologram Microcosm's Strum.
;
; Each new note is recorded, from just before the pick, into the first of
; three slots, and the notes already there move one slot along, so the slots
; hold your last three notes. A clock replays them in turn, newest first, one
; note per tick, each cut clean with 4 ms fades. So you hear your last notes
; re-picked as a fast arpeggio or a slow chain, in the order you played them
; backwards, with no pitch shifting. Each new note takes over the chain at
; the next tick and repeats on every tick for the 200 ms it takes to move
; into its slot, so fast playing stutters each new note. Then the chain
; walks back through the older notes. Every tick turns the chain down by
; the factor that X sets. Amount sets the share of ticks that play, and
; the others stay silent, so the rhythm breaks up. The program outputs only
; the chain. Mix at noon sets it around the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   tick, 200 ms at 7:00 to 60 ms at full,
;                            exponential
;   Control 2 (POT1)  X      how long the chain lasts: each tick at 60 % of
;                            the last up to 100 %, which never fades
;   Control 3 (POT2)  Amount ticks that play, 1 in 2 to all of them
;
; A new note is a pick: the input's treble, above about 6 kHz, rising 4 dB in
; its 7.5 ms level above its 100 ms level, as in Note Stutter. A note is
; caught only when the last one has finished moving the slots along, so
; notes can come every 200 ms. The input reaches the slots through a 15 ms
; delay, which makes up for the detector's lag. A catch fades out the tick
; that plays, over about 2 ms, because its slot starts to change under it.
; Rate sets each tick's length when the tick starts.
;
; Each slot is a 200 ms loop: a delay line whose write takes its own sample
; from 200 ms back. While a note records, each slot writes the sample from
; the end of the slot before it instead, so in 200 ms every slot takes the
; previous slot's note, in step. g0, g1 and g2 hold the count cnt at which each
; slot's note starts, so a tick reads the slot (cnt - start) mod 200 ms back,
; which plays the note from its start.
; The chain picks the next slot with a counter q of 0, 1/4 and 1/2, and slot
; q * 4 starts q * 4 * 6657 samples into the memory. While the slots move,
; the older slots hold part old and part new audio, so q stays at the newest
; slot until the move ends. The rests
; use a running sum that steps by 0.618 each tick and wraps at 1, compared
; with Amount, which spreads the rests evenly without a pattern.

	equ	A_F		0.203125	; slot length, 6656 samples
	equ	P_LO		-0.1455		; tick = 2 ^ (16 * (P_LO + P_SPAN * Rate)) seconds:
	equ	P_SPAN		-0.10822	; 200 ms at 7:00 to 60 ms at full, 110 ms at noon
	equ	D_LO		0.6		; gain per tick: D_LO + D_SPAN * X
	equ	D_SPAN		0.405		; every tick at full gain from X 0.99
	equ	REST_MAX	0.5		; odds of a rest: REST_MAX * (1 - Amount)
	equ	J_LO		0.0415		; 4 dB, in 16ths of an octave
	equ	K_HP		0.7		; the treble: the input minus a one-pole lowpass
	equ	K_LEV		0.004		; 7.5 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_GS		0.02		; 1.5 ms gain smoothing

	mem	slot0		6656
	mem	slot1		6656
	mem	slot2		6656
	mem	pre		492		; 15 ms

	equ	one		REG0		; one sample, d / 32768
	equ	cnt		REG1		; counts samples, wrapping at the slot length
	equ	hpl		REG2
	equ	lev		REG3		; treble level
	equ	slow		REG4		; the level, slower
	equ	tmp		REG5
	equ	gs		REG6		; gate * gain, smoothed
	equ	capf		REG7		; 1 while moving
	equ	g0		REG8		; where each slot's note starts
	equ	g1		REG9
	equ	g2		REG10
	equ	pp		REG11		; the tick, d / 32768
	equ	c		REG12		; samples left in the tick
	equ	q		REG13		; the next slot: 0, 1/4 or 1/2
	equ	gain		REG14		; the chain's gain
	equ	r		REG15		; the running sum for the rests
	equ	gate		REG16		; 1, or 0 for a rest
	equ	bse		REG17
	equ	off		REG18		; where the tick reads, d / 32768
	equ	w		REG19

	skp	RUN,main
	or	0x000100
	wrax	one,0

	; Each slot takes its own sample from 200 ms back, or the one before it
	; while a note records. The first slot takes the delayed input.
main:	rda	slot2#,-1.0
	rda	slot1#,1.0
	mulx	capf
	rda	slot2#,1.0
	wra	slot2,0
	rda	slot1#,-1.0
	rda	slot0#,1.0
	mulx	capf
	rda	slot1#,1.0
	wra	slot1,0
	rda	slot0#,-1.0
	rda	pre#,1.0
	mulx	capf
	rda	slot0#,1.0
	wra	slot0,0
	ldax	ADCL
	wra	pre,0

	ldax	cnt
	rdax	one,1.0
	sof	1.0,-A_F
	skp	GEZ,gw
	sof	1.0,A_F
gw:	wrax	cnt,0

	; Moving the slots ends when cnt comes back to the newest note's start, one
	; slot length after the catch.
	ldax	cnt
	rdax	g0,-1.0
	skp	ZRO,endc
	skp	0,rise
endc:	wrax	capf,0				; ACC is 0

	; The rise: log(7.5 ms treble level) - log(100 ms treble level + one sample).
	; A note is caught when the rise passes 4 dB and the slots are idle.
rise:	ldax	ADCL
	rdfx	hpl,K_HP
	wrax	hpl,-1.0
	rdax	ADCL,1.0
	absa
	rdfx	lev,K_LEV
	wrax	lev,1.0
	rdfx	slow,K_SLOW
	wrax	slow,1.0
	rdax	one,1.0				; a floor of -90 dB
	log	-1.0,0
	wrax	tmp,0
	ldax	lev
	log	1.0,-J_LO
	rdax	tmp,1.0
	rdax	capf,-1.0
	skp	NEG,tick
	ldax	g1
	wrax	g2,0
	ldax	g0
	wrax	g1,0
	ldax	cnt
	wrax	g0,0
	sof	0,0.999
	wrax	capf,0
	wrax	gain,0				; fades the tick that plays

	; At each tick: the gain falls by X, q moves on, and a rest may fall.
	; While the slots move, only the newest slot holds a whole note, so every
	; tick plays it at full gain.
tick:	ldax	c
	rdax	one,-1.0
	wrax	c,1.0
	skp	GEZ,play
	ldax	POT0
	sof	P_SPAN,P_LO
	exp	1.0,0
	wrax	pp,1.0
	wrax	c,0
	ldax	POT1
	sof	D_SPAN,D_LO
	mulx	gain
	wrax	gain,0
	ldax	q
	sof	1.0,-0.5
	skp	GEZ,qw				; ACC is 0 after 1/2
	sof	1.0,0.75
qw:	wrax	q,0
	ldax	capf
	skp	ZRO,rest
	clr
	wrax	q,0
	sof	0,0.999
	wrax	gain,0
rest:	ldax	r
	sof	1.0,-0.3818359375		; + 0.618, mod 1
	and	0x7fffff
	wrax	r,1.0
	rdax	POT2,REST_MAX
	sof	1.0,-REST_MAX
	and	0x800000
	sof	1.0,0.999			; 0.999, or about 0 for a rest
	wrax	gate,0
	ldax	q
	sof	0.8126220703125,0
	wrax	bse,0
	ldax	q
	skp	ZRO,s0
	sof	1.0,-0.25
	skp	ZRO,s1
	ldax	g2
	skp	0,sel
s0:	ldax	g0
	skp	0,sel
s1:	ldax	g1
sel:	sof	-1.0,0
	rdax	cnt,1.0
	skp	GEZ,pos
	sof	1.0,A_F
pos:	rdax	bse,1.0
	wrax	off,0

	; The tick, with 4 ms fades: min(1, 256 c) and min(1, 256 (tick - c)).
play:	ldax	gate
	mulx	gain
	rdfx	gs,K_GS
	wrax	gs,0
	ldax	off
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	c
	log	1.0,0.5
	exp	1.0,0
	wrax	w,0
	ldax	pp
	rdax	c,-1.0
	log	1.0,0.5
	exp	1.0,0
	mulx	w
	mulx	gs
	mulx	tmp
	wrax	DACL,0
