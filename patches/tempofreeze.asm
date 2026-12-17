; Tempo Freeze: your last note, frozen and replayed as fragments on the beat
; you just played.
;
; Each new note is recorded for a quarter second, and then the recording
; freezes. The frozen note plays back as fragments, each from a random
; point in the note. The fragments start on a grid. The grid's beat is the
; time between your last two notes, and the grid restarts at each note, so
; the freeze grooves with what you just played. Rate sets the grid step: a
; whole beat, a half, a third or a quarter. Each fragment is as long as its
; step, but never longer than 200 ms, so a long step plays a fragment and
; then rests until the next step. Each fragment plays with the odds that
; Amount sets. X mixes in fragments that play at half speed, an octave
; down, and at double speed, an octave up. An octave-up fragment is half as
; long as the others. Each fragment fades in and out over an eighth of its
; length, so the cuts are clean. The freeze swells in over about half a
; second. Two seconds after the pick it fades out over one second, so the
; freeze ends by itself. Your next note mutes it within 10 ms and records
; again. The program outputs only the freeze. Mix at noon sets it around
; the guitar.
;
; Controls
;   Control 1 (POT0)  Rate   grid step: a whole beat, a half, a third or a
;                            quarter, in four zones, shorter clockwise
;   Control 2 (POT1)  X      the odds that a fragment plays at x0.5 or x2,
;                            half each, none to every fragment
;   Control 3 (POT2)  Amount density: the odds that a fragment plays, 10 %
;                            to 85 %
;
; A new note is a pick: the input's treble, above about 6 kHz, rising 4 dB in
; its 7.5 ms level above its 100 ms level. A pick is bright and a ringing
; string loses its treble first, so a note played over ringing strings still
; counts as new. The program compares 0.631 times the 7.5 ms level with the
; 100 ms level plus one sample, which is the same 4 dB test without a log. A
; pick within 150 ms of the last one is the same pick again: a strum or a
; double hit.
;
; c counts the time since the pick and saturates at 1, 3.01 s after it. A
; pick 150 ms to 1.95 s after the last one sets the beat to c. The program
; tests those limits on log(c). lb holds log(beat) + L_OFF, so lb starts at
; 0 for a 499 ms beat, and c starts saturated, so the first pick keeps that
; beat. g counts the time since the last grid step, in the units of c, and a
; pick sets g to 0. When g reaches the step s, g drops
; by s and a fragment starts. s is the beat over n, and n is 1, 2, 3 or 4 in
; the four zones of Rate, so s = exp(log(beat) - log(n)). The program gets
; n / 8 by flooring Rate / 2 + 1/8 to eighths. The slope is 2^-14 below 1/2,
; so Rate at exactly a quarter, a half or three quarters gets the longer
; step.
;
; The buffer is 0.25 s long. It freezes when c reaches T_C, 0.25 s less
; 15 ms after the pick, so it holds the note from 15 ms before the pick. While frozen, the buffer
; rewrites its own samples from one buffer length back. e counts the samples
; since the pick, starting at T_W = 0.25 s - T_F, so a fragment that starts
; p into the note reads (e - p) mod the buffer back. A fragment starts a
; random part of 0.25 s - len into the note and reads at most len forward,
; so it stays inside the note. The read wraps with the buffer each sample, which is
; seamless while the buffer is frozen, so it never passes the write point.
; The buffer is 2^13 samples, so e and the read wrap with an AND mask.
;
; len is 15/16 of the step, at most 0.2 s, so a fragment always ends before
; the next step. The fragment's phase r runs from -1 to 1 over len, twice as
; fast for an x2 fragment, and then saturates at 1. A fragment that does not
; play starts at 1. The window is 8 (1 - |r|), clipped at 1 by the
; accumulator, so it is 0 at r = 1 and between fragments. While frozen, the
; freeze's gain pg follows 3 (0.999 - c), clipped at 1, with a 170 ms
; smoothing. The target is 1 until 2 s after the pick and falls to 0 at
; 3 s. Before the freeze, pg falls to 0 with a 10 ms smoothing. The
; fragments play at pg squared, so the swell starts slowly.

	equ	P_LO		0.1		; odds that a fragment plays: P_LO + P_SPAN * Amount
	equ	P_SPAN		0.75
	equ	NF		0.25		; the buffer, 8192 samples
	equ	C_STEP		0.33203125	; c per sample, 85 / 2^23 times one: 1 at 3.01 s
	equ	T_C		0.078125	; the freeze, c at 7711 samples after the pick
	equ	T_W		0.0146484375	; 480 samples, about NF less the freeze
	equ	F_D		0.9208984375	; 0.999 - T_C
	equ	L_LO		0.2705078125	; -log(c) at 150 ms, the shortest beat
	equ	L_D		-0.2314453125	; log(c) at 1.95 s, the longest beat, less L_LO
	equ	L_B		0.123046875	; L_OFF less log(c) at 1.95 s
	equ	L_OFF		0.162109375	; lb = log(beat) + L_OFF, 0 for a 499 ms beat
	equ	L_S		-0.349609375	; -0.1875 - L_OFF
	equ	L_HALF		0.099609375	; half the longest fragment, 199 ms, in seconds
	equ	L_K		1.4117647	; len / 2 = 15/16 of the step / 2, in seconds
	equ	K_J		0.631		; 4 dB down
	equ	K_HP		0.7		; the treble: the input minus a one-pole lowpass
	equ	K_LEV		0.004		; 7.5 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_PG		0.003		; the freeze's fade out at a pick, 10 ms
	equ	K_UP		0.00018		; the swell, 170 ms
	equ	W_D		0.9990234375	; the window's peak before the 8x gain

	mem	buf		8192

	equ	one		REG0		; one sample, d / 32768
	equ	rnd		REG1		; shift register, stepped every sample
	equ	nxt		REG2		; the register at the previous start
	equ	e		REG3		; samples since the pick, mod the buffer
	equ	c		REG4		; time since the pick, 1 at 3.01 s
	equ	pg		REG5		; the freeze's gain
	equ	lb		REG6		; log(beat) + L_OFF
	equ	hpl		REG7
	equ	lev		REG8
	equ	slow		REG9
	equ	tmp		REG10
	equ	g		REG11		; time since the grid step, in units of c
	equ	len		REG12		; fragment length, d / 32768
	equ	ex		REG13		; inc for an x2 fragment, else 0
	equ	inc		REG14
	equ	r		REG15		; fragment phase, -1 to 1
	equ	off		REG16		; where the fragment reads, d / 32768
	equ	stp		REG17		; how far the read moves back per sample
	equ	s		REG18		; the grid step, in units of c

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x7fffff
	wrax	rnd,1.0
	wrax	c,0

	; The buffer takes the input, or keeps its own sample while frozen. While
	; frozen, pg rises toward 3 (0.999 - c), which the accumulator clips at
	; 1 until 2 s after the pick and which falls to 0 at 3 s.
