; Accent Freeze: a reverb that holds a frozen pad, and a hard pick replaces
; the pad with the new note.
;
; A freeze pedal needs a footswitch to grab a new pad. Here the pick does it.
; Play softly and the pad stays as it is, so you can play over it. Dig in and
; the program opens its input for a moment and holds the pad's loop gain at
; zero for 0.4 s, which clears the old pad. The gain falls to zero over about
; 40 ms, because a cut mid-wave rings through the loop's allpasses as clicks.
; The loop gain then ramps back up over another 0.4 s, and when the moment
; ends the input closes, so what you played in it freezes. The pick's first
; quarter second dies with the old pad, so the pad holds the ringing note
; without its click. The program outputs only the pad. Mix at noon plays you
; over the pad, and Mix fully wet is the pad alone, silent until the first
; note.
;
; Controls
;   Control 1 (POT0)  Rate   how often a pick counts as an accent: a pick
;                            12 dB over your recent picks at none, 7.5 dB at
;                            noon, 3 dB at full
;   Control 2 (POT1)  Time   how long the input stays open after an accent,
;                            0.5 s to 2 s, 1 s at noon. A short one
;                            freezes the accented note, and a long one also
;                            takes in the notes after it.
;   Control 3 (POT2)  Amount how long the pad lasts: about 8 s at none,
;                            2 minutes at noon, near-infinite at full
;
; The detector compares the input's 7.5 ms level with a held level of your
; recent picks. The held level follows a louder pick over 100 ms and sinks by
; 3 dB a second, so the first note after a pause is an accent too. Both
; levels are in the LOG scale, so the comparison is in dB, and both bottom
; out at the same -96 dBFS floor, so silence never counts as an accent. No
; accent counts until the last one's clear has ended, 0.8 s after it, so a
; note that is still rising cannot clear its own pad.
;
; The pad is four input diffusers into a loop of two delays, each with an
; allpass and a lowpass. A slow triangle LFO swings one delay by 1 ms, read
; with interpolation, so the frozen pad drifts instead of ringing at the
; loop's resonances.

	equ	J_LO		0.1246		; accent threshold, 16ths of an octave: 12 dB
	equ	J_SPAN		-0.0935		; to 3 dB at full Rate
	equ	KW_LO		-0.875		; window step = 2 ^ (16 * (KW_LO + KW_SPAN * Time)):
	equ	KW_SPAN		-0.125		; 0.5 s to 2 s
	equ	KRT_MAX		0.999		; pad loop gain = KRT_MAX - KRT_SPAN * (1 - Amount) ^ 4:
	equ	KRT_SPAN	0.126		; 8 s to near-infinite
	equ	K_LEV		0.004		; 7.5 ms input level
	equ	K_ATT		0.0003		; the held level follows a louder pick over 100 ms
	equ	K_GATE		0.003		; 10 ms ramp on the input
	equ	K_KRT		0.00076		; 40 ms glide on the loop gain
	equ	BASE		0.9236		; d1's read point, 3783 samples, in units of 4096 samples
	equ	MOD		0.0078		; 32 samples of swing either way, 1 ms
	equ	K_AP		0.6		; diffuser and loop allpass coefficient
	equ	K_DAMP		0.75		; one-pole lowpass in the loop, light so the pad stays bright
	equ	IN_GAIN		0.5
	equ	WET_GAIN	0.77

	mem	d1		3823		; first, so rmpa can address it from 0
	mem	d2		4501
	mem	ap1		156
	mem	ap2		223
	mem	ap3		332
	mem	ap4		548
	mem	lap1		1251
	mem	lap2		1508

	equ	phase		REG0		; LFO phase, 0 to 0.5 per cycle
	equ	step		REG1		; LFO phase step, 0.3 Hz
	equ	krt		REG2		; loop gain now
	equ	krth		REG3		; loop gain of the frozen pad
	equ	gin		REG4		; input gate, 0 or 1 with ramps
	equ	win		REG5		; the open window, counts down from 1
	equ	cl		REG20		; the clear, counts down from 1 in 0.8 s
	equ	kwin		REG6
	equ	lev		REG7
	equ	nl		REG8		; -log2(level) / 16, smaller is louder
	equ	hn		REG9		; the held level, in the same scale
	equ	inc		REG10		; 3 dB a second, per sample
	equ	floor		REG11		; 2 ^ -16, -96 dB, where the LOG scale saturates
	equ	lp1		REG12
	equ	lp2		REG13
	equ	u		REG14
	equ	tap0		REG15
	equ	diff		REG16
	equ	onesmp		REG17		; one sample in ADDR_PTR units
	equ	ins		REG18
	equ	tmp		REG19

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	or	0x000080
	wrax	floor,0
	or	0x000008
	wrax	inc,0
	or	0x000026
	wrax	step,0
	sof	0,0.999
	wrax	hn,0				; start as if after a long pause

	; Accent detector.
