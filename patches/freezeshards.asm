; Freeze Shards: your last note, frozen and replayed as random fragments.
;
; Each new note is recorded for a quarter second, and then the recording
; freezes. The frozen note plays back as fragments, back to back, each from
; a random point in the note, so the note sustains as a stuttering,
; shifting texture instead of a smooth pad. Each fragment plays with the
; odds that Amount sets, so the freeze runs from sparse flickers to a
; dense stream. X mixes in fragments that play at half speed, an
; octave down. Each fragment fades in and out over an eighth of its length,
; so the cuts are clean. The freeze swells in over about half
; a second. Two seconds after the pick it fades out over one second, so a
; freeze ends by itself. Your next note mutes it within 10 ms and records
; again, so the freeze sounds when you leave space and always holds the last
; note you played. The program outputs only the freeze. Mix at
; noon sets it around the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   fragment length, 200 ms down to 60 ms,
;                            exponential
;   Control 2 (POT1)  X      the odds that a fragment plays at x0.5, none to
;                            every fragment
;   Control 3 (POT2)  Amount density: the odds that a fragment plays, 10 %
;                            to 85 %
;
; A new note is a pick: the input's treble, above about 6 kHz, rising 4 dB in
; its 7.5 ms level above its 100 ms level. A pick is bright and a ringing
; string loses its treble first, so a note played over ringing strings still
; counts as new. The buffer is 0.25 s long. It freezes 0.25 s less 15 ms after
; the pick, so it holds the note from 15 ms before the pick. While frozen, the
; buffer rewrites its own samples from one buffer length back. e counts the
; samples since the pick, so a fragment that starts p into the note reads (e -
; T_F - p) mod the buffer back. A fragment starts a random part of 0.25 s -
; len into the note and reads at most len forward, so it stays inside the
; note. The read only moves further back, so it never passes the write point.
; For the first len / 2 of a freeze, an x0.5 read can move more than 0.25 s
; back and reach the audio from before the note. The buffer is 2^13 samples,
; so e and the read wrap with an AND mask. The freeze's gain pg follows fz
; with a 10 ms smoothing when it falls and a 170 ms smoothing when it rises,
; and the fragments play at pg squared, so the swell starts slowly. age counts
; from 0 at the pick to 1 at 3 s, and pg's target is fz times 3 * (1 - age),
; clipped at 1 by the accumulator, so the target falls from 1 to 0 between 2 s
; and 3 s.

	equ	LEN_LO		-0.25368	; len = 2 ^ (16 * (LEN_LO + LEN_SPAN * (1 - Rate))) seconds:
	equ	LEN_SPAN	0.10856		; 200 ms at 7:00 down to 60 ms at full, 110 ms at noon
	equ	P_LO		0.1		; odds that a fragment plays: P_LO + P_SPAN * Amount
	equ	P_SPAN		0.75
	equ	NF		0.25		; the buffer, 8192 samples
	equ	T_F		0.2353515625	; the freeze, 7712 samples after the pick
	equ	T_W		0.0146484375	; NF - T_F
	equ	J_LO		0.0415		; 4 dB, in 16ths of an octave
	equ	K_HP		0.7		; the treble: the input minus a one-pole lowpass
	equ	K_LEV		0.004		; 7.5 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_PG		0.003		; the freeze's fade out, 10 ms
	equ	K_RISE		0.06		; the fade in is K_PG * K_RISE, 170 ms
	equ	AGE_STEP	0x000055	; age per sample: 1 at 3 s

	mem	buf		8192

	equ	one		REG0		; one sample, d / 32768
	equ	rnd		REG1		; shift register, stepped every sample
	equ	nxt		REG2		; the register at the previous start
	equ	e		REG3		; samples since the pick, mod the buffer
	equ	fz		REG4		; 0.999 while frozen, else 0
	equ	pg		REG5		; fz, smoothed
	equ	age		REG6		; time since the pick, 1 at 3 s
	equ	hpl		REG7
	equ	lev		REG8
	equ	slow		REG9
	equ	tmp		REG10
	equ	astep		REG11		; AGE_STEP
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
	or	AGE_STEP
	wrax	astep,0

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
	and	0x1fffff
	wrax	e,0
	ldax	age
	rdax	astep,1.0
	wrax	age,0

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
	wrax	age,0

	; When e reaches T_F, the buffer freezes until the next pick.
frz:	ldax	e
	sof	1.0,-T_F
	skp	NEG,fade
	sof	0,0.999
	wrax	fz,0
	; The target falls from 2 s to 3 s after the pick. A rise is scaled by
	; K_RISE before the smoothing.
fade:	ldax	age
	sof	-1.0,0.999
	sof	1.9999,0
	sof	1.5,0
	mulx	fz
	rdax	pg,-1.0
	skp	NEG,fall
	sof	K_RISE,0
fall:	rdax	pg,1.0
	rdfx	pg,K_PG
	wrax	pg,0

	; The fragment length, the random part of a start, 0.25 - len, and the
	; phase step 0.5 / len = 2 ^ (16 * (-1 - x)).
	ldax	POT0
	sof	1.0,-1.0			; Rate - 1
	sof	-LEN_SPAN,LEN_LO
	wrax	tmp,1.0
	exp	1.0,0
	wrax	len,-1.0
	sof	1.0,NF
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
	; the speed, on a scale of 2^-7: x0.5 when u < X, else x1.
	ldax	nxt
	and	0x7f0000
	rdax	POT2,-P_SPAN
	sof	1.0,-P_LO
	and	0x800000			; -1 to play, 0 for silence
	wrax	on,0
	ldax	nxt
	and	0x00fe00
	rdax	POT1,-0.0078125
	skp	NEG,down
	clr					; x1
	skp	0,setk
down:	clr
	or	0x000080			; x0.5: half a sample further back each sample
setk:	wrax	stp,0
	ldax	rnd
	wrax	nxt,1.0
	mulx	span				; p
	sof	-1.0,T_W
	rdax	e,1.0				; e - T_F - p, mod the buffer
	and	0x1fffff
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
	mulx	pg
	mulx	tmp
	wrax	DACL,0				; inverted, as every fragment is