main:	ldax	c
	rdax	one,C_STEP
	wrax	c,1.0
	sof	1.0,-T_C
	skp	NEG,rec
	sof	-1.0,F_D
	sof	1.9999,0
	sof	1.5,0
	rdfx	pg,K_UP
	wrax	pg,0
	rda	buf#,1.0
	skp	0,wb
rec:	clr
	rdfx	pg,K_PG
	wrax	pg,0
	ldax	ADCL
wb:	wra	buf,0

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

	; The rise: 0.631 times the 7.5 ms treble level less the 100 ms treble
	; level and one sample.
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
	rdax	lev,K_J
	skp	NEG,step
	ldax	c
	log	1.0,L_LO
	skp	NEG,step
	sof	1.0,L_D
	skp	GEZ,keep
	sof	1.0,L_B
	wrax	lb,0
keep:	sof	0,T_W
	wrax	e,0
	wrax	c,0
	wrax	g,0

	; The grid step s, and len, the smaller of 15/16 of s and 2 L_HALF, in
	; seconds. The phase step per sample is 2 / (32768 len), which is
	; 2 ^ (16 * (-0.875 - log(len))).
step:	ldax	POT0
	sof	0.49993896484375,0.125
	and	0x700000			; n / 8
	log	-1.0,L_S			; -log(n) - L_OFF
	rdax	lb,1.0
	exp	1.0,0
	wrax	s,L_K
	sof	1.0,-L_HALF
	skp	NEG,short
	clr
short:	sof	1.9999,2*L_HALF
	wrax	len,1.0
	log	-1.0,-0.875
	exp	1.0,0
	wrax	inc,0

	; g reaching s is a grid step, which starts a fragment.
	ldax	g
	rdax	one,C_STEP
	wrax	g,1.0
	rdax	s,-1.0
	skp	NEG,play
	wrax	g,0

	; The register decides whether the fragment plays: r starts at -1 to play
	; and at 1 for silence. Bits 15 to 9, u, pick the speed, on a scale of
	; 2^-7: x0.5 or x2 when u < X, else x1, with bit 8 choosing between
	; those two.
	ldax	nxt
	rdax	POT2,-P_SPAN
	sof	-1.0,P_LO
	and	0x800000
	sof	-2.0,-1.0
	wrax	r,0
	wrax	ex,0
	wrax	stp,0				; x1
	ldax	nxt
	and	0x00fe00
	rdax	POT1,-0.0078125
	skp	GEZ,start
	ldax	nxt
	and	0x000100
	skp	ZRO,down
	ldax	inc
	wrax	ex,0				; an x2 fragment is half as long
	or	0xffff00			; x2: one sample nearer each sample
	skp	0,setk
down:	or	0x000080			; x0.5: half a sample further back each sample
setk:	wrax	stp,0
	; p, a random part of 0.25 s - len, is rnd * 0.25 - rnd * len.
start:	ldax	rnd
	wrax	nxt,1.0
	mulx	len
	rdax	rnd,-NF				; -p
	rdax	e,1.0				; e - p, wrapped by the read
	wrax	off,0

play:	ldax	off
	rdax	stp,1.0
	and	0x1fffff
	wrax	off,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0

	; The window is 8 W_D (1 - |r|), clipped at 1 by the accumulator: a
	; trapezoid that fades over an eighth of the fragment.
	ldax	r
	rdax	inc,1.0
	rdax	ex,1.0
	wrax	r,1.0
	absa
	sof	-W_D,W_D
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	mulx	pg
	mulx	pg
	mulx	tmp
	wrax	DACL,0
