; Tempo Stutter: each note you catch stutters on the beat you just played.
;
; When a new note starts, the program catches a slice of it from just before
; the pick. The beat is the time between your last two notes. The slice
; repeats on a grid that restarts at each note, and Rate sets the grid step:
; a whole beat, a half, a third or a quarter of a beat. So the repeats land
; on the rhythm you just played, and a new tempo takes over at your next
; note. The slice is as long as the step, up to 1 s, so a step longer than
; 1 s plays the slice and then rests until the next step. Each repeat fades
; in and out over 4 ms, so the cuts are clean. With the odds that X sets, a
; repeat glitches: a third of the glitches play the slice at half speed, an
; octave down, a third play it at double speed, an octave up and half as
; long, and a third drop the repeat out. The repeats fade by the factor that
; Amount sets, and at full Amount they never fade. The program outputs only
; the repeats, and it goes quiet from each note to its first repeat. Mix at
; noon sets the repeats beside the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   grid step: a whole beat, a half, a third or a
;                            quarter of a beat, in four zones, shorter
;                            clockwise
;   Control 2 (POT1)  X      glitch odds per repeat, none to 1 in 2
;   Control 3 (POT2)  Amount repeats: each repeat at 35 % of the last up to
;                            100 %, 68 % at noon
;
; A new note is a pick: the input's treble, above about 6 kHz, rising 4 dB in
; its 7.5 ms level above its 100 ms level. A pick is bright and a ringing
; string loses its treble first, so a note played over ringing strings still
; counts as new. The program compares 0.631 times the 7.5 ms level with the
; 100 ms level plus one sample, which is the same 4 dB test without a log. A
; pick within 150 ms of the last one is the same pick again, a strum or a
; double hit, so the program ignores it.
;
; e counts the time since the pick in units of 2 s, so e saturates at 2 s. A
; pick 150 ms to 1.95 s after the last one sets the beat to e. lb holds
; log(beat) + 0.125, so lb starts at 0 for a 500 ms beat, and e starts
; saturated, so the first pick keeps that beat. The step is the beat over 1,
; 2, 3 or 4, which is 8 x for x = z / 2 + 1 / 8 and the zone z of Rate, so
; step = exp(lb - log(x) - 0.3125). The program multiplies Rate by 0.99994
; before it takes the zone, so noon and each zone edge fall in the longer
; step's zone. gc counts down the step, and when it passes zero it gains a
; step and a repeat starts.
;
; The buffer is the whole delay memory, 2^15 samples. It records the input
; and freezes 32256 samples after the pick, so it holds the note from 512
; samples before the pick for 1 s. While frozen, the buffer rewrites its own
; samples from one buffer length back. The declared buffer is one sample
; short, because asfv1 allows at most 32767, and a read at address 0 before
; the write returns the sample from 2^15 samples back. so counts the samples
; since the slice start, mod the buffer. A repeat at x1 reads so back, from
; the slice start, and stays there. A repeat at x0.5 starts there and moves
; half a sample further back each sample. A repeat at x2 starts there and
; moves one sample nearer each sample. The reads wrap with an AND mask.
;
; c counts down the samples left in the repeat and stops at 0. The window
; is min(1, 256 c) - 2^-8, as exp(log(c) + 8 octaves), so it is exactly 0
; when c is 0. sm follows the repeat's gain rg with a 4 ms smoothing. sm
; starts from 0 at each repeat, which fades the repeat in, and rg drops to 0
; at a pick or a dropout, which fades the repeat out.

	equ	T_MIN		0.075		; 150 ms, in units of 2 s
	equ	T_MAX		0.975		; 1.95 s
	equ	T_F		0.4921875	; the freeze, 32256 samples after the pick
	equ	ODD		0.16666		; each kind of glitch: X / 6
	equ	D_LO		0.35		; gain per repeat: D_LO + D_SPAN * Amount
	equ	D_SPAN		0.658		; every repeat at full gain from Amount 0.99
	equ	R_J		0.631		; 4 dB down
	equ	K_HP		0.7		; the treble: the input minus a one-pole lowpass
	equ	K_LEV		0.004		; 7.5 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_LIVE		0.008		; 4 ms

	mem	buf		32767

	equ	one		REG0		; one sample, d / 32768
	equ	rnd		REG1		; shift register, stepped every sample
	equ	e		REG2		; time since the pick, in units of 2 s
	equ	so		REG3		; samples since the slice start, d / 32768
	equ	fz		REG4		; -1 while frozen, else 0
	equ	hpl		REG5
	equ	lev		REG6
	equ	slow		REG7
	equ	lb		REG8		; log(beat) + 0.125
	equ	step		REG9		; the grid step, in units of 2 s
	equ	gc		REG10		; time left in the step
	equ	sl		REG11		; the slice length, d / 32768
	equ	c		REG12		; samples left in the repeat
	equ	g		REG13		; the next repeat's gain
	equ	rg		REG14		; the repeat's gain, or 0
	equ	sm		REG15		; rg, smoothed
	equ	off		REG16		; where the repeat reads, d / 32768
	equ	stp		REG17		; how far the read moves back per sample
	equ	tmp		REG18

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x5a3c96
	wrax	rnd,0
	or	0x7fff00
	wrax	e,0

	; The buffer takes the input, or keeps its own sample while frozen.
