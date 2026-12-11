; Freeze Shards: your last note, frozen and replayed as random fragments.
;
; Each new note is recorded for 0.6 s, and then the recording freezes. The
; frozen note plays back as fragments, back to back, each from a random
; point in the note, so the note sustains as a stuttering, shifting texture
; instead of a smooth pad. Each fragment plays with the odds that Rate sets,
; so the freeze runs from sparse flickers to a constant stream. Amount picks
; how each fragment plays: forwards, backwards, at half speed an octave
; down, or at double speed an octave up, like the Qi's Grain Cloud on a
; frozen note. Each fragment fades in and out over an eighth of its
; length, so the cuts are clean. The freeze lasts until your next note,
; which mutes it within 10 ms and records again, so the freeze sounds when
; you leave space and always holds the last note you played. The program
; outputs only the freeze. Mix at noon sets it around the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   density: the odds that a fragment plays, 1 in 10
;                            to every fragment
;   Control 2 (POT1)  Time   fragment length, 30 ms to 120 ms, exponential
;   Control 3 (POT2)  Amount playback: all x1 at zero, half x1 and a quarter
;                            each backwards and x2 at noon, half x0.5 and
;                            a quarter each backwards and x2 at full
;
; A new note is a pick: the input's treble, above about 6 kHz, rising 4 dB in
; its 7.5 ms level above its 100 ms level, as in Note Stutter. The buffer is
; 0.6 s long. It freezes 0.6 s less 15 ms after the pick, so it holds the
; note from 15 ms before the pick. While frozen, the buffer rewrites its own
; samples from one buffer length back. e counts the samples since the
; pick, so a fragment that starts p into the note reads (e - T_F - p) mod
; the buffer back, wrapped into len to 0.61 s + len so that the read never
; passes the write point or the end of the memory. A fragment starts len +
; a random part of 0.61 s - 3 len into the note, so a backwards fragment,
; which reads up to len before its start, and an x2 fragment, which reads up
; to 2 len after it, stay inside the note. For the first 0.4 s of a freeze,
; a read more than 0.61 s back can reach the audio from before the note.

	equ	LEN_LO		-0.3162		; len = 2 ^ (16 * (LEN_LO + LEN_SPAN * Time)) seconds:
	equ	LEN_SPAN	0.125		; 30 ms to 120 ms, 60 ms at noon
	equ	P_LO		0.1		; odds that a fragment plays: P_LO + P_SPAN * Rate
	equ	P_SPAN		0.9
	equ	NF		0.6103515625	; the buffer, 20000 samples
	equ	T_F		0.595703125	; the freeze, 19520 samples after the pick
	equ	T_W		0.0146484375	; NF - T_F
	equ	J_LO		0.0415		; 4 dB, in 16ths of an octave
	equ	K_HP		0.7		; the treble: the input minus a one-pole lowpass
	equ	K_LEV		0.004		; 7.5 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_PG		0.003		; the freeze's fade, 10 ms

	mem	buf		20000

	equ	one		REG0		; one sample, d / 32768
	equ	rnd		REG1		; shift register, stepped every sample
	equ	nxt		REG2		; the register at the previous start
	equ	e		REG3		; samples since the pick, mod the buffer
	equ	fz		REG4		; 0.999 while frozen, else 0
	equ	pg		REG5		; fz, smoothed
	equ	hpl		REG7
	equ	lev		REG8
	equ	slow		REG9
	equ	tmp		REG10
	equ	len		REG12		; fragment length, d / 32768
	equ	span		REG13
	equ	inc		REG14
	equ	ph		REG15		; fragment phase, 0 to 0.5 per fragment
	equ	off		REG16		; where the fragment reads, d / 32768
	equ	stp		REG17		; how far the read moves back per sample
	equ	on		REG18		; -1 while the fragment plays, 0 when silent

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x5a3c96
	wrax	rnd,0

	; The buffer takes the input, or keeps its own sample while frozen.
main:	rda	buf#,1.0
	rdax	ADCL,-1.0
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

	ldax	e
	rdax	one,1.0
	sof	1.0,-NF
	skp	GEZ,ew
	sof	1.0,NF
ew:	wrax	e,0

	; The rise: log(7.5 ms treble level) - log(100 ms treble level + one
	; sample). A pick ends the freeze and records again.
	ldax	ADCL
	rdfx	hpl,K_HP
	wrax	hpl,-1.0
	rdax	ADCL,1.0
	absa
	rdfx	lev,K_LEV
	wrax	lev,1.0
	rdfx	slow,K_SLOW
	wrax	slow,1.0
	rdax	one,1.0
	log	-1.0,0
	wrax	tmp,0
	ldax	lev
	log	1.0,-J_LO
	rdax	tmp,1.0
	; A pick in the first 50 ms of a recording is the same pick again.
	skp	NEG,frz
	ldax	e
	sof	1.0,-0.05
	skp	GEZ,catch
	ldax	fz
	skp	ZRO,frz
catch:	clr
	wrax	fz,0
	wrax	e,0

	; When e reaches T_F, the buffer freezes until the next pick.
frz:	ldax	e
	sof	1.0,-T_F
	skp	NEG,fade
	sof	0,0.999
	wrax	fz,0
fade:	ldax	fz
	rdfx	pg,K_PG
	wrax	pg,0

	; The fragment length, the random part of a start, 0.61 - 3 len, and the
	; phase step 0.5 / len = 2 ^ (16 * (-1 - x)).
	ldax	POT1
	sof	LEN_SPAN,LEN_LO
	wrax	tmp,1.0
	exp	1.0,0
	wrax	len,-1.5
	sof	1.0,0.30517578125		; NF / 2
	sof	1.9999,0
	wrax	span,0
	ldax	tmp
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,play
	wrax	ph,0

	; Bits 22 to 16 decide whether the fragment plays. Bits 15 to 9, u, pick
	; the speed, on a scale of 2^-7: x0.5 when u < a - 1/2, backwards or x2
	; when u < a, with bit 8 choosing between those two.
	ldax	nxt
	and	0x7f0000
	rdax	POT0,-P_SPAN
	sof	1.0,-P_LO
	and	0x800000			; -1 to play, 0 for silence
	wrax	on,0
	ldax	nxt
	and	0x00fe00
	rdax	POT2,-0.0078125
	sof	1.0,0.00390625
	skp	NEG,down
	sof	1.0,-0.00390625
	skp	GEZ,norm
	ldax	nxt
	and	0x000100
	skp	ZRO,dbl
	clr
	or	0x000200			; backwards: two samples further back each sample
	skp	0,setk
dbl:	or	0xffff00			; x2: one sample nearer each sample
	skp	0,setk
down:	clr
	or	0x000080			; x0.5: half a sample further back each sample
	skp	0,setk
norm:	clr
setk:	wrax	stp,0
	ldax	rnd
	wrax	nxt,1.0
	mulx	span
	rdax	len,1.9999			; p + len
	sof	-1.0,T_W
	rdax	e,1.0				; e - T_F - p - len, mod the buffer
	skp	GEZ,pw
	sof	1.0,NF
pw:	rdax	len,1.0
	wrax	off,0

play:	ldax	off
	rdax	stp,1.0
	wrax	off,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0

	; The window is the fragment's triangle times 4, clipped at 1 by the
	; accumulator: a trapezoid that fades over an eighth of the fragment.
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999
	sof	1.9999,0
	sof	1.9999,0
	mulx	on
	mulx	pg
	mulx	tmp
	wrax	DACL,0				; inverted, as every fragment is
