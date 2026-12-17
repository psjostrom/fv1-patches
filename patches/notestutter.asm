; Note Stutter: each note you catch stutters, its first slice repeating in a
; rhythm, with random errors, modelled on the Glitch side of the Chase Bliss
; Onward and its Error knob.
;
; When a new note starts, the program records its first slice, from just
; before the pick, into a loop. Then the slice repeats back to back, each
; repeat cut clean with 4 ms fades, so the note stutters in a rhythm that the
; slice length sets. Each repeat after the first may suffer an error, with the
; odds that X sets: half of the errors play the slice backwards, a
; quarter play its first half at half speed, an octave down, and a quarter
; drop the repeat out, which leaves a gap. The repeats fade by the factor that
; Amount sets, and at full Amount they never fade. A new note is caught once
; the stutter has played two repeats, so a fast phrase stutters its notes now
; and then, and a pause lets the next note in at once. The program outputs
; only the stutter, which goes quiet while a new slice is recorded. Mix at
; noon sets the stutter beside the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   slice length, 400 ms at 7:00 to 40 ms at full,
;                            exponential
;   Control 2 (POT1)  X      error odds per repeat, none to 6 in 10
;   Control 3 (POT2)  Amount repeats: each repeat at 35 % of the last up to
;                            100 %, 68 % at noon
;
; A new note is a pick: the input's treble, above about 6 kHz, rising 4 dB
; in its 7.5 ms level above its 100 ms level. A pick is bright and a ringing
; string loses its treble first, so a note played over ringing strings still
; stands out, where the whole level often rises only 1 or 2 dB. After a catch
; the detector waits through the recording and two repeats, longer than the
; rise of one pick lasts, so one pick fires once. The slice is recorded from a copy of the input
; delayed 15 ms, which makes up for the detector's lag. The loop is a delay
; line whose write takes its own sample from S back, so a recorded slice
; repeats exactly. A repeat at x1 reads S back. A backwards repeat starts one
; or two samples back and moves two samples further back each sample. A repeat at
; x0.5 starts at the write and moves half a sample back each sample. Every
; repeat starts where the slice starts, so the loop's seam always falls inside
; a fade. The line holds two slices, because a backwards read reaches 2 S back.

	equ	S_LO		-0.08203	; S = 2 ^ (16 * (S_LO + S_SPAN * Rate)) seconds:
	equ	S_SPAN		-0.20844	; 400 ms at 7:00 to 40 ms at full, 126 ms at noon
	equ	D_LO		0.35		; gain per repeat: D_LO + D_SPAN * Amount
	equ	D_SPAN		0.658		; every repeat at full gain from Amount 0.99
	equ	ERR_MAX		0.6
	equ	J_LO		0.0415		; 4 dB, in 16ths of an octave
	equ	K_HP		0.7		; the treble: the input minus a one-pole lowpass
	equ	K_LEV		0.004		; 7.5 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_LIVE		0.008		; 4 ms
	equ	N_WAIT		-0.001953125	; two repeat starts, in units of 2^-10

	mem	loop		28000		; two slices of up to 13193 samples, and room to fade out
	mem	pre		492		; 15 ms

	equ	one		REG0		; one sample, d / 32768
	equ	lev		REG1		; input level
	equ	slow		REG2		; the level, slower
	equ	wait		REG5		; minus the repeats until a note can be caught
	equ	hpl		REG3
	equ	cap		REG6		; samples left to record, negative when idle
	equ	capf		REG7		; 1 while recording
	equ	sl		REG8		; S, held while the slice repeats
	equ	c		REG9		; samples left in the repeat
	equ	g		REG10		; the repeat's gain
	equ	rg		REG11		; g, or 0 for a dropout
	equ	off		REG12		; where the repeat reads, d / 32768
	equ	stp		REG13		; how far the read moves back per sample
	equ	rnd		REG14		; shift register, stepped every sample
	equ	live		REG15		; 0 while recording, smoothed
	equ	w		REG16
	equ	tmp		REG17

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x5a3c96
	wrax	rnd,0

	; The loop: its own sample from S back, or the delayed input while
	; recording.
main:	ldax	sl
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,-1.0
	rda	pre#,1.0
	mulx	capf
	rdax	tmp,1.0
	wra	loop,0
	ldax	ADCL
	wra	pre,0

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

	; The rise: log(7.5 ms treble level) - log(100 ms treble level + one sample).
	; A note is caught when the rise passes 4 dB and wait has counted up to
	; zero. The first repeat starts when recording ends, and wait counts the
	; starts after it, so a catch waits for two whole repeats. The repeats
	; stop counting while a note records.
	ldax	ADCL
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
	skp	NEG,notrig
	ldax	wait
	skp	NEG,notrig
	sof	0,N_WAIT
	wrax	wait,0
	ldax	POT0
	sof	S_SPAN,S_LO
	exp	1.0,0
	and	0x7fff00
	wrax	sl,1.0
	wrax	cap,0

	; Recording counts down. When it ends, the first repeat starts at x1.
notrig:	ldax	cap
	skp	NEG,idle
	rdax	one,-1.0
	wrax	cap,1.0
	skp	GEZ,rec
	ldax	sl
	wrax	c,1.0
	wrax	off,0
	wrax	stp,0
	sof	0,0.999
	wrax	g,1.0
	wrax	rg,0
idle:	clr
	wrax	capf,0
	skp	0,cnt
rec:	sof	0,0.999
	wrax	capf,0
	skp	0,play

	; Each repeat after the first starts with the gain cut by Amount and, with
	; the odds that X sets, an error. Bits 22 to 16 decide the error and
	; bits 9 and 8 its kind: 0 drops the repeat out, 1 plays it at x0.5, and
	; 2 and 3 play it backwards.
cnt:	ldax	c
	rdax	one,-1.0
	wrax	c,1.0
	skp	GEZ,play
	rdax	sl,1.0
	wrax	c,0
	ldax	wait
	sof	1.0,0.0009765625
	wrax	wait,0
	ldax	POT2
	sof	D_SPAN,D_LO
	mulx	g
	wrax	g,1.0
	wrax	rg,0
	ldax	sl
	wrax	off,0
	wrax	stp,0
	ldax	rnd
	and	0x7f0000
	rdax	POT1,-ERR_MAX
	skp	GEZ,play
	ldax	rnd
	and	0x000300
	skp	ZRO,drop
	rdax	one,-1.0
	skp	ZRO,half
	wrax	off,0				; backwards, from one or two samples back
	or	0x000200
	wrax	stp,0
	skp	0,play
drop:	wrax	rg,0				; ACC is 0
	skp	0,play
half:	wrax	off,0				; ACC is 0
	or	0x000080
	wrax	stp,0

	; The repeat, with 4 ms fades at both ends: min(1, 256 c) and
	; min(1, 256 (S - c)), each as exp(log(x) + 8 octaves). The output fades
	; out over 4 ms while a new slice records.
play:	ldax	capf
	sof	-1.0,0.999
	rdfx	live,K_LIVE
	wrax	live,0
	ldax	off
	rdax	stp,1.0
	wrax	off,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	c
	log	1.0,0.5
	exp	1.0,0
	wrax	w,0
	ldax	sl
	rdax	c,-1.0
	log	1.0,0.5
	exp	1.0,0
	mulx	w
	mulx	rg
	mulx	tmp
	mulx	live
	wrax	DACL,0
