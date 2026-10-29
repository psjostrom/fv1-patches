; Stretch: the recent past slowed to a crawl at the same pitch, modelled on
; the Chase Bliss Mood's stretch.
;
; A playhead creeps through the last second slower than real time. Two grains
; take turns replaying from wherever the playhead is, at normal speed, so the
; pitch stays put while the music unfolds slowly. The playhead falls further
; behind the present as it goes, and once it is 0.9 s behind it jumps back to
; 20 ms. The stretched sound feeds back through two diffusers, so it smears
; into wisps. The program outputs only the stretch. Mix at noon trails it
; behind the guitar, and Mix fully wet is the stretch alone.
;
; Controls
;   Control 1 (POT0)  Rate   how fast the playhead crawls: 0.1 to 0.9 times
;                            real time, half speed at noon
;   Control 2 (POT1)  Time   grain size, 40 ms to 400 ms, exponential
;   Control 3 (POT2)  Amount how much of the stretch feeds back and smears
;
; At speed s the playhead falls (1 - s) samples further behind each sample.
; Each grain reads from where the playhead was when it started, in whole
; samples, so its pitch is exact.

	equ	SPEED_LO	0.1
	equ	SPEED_SPAN	0.8
	equ	BEHIND_MIN	0.02		; seconds, as d / 32768 at Fs = 32768
	equ	BEHIND_SPAN	0.88		; the jump back, from 0.9 s to 0.02 s
	equ	INC_LO		-0.71		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Time)):
	equ	INC_SPAN	-0.2076		; 40 ms grains to 400 ms grains
	equ	FB_MAX		0.75
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.75		; one-pole lowpass at 7 kHz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.3		; +1 dB, plus 1.3 dB for grains that partly cancel

	mem	buf		31000
	mem	ap1		223
	mem	ap2		379

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	depthp		REG3
	equ	lagp		REG4
	equ	fb		REG5
	equ	behind		REG6		; how far the playhead is behind now
	equ	step		REG7		; how much further behind each sample
	equ	onesmp		REG8		; one sample in ADDR_PTR units
	equ	offa		REG9		; where each grain reads from
	equ	offb		REG10
	equ	tmp		REG11
	equ	sum		REG12
	equ	out		REG13		; last stretch, before the output gain
	equ	env		REG14
	equ	fbe		REG15
	equ	lp		REG16

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	wrax	pha,0
	wrax	out,0
	or	0x200000
	wrax	phb,0				; grain B starts half a grain later
	sof	0,BEHIND_MIN
	wrax	behind,1.0
	wrax	offa,1.0
	wrax	offb,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

	; Turn the feedback down once the stretch gets loud, so it settles below
	; clipping: feedback * min(1, 2 * (0.65 - level)), never below zero. Below a
	; level of 0.15 the feedback is untouched, so quiet tails hold.
main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,FB_MAX
	wrax	fb,0
	ldax	out
	absa
	rdfx	env,0.002
	wrax	env,-1.0
	sof	1.0,0.65
	sof	1.9999,0
	skp	GEZ,fbok
	clr
fbok:	mulx	fb
	wrax	fbe,0

	ldax	out
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	mulx	fbe
	rdax	ADCL,1.0
	wra	buf,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,INC_SPAN
	sof	1.0,INC_LO
	exp	1.0,0
	wrax	inc,0

	; The playhead falls (1 - speed) samples behind per sample, and jumps back
	; to BEHIND_MIN once it is BEHIND_MIN + BEHIND_SPAN behind.
	ldax	POT0
	sof	-SPEED_SPAN,1-SPEED_LO
	mulx	onesmp
	rdax	behind,1.0
	wrax	behind,1.0
	sof	1.0,-(BEHIND_MIN+BEHIND_SPAN)
	skp	NEG,grains
	sof	1.0,BEHIND_MIN
	wrax	behind,0

	; Grain A starts reading from the playhead.
grains:	ldax	pha
	rdax	inc,1.0
	wrax	pha,1.0
	sof	1.0,-0.5
	skp	NEG,runa
	wrax	pha,0
	ldax	behind
	and	0x7fff00
	wrax	offa,0
runa:	ldax	offa
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	pha
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	mulx	tmp
	wrax	sum,0

	; Grain B, half a grain later.
	ldax	phb
	rdax	inc,1.0
	wrax	phb,1.0
	sof	1.0,-0.5
	skp	NEG,runb
	wrax	phb,0
	ldax	behind
	and	0x7fff00
	wrax	offb,0
runb:	ldax	offb
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	phb
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999
	mulx	tmp
	rdax	sum,1.0

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	out,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