main:	ldax	ADCL
	absa
	rdfx	lev,K_LEV
	wrax	lev,1.0
	rdax	floor,1.0
	log	-1.0,0
	wrax	nl,0
	ldax	hn
	rdax	inc,1.0				; the held level sinks
	wrax	hn,1.0
	rdax	nl,-1.0				; > 0 when the input is louder than the held level
	skp	NEG,quiet
	rdax	POT0,-J_SPAN			; minus the threshold
	sof	1.0,-J_LO
	skp	NEG,follow
	ldax	cl
	skp	ZRO,accent
	skp	0,follow
accent:	sof	0,0.999				; an accent clears the pad and opens the window
	wrax	win,1.0
	wrax	cl,0
follow:	ldax	nl
	rdfx	hn,K_ATT
	wrax	hn,0

	; The window counts down, and while it is open the input feeds the pad.
	; The loop gain is the pad's minus twice the clear, not below zero: zero
	; for 0.4 s, then a 0.4 s ramp. 0.4 s lets the loop's allpasses ring the
	; old pad down by about 25 dB.
quiet:	ldax	POT1
	sof	KW_SPAN,KW_LO
	exp	1.0,0
	wrax	kwin,0
	ldax	POT2
	sof	-1.0,0.999
	wrax	tmp,1.0
	mulx	tmp
	wrax	tmp,1.0
	mulx	tmp
	sof	-KRT_SPAN,KRT_MAX
	wrax	krth,0
	ldax	win
	rdax	kwin,-1.0
	skp	GEZ,wpos
	clr
wpos:	wrax	win,1.0
	skp	ZRO,shut
	sof	0,0.999
shut:	rdfx	gin,K_GATE
	wrax	gin,0
	ldax	cl
	rdax	onesmp,-1.25
	skp	GEZ,cpos
	clr
cpos:	wrax	cl,-1.9999
	rdax	krth,1.0
	skp	GEZ,kpos
	clr
kpos:	rdfx	krt,K_KRT
	wrax	krt,0

	ldax	ADCL
	mulx	gin
	sof	IN_GAIN,0
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	rda	ap3#,K_AP
	wrap	ap3,-K_AP
	rda	ap4#,K_AP
	wrap	ap4,-K_AP
	wrax	ins,0

	; A triangle LFO swings d1's read point.
	ldax	step
	rdax	phase,1.0
	and	0x3fffff
	wrax	phase,1.0
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	sof	MOD,BASE
	wrax	u,0.125
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	0.125,0
	rdax	onesmp,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x0007ff
	log	1.0,0.75
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0

	; The loop: d1 -> allpass -> lowpass -> d2 -> allpass -> lowpass -> d1.
	rda	lap1#,K_AP
	wrap	lap1,-K_AP
	rdfx	lp1,K_DAMP
	wrax	lp1,1.0
	mulx	krt
	rdax	ins,1.0
	wra	d2,0
	rda	d2#,1.0
	rda	lap2#,K_AP
	wrap	lap2,-K_AP
	rdfx	lp2,K_DAMP
	wrax	lp2,1.0
	mulx	krt
	rdax	ins,1.0
	wra	d1,0

	ldax	lp1
	rdax	lp2,1.0
	rda	d1+1201,0.6
	rda	d2+1777,0.6
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
