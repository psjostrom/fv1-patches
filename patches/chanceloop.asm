; Chance Looper: a loop that catches random slices of your playing and
; glitches them on the way out, modelled on the OBNE Parting's Chance knob
; above noon.
;
; A loop of eight slices runs all the time. At each slice, with the odds
; that Amount sets, the loop records what you play now in place of what it
; held, so the loop slowly turns into a mosaic of the last things you played.
; When you stop, random slices fill with silence and the loop empties. At
; Amount zero nothing records and the loop holds still. At each slice the
; playback may also glitch, with the odds that X sets: the slice plays
; backwards, or at half speed an octave down, or at double speed an octave
; up. A glitch only changes what you hear, never the loop, and the slice
; after a glitch always plays plain. Each change
; crossfades over 3 ms, so the cuts are clean. The program outputs only the
; loop. Mix at noon sets it around the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   slice length, 108 ms at 7:00 to 40 ms at full,
;                            exponential. The loop is eight slices, 0.86 s
;                            at 7:00 to 0.32 s at full.
;   Control 2 (POT1)  X      glitch: the odds that a slice glitches, X
;                            squared times 1/2: 1 in 8 at noon, 1 in 2 at
;                            full
;   Control 3 (POT2)  Amount chance: the odds that a slice records, Amount
;                            squared: none at zero, 1 in 4 at noon, every
;                            slice at full
;
; The loop is a delay line whose write takes its own sample from one loop
; length L back, or the input while a slice records. A glitched slice reads
; a second point: backwards from the slice's end, two samples further back
; each sample, or from its start, one sample nearer (x2) or half a sample
; further back (x0.5) each sample. Of the glitches, half play backwards and
; a quarter each play at x0.5 and x2. A slice that does not glitch leaves the
; second read point moving, so the crossfade back from a glitch plays the
; glitch's own tail.

	equ	S_LO		-0.2902		; slice = 2 ^ (16 * (S_LO + S_SPAN * (1 - Rate))) seconds:
	equ	S_SPAN		0.0895		; 108 ms at 7:00 to 40 ms at full, 66 ms at noon
	equ	K_XF		0.01		; 3 ms crossfades
	equ	K_POT		0.0005		; 60 ms knob smoothing

	mem	buf		32000

	equ	one		REG0		; one sample, d / 32768
	equ	rnd		REG1		; shift register, stepped every sample
	equ	S		REG2		; slice length, whole samples
	equ	L		REG3		; loop length, 8 S
	equ	c		REG4		; samples left in the slice
	equ	nrm		REG5		; the loop, L back
	equ	rec		REG6		; 1 while the slice records, else 0
	equ	g		REG7		; rec, smoothed
	equ	gl		REG8		; 1 while the slice glitches, else 0
	equ	gs		REG9		; gl, smoothed
	equ	off		REG10		; the glitch read point, d / 32768
	equ	stp		REG11		; how far it moves back per sample
	equ	tmp		REG12
	equ	potf		REG13		; 1 - Rate, smoothed

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x5a3c96
	wrax	rnd,0

	; The loop: its own sample from L back, or the input while recording.
main:	ldax	L
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	nrm,-1.0
	rdax	ADCL,1.0
	mulx	g
	rdax	nrm,1.0
	wra	buf,0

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
	xor	0x7fffff			; 1 - Rate, so the slices get shorter clockwise
	rdfx	potf,K_POT
	wrax	potf,1.0
	sof	S_SPAN,S_LO
	exp	1.0,0
	and	0x7fff00
	wrax	S,1.0
	rdax	S,1.0
	wrax	L,1.0
	rdax	L,1.0
	wrax	L,1.0
	rdax	L,1.0
	wrax	L,0

	; At each slice: bits 22 to 16 of rnd decide whether it records, bits 15
	; to 9 whether it glitches, and bits 8 and 7 how.
	ldax	c
	rdax	one,-1.0
	wrax	c,1.0
	skp	GEZ,play
	ldax	S
	wrax	c,0
	ldax	POT2
	mulx	POT2
	wrax	tmp,0
	ldax	rnd
	and	0x7f0000
	rdax	tmp,-1.0			; u - a^2
	and	0x800000			; -1 to record, else 0
	sof	-1.0,0
	wrax	rec,0
	ldax	gl
	skp	ZRO,try
	skp	0,plain				; a glitch is followed by a plain slice
try:	ldax	POT1
	mulx	POT1
	wrax	tmp,0
	ldax	rnd
	and	0x00fe00
	rdax	tmp,-0.00390625			; u - r^2 / 2, on a scale of 2^-7
	skp	NEG,glit
plain:	clr
	wrax	gl,0
	skp	0,play
glit:	sof	0,0.999
	wrax	gl,0
	ldax	rnd
	and	0x000180
	skp	ZRO,up
	ldax	rnd
	and	0x000100
	skp	ZRO,half
	clr
	or	0x000200			; backwards, from the slice's end
	wrax	stp,0
	ldax	L
	rdax	S,-1.0
	wrax	off,0
	skp	0,play
half:	or	0x000080			; x0.5
	skp	0,fwd
up:	or	0xffff00			; x2
fwd:	wrax	stp,0
	ldax	L
	wrax	off,0

play:	ldax	rec
	rdfx	g,K_XF
	wrax	g,0
	ldax	gl
	rdfx	gs,K_XF
	wrax	gs,0
	ldax	off
	rdax	stp,1.0
	wrax	off,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	nrm,-1.0
	mulx	gs
	rdax	nrm,1.0				; nrm + gs (glitch - nrm)
	wrax	DACL,0