main:	ldax	ADCL
	rda	buf,-1.0
	mulx	fz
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

	; The buffer freezes when e passes T_F.
	ldax	e
	rdax	one,0.5
	wrax	e,1.0
	sof	-1.0,T_F
	and	0x800000
	wrax	fz,0
	ldax	so
	rdax	one,1.0
	and	0x7fffff
	wrax	so,0

	; The pick: 0.631 x the 7.5 ms treble level above the 100 ms level plus
	; one sample.
	ldax	ADCL
	rdfx	hpl,K_HP
	wrax	hpl,-1.0
	rdax	ADCL,1.0
	absa
	rdfx	lev,K_LEV
	wrax	lev,1.0
	rdfx	slow,K_SLOW
	wrax	slow,-1.0
	rdax	one,-1.0
	rdax	lev,R_J
	skp	NEG,notrig

	; A pick 150 ms to 1.95 s after the last one sets the beat.
	ldax	e
	sof	1.0,-T_MIN
	skp	NEG,notrig
	sof	1.0,T_MIN-T_MAX
	skp	GEZ,keep
	ldax	e
	log	1.0,0.125
	wrax	lb,0
keep:	clr
	wrax	e,0
	or	0x020000			; PRE
	wrax	so,0

	; The step is the beat over 1, 2, 3 or 4. The slice is the step, at most
	; 1 s, where 2 x step saturates.
	rdax	POT0,0.99993896484375		; ACC is 0
	and	0x600000
	sof	0.5,0.125
	log	-1.0,-0.3125
	rdax	lb,1.0
	exp	1.0,0
	wrax	step,1.0
	wrax	gc,-2.0
	sof	-1.0,0
	and	0x7fff00
	wrax	sl,0
	sof	0,0.999
	wrax	g,0
	wrax	rg,0

notrig:	ldax	c
	rdax	one,-1.0
	skp	NEG,grid
	wrax	c,0

	; At each step a repeat starts at the gain g, and g drops by the factor
	; that Amount sets. With the odds that X sets, the repeat glitches:
	; rnd below X / 6 drops it out, below X / 3 plays it at x0.5, and
	; below X / 2 plays it at x2.
grid:	ldax	gc
	rdax	one,-0.5
	wrax	gc,1.0
	skp	GEZ,play
	rdax	step,1.0
	wrax	gc,0
	wrax	sm,0
	ldax	g
	wrax	rg,0
	ldax	POT2
	sof	D_SPAN,D_LO
	mulx	g
	wrax	g,0
	ldax	sl
	wrax	c,0
	ldax	so
	wrax	off,0
	wrax	stp,0
	ldax	rnd
	rdax	POT1,-ODD
	skp	NEG,drop
	rdax	POT1,-ODD
	skp	NEG,half
	rdax	POT1,-ODD
	skp	GEZ,play
	ldax	sl				; x2, half as long
	sof	0.5,0
	wrax	c,0
	or	0xffff00			; one sample nearer each sample
	wrax	stp,0
	skp	0,play
drop:	clr
	wrax	rg,0
half:	clr
	or	0x000080			; half a sample further back each sample
	wrax	stp,0

play:	ldax	rg
	rdfx	sm,K_LIVE
	wrax	sm,0
	ldax	off
	rdax	stp,1.0
	and	0x7fffff
	wrax	off,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	c
	log	1.0,0.5
	exp	1.0,0
	sof	1.0,-0.00390625
	mulx	sm
	mulx	tmp
	wrax	DACL,0
