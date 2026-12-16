; Buffer Roll: random catches of what you just played, repeated faster and
; faster like a drum-machine roll.
;
; A clock cuts your playing into slices. At the end of a slice, with the
; odds that Amount sets, a roll starts. The roll first replays the whole slice
; you just played, then the first half of it twice, then the first quarter
; four times, then the first eighth eight times, so the catch stutters
; faster and faster into a buzz. Each stage lasts one slice. How many stages
; a roll runs is random, from one up to the number that X sets, so
; rolls come in different lengths. Each repeat crossfades into the next
; over 2 ms, so the cuts are hard but the sound never drops out, and the
; fastest stages buzz instead of clicking. Between rolls the program is
; silent. It outputs only the rolls. Mix at noon sets them over the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   slice length, 450 ms at 7:00 to 80 ms at full,
;                            exponential
;   Control 2 (POT1)  X      roll depth: one stage only, up to one to four
;                            stages
;   Control 3 (POT2)  Amount the odds that a slice end starts a roll, none
;                            to 9 in 10
;
; While a roll plays, the buffer stops taking the input and rewrites its own
; samples from one buffer length back, so the slice stays in place. The
; buffer switches between the input and its own samples over 2 ms, because
; a repeat's lead can read the point where the last roll ended. A repeat
; reads the slice from its start, which is the slice length plus the time
; since the roll began back, wrapped at the buffer length. The slice
; length is a multiple of eight samples, so the halves fit the slice exactly.
; Two read points take turns. At each repeat start the new read fades in
; over 2 ms while the old one fades out, as old + w (new - old) with
; w = min(1, 512 t), t the time since the start. Each read starts 2 ms
; before the slice start, so the slice's own start plays at full level and
; the old read ends exactly at the end of its repeat. A read's gain is rf
; as it was when the read started, so the last repeat of a roll fades out
; over 2 ms after the roll ends.
; The number of stages comes from a running sum that steps by 0.618 each
; roll and wraps at 1, which spreads the depths evenly without a pattern.

	equ	L_LO		-0.0713		; slice = 2 ^ (16 * (L_LO + L_SPAN * Rate)) seconds:
	equ	L_SPAN		-0.15668	; 450 ms at 7:00 to 80 ms at full, 190 ms at noon
	equ	P_MAX		0.9
	equ	NF		0.9765625	; the buffer, 32000 samples
	equ	F		0.5625		; fades: min(1, 512 t), 2 ms
	equ	X		0.001953125	; the 2 ms lead, 64 samples
	equ	K_RF		0.015		; 2 ms

	mem	buf		32000

	equ	one		REG0		; one sample, d / 32768
	equ	L		REG1		; slice length
	equ	clk		REG2		; samples left in the slice
	equ	rf		REG3		; 0.999 while a roll plays, else 0
	equ	e		REG4		; samples since the roll began, mod the buffer
	equ	c		REG5		; samples left in the repeat
	equ	ls		REG6		; repeat length
	equ	sc		REG7		; time left in the stage
	equ	stg		REG8		; stages left, in eighths
	equ	rnd		REG9		; shift register, stepped every sample
	equ	r		REG10		; the running sum for the depth
	equ	off		REG11		; where the new repeat reads, d / 32768
	equ	tmp		REG12
	equ	dif		REG13
	equ	offo		REG14		; where the old repeat reads
	equ	gn		REG15		; the new read's gain
	equ	go		REG16		; the old read's gain
	equ	rfs		REG17		; rf, smoothed

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x5a3c96
	wrax	rnd,0

	; The buffer takes the input, or keeps its own sample while a roll plays.
main:	rda	buf#,1.0
	rdax	ADCL,-1.0
	mulx	rfs
	rdax	ADCL,1.0
	wra	buf,0
	rdax	rf,1.0
	rdfx	rfs,K_RF
	wrax	rfs,0

	; Step the 23-bit shift register: rnd << 1, with the taps added when bit
	; 22 falls out.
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
	sof	L_SPAN,L_LO
	exp	1.0,0
	and	0x7ff800
	wrax	L,0

	ldax	e
	rdax	one,1.0
	sof	1.0,-NF
	skp	GEZ,ew
	sof	1.0,NF
ew:	wrax	e,0

	; At a slice end, when no roll plays, bits 22 to 16 of rnd decide whether
	; a roll starts.
	ldax	clk
	rdax	one,-1.0
	wrax	clk,1.0
	skp	GEZ,rep
	ldax	L
	wrax	clk,0
	ldax	rf
	skp	ZRO,odds
	skp	0,rep
odds:	ldax	rnd
	and	0x7f0000
	rdax	POT2,-P_MAX
	skp	GEZ,rep
	sof	0,0.999
	wrax	rf,0
	wrax	e,0
	ldax	r
	sof	1.0,-0.3818359375		; + 0.618, mod 1
	and	0x7fffff
	wrax	r,1.0
	mulx	POT1
	sof	0.5,0
	wrax	stg,0
	ldax	L
	wrax	ls,1.0
	wrax	sc,0
	skp	0,nrep

	; At a repeat end the stage loses one repeat length. An empty stage
	; halves the repeat, and the last stage ends the roll.
rep:	ldax	c
	rdax	one,-1.0
	wrax	c,1.0
	skp	GEZ,play
	ldax	sc
	rdax	ls,-1.0
	wrax	sc,1.0
	rdax	one,-1.0
	skp	GEZ,nrep
	ldax	ls
	sof	0.5,0
	wrax	ls,0
	ldax	L
	wrax	sc,0
	ldax	stg
	sof	1.0,-0.125
	wrax	stg,1.0
	skp	GEZ,nrep
	clr
	wrax	rf,0
nrep:	ldax	ls
	wrax	c,0
	ldax	off
	wrax	offo,0
	ldax	gn
	wrax	go,0
	ldax	rf
	wrax	gn,0
	ldax	e
	sof	1.0,-NF
	rdax	L,1.0
	sof	1.0,X
	skp	GEZ,ow
	sof	1.0,NF
ow:	wrax	off,0

	; The crossfade: old + min(1, 512 (ls - c)) (new - old).
play:	ldax	offo
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	go
	wrax	tmp,0
	ldax	off
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	gn
	rdax	tmp,-1.0
	wrax	dif,0
	ldax	ls
	rdax	c,-1.0
	log	1.0,F
	exp	1.0,0
	mulx	dif
	rdax	tmp,1.0
	wrax	DACL,0
