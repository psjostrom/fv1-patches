; CD Skip: an echo that sticks like a scratched CD, modelled on the
; Catalinbread Csidman.
;
; The echo plays your playing back two slices later. Time cuts it into
; slices. At the end of each slice the echo may stick, with the odds that
; Rate sets, and replay the slice it just played. While it is stuck, each
; slice end may keep it stuck for one more round, with the same odds, so a
; stuck slice can repeat many times like a CD caught on a scratch. When it
; lets go, it skips forward to the echo again, past what it missed. Each jump
; crossfades over about 3 ms, so the skips are clean. Amount feeds the echo
; back, so the repeats carry the stutters and stick again. The program
; outputs only the echo. Mix at noon sets it after the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   latch: the odds that a slice sticks, or stays
;                            stuck, none to 4 in 5, 2 in 5 at noon
;   Control 2 (POT1)  Time   slice length, 20 ms to 250 ms, exponential. The
;                            echo is two slices.
;   Control 3 (POT2)  Amount repeats: feedback up to 70 %
;
; The echo reads D = 2 slices back. A stuck slice reads one slice further back
; each round, so it replays the same slice. A stuck slice that would read
; more than 900 ms back lets go. Two read points take turns: each jump goes to
; the idle one, and a one-pole crossfade moves the output to it. A knob turn
; moves the echo at the next slice end.

	equ	C_LO		-0.3528		; slice = 2 ^ (16 * (C_LO + C_SPAN * Time)) seconds:
	equ	C_SPAN		0.2278		; 20 ms to 250 ms, 71 ms at noon
	equ	P_MAX		0.8
	equ	FB_MAX		0.7
	equ	OMAX		0.9
	equ	K_XF		0.01		; about 3 ms
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz in the repeats
	equ	WET_GAIN	1.14		; +1.1 dB, Julia's level

	mem	buf		31000

	equ	one		REG0		; one sample, d / 32768
	equ	c		REG1		; samples left in the slice
	equ	cl		REG2		; slice length, whole samples
	equ	cur		REG3		; where the echo reads now, d / 32768
	equ	oa		REG4		; the two read points
	equ	ob		REG5
	equ	tgt		REG6		; 0 when A plays, 1 when B plays
	equ	xf		REG7		; tgt, smoothed
	equ	rnd		REG9		; shift register, stepped every sample
	equ	tmp		REG10
	equ	lp		REG11
	equ	env		REG8		; the output level

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x5a3c96
	wrax	rnd,0

	; The input and the echo's repeats go into the buffer. The feedback turns
	; down as the echo gets loud, so it settles below clipping: Amount *
	; FB_MAX * (1 - 2 * output level), never below zero.
main:	ldax	lp
	absa
	sof	WET_GAIN,0
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	POT2
	mulx	lp
	sof	FB_MAX,0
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
	sof	C_SPAN,C_LO
	exp	1.0,0
	and	0x7fff00
	wrax	cl,0

	; At each slice end, bits 22 to 16 of rnd decide whether the echo sticks
	; or stays stuck. If not, it reads D back. A jump goes to the idle read
	; point.
	ldax	c
	rdax	one,-1.0
	wrax	c,1.0
	skp	GEZ,play
	ldax	cl
	wrax	c,0
	ldax	rnd
	and	0x7f0000
	rdax	POT0,-P_MAX
	skp	NEG,stick
	ldax	cl
	sof	1.9999,0
	wrax	tmp,1.0
	rdax	cur,-1.0
	skp	ZRO,play
	ldax	tmp
	skp	0,jump
stick:	ldax	cur
	rdax	cl,1.0
	wrax	tmp,1.0
	sof	1.0,-OMAX
	skp	NEG,ok
	ldax	cl
	sof	1.9999,0
	skp	0,jump
ok:	ldax	tmp
jump:	wrax	cur,1.0
	wrax	tmp,0
	ldax	tgt
	skp	ZRO,tob
	ldax	tmp
	wrax	oa,0
	wrax	tgt,0
	skp	0,play
tob:	ldax	tmp
	wrax	ob,0
	sof	0,0.999
	wrax	tgt,0

play:	ldax	tgt
	rdfx	xf,K_XF
	wrax	xf,0
	ldax	oa
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	ob
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tmp,-1.0
	mulx	xf
	rdax	tmp,1.0				; A + xf * (B - A)
	rdfx	lp,K_LP
	wrax	lp,WET_GAIN
	wrax	DACL,0
