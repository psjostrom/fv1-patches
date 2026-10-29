; Vibe: lamp-driven phase vibrato, modelled on the Shin-ei Uni-Vibe.
;
; A phaser gives every stage the same frequency, so its notches are deep and
; even. The Uni-Vibe's four stages share one lamp but have different
; capacitors, so their frequencies sit far apart and the notches are uneven.
; The lamp also brightens in short peaks, and the photocells drop their
; resistance fast but recover slowly. That uneven pull is the throb. The
; program outputs only the stages. Mix at noon is the Uni-Vibe's chorus mode,
; and Mix fully wet is its vibrato mode.
;
; Controls
;   Control 1 (POT0)  Rate   lamp speed
;   Control 2 (POT1)  Time   how slowly the photocells recover after a flash
;   Control 3 (POT2)  Amount intensity: how far the lamp swings the stages
;
; Each stage is H(z) = (a + 1/z) / (1 + a/z) with a = p - 1, and its 90-degree
; frequency is about p * 5215 Hz. The stages' p values sit at fixed ratios set
; by the Uni-Vibe's capacitors, computed in the EXP scale where an accumulator
; value of x means 2 ^ (16 x).

	equ	CENTRE		-0.25		; log2(p) / 16 = -4 for the 15 nF stage, 330 Hz; full Amount reaches 1.7 kHz
	equ	DEPTH_LO	0.025		; swing = 16 * (DEPTH_LO + DEPTH_SPAN * Amount) octaves either way:
	equ	DEPTH_SPAN	0.125		; +- 0.4 to +- 2.4 octaves
	equ	STAGE2		-0.2419		; 220 nF: log2(15 / 220) / 16
	equ	STAGE3		0.3125		; 470 pF: log2(15 / 0.47) / 16
	equ	STAGE4		0.1044		; 4.7 nF: log2(15 / 4.7) / 16
	equ	K_ATT		0.01		; photocell attack, about 3 ms
	equ	REL_LO		-0.5022		; release k = 2 ^ (16 * (REL_LO + REL_SPAN * Time))
	equ	REL_SPAN	-0.2469		; 8 ms to 124 ms
	equ	RATE_LO		0.3496		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.673		; 0.43 Hz to 10.7 Hz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	mem	ap1		1
	mem	ap2		1
	mem	ap3		1
	mem	ap4		1

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	krel		REG5		; photocell release coefficient
	equ	lfo		REG6
	equ	light		REG7		; lamp brightness, 0 to 1
	equ	cell		REG8		; photocell response to the light
	equ	lp		REG9		; log2(p) / 16 of the 15 nF stage
	equ	a1		REG10
	equ	a2		REG11
	equ	a3		REG12
	equ	a4		REG13
	equ	y1		REG14
	equ	y2		REG15
	equ	y3		REG16
	equ	y4		REG17

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	cell,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_SPAN
	sof	1.0,DEPTH_LO
	wrax	depth,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,REL_SPAN
	sof	1.0,REL_LO
	exp	1.0,0
	wrax	krel,0

	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	0.0390625,0
	sof	0.00390625,0
	rdax	phase,1.0
	and	0x3fffff
	wrax	phase,1.0

	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	wrax	lfo,1.0
	mulx	lfo
	sof	-0.25,0.75
	mulx	lfo
	sof	1.9999,0

	; A lamp's light grows faster than its drive, so the light is the drive
	; squared: short bright peaks and longer dim stretches.
	sof	0.5,0.5
	wrax	light,1.0
	mulx	light
	wrax	light,1.0

	; The photocell follows rising light fast and falling light at krel.
	rdax	cell,-1.0
	skp	NEG,fall
	sof	K_ATT,0
	skp	0,follow
fall:	mulx	krel
follow:	rdax	cell,1.0
	wrax	cell,1.0

	sof	1.9999,-1.0
	mulx	depth
	sof	1.0,CENTRE
	wrax	lp,1.0
	exp	1.0,0
	sof	1.0,-1.0
	wrax	a1,0
	ldax	lp
	sof	1.0,STAGE2
	exp	1.0,0
	sof	1.0,-1.0
	wrax	a2,0
	ldax	lp
	sof	1.0,STAGE3
	exp	1.0,0
	sof	1.0,-1.0
	wrax	a3,0
	ldax	lp
	sof	1.0,STAGE4
	exp	1.0,0
	sof	1.0,-1.0
	wrax	a4,0

	; y = a * (x - y[n-1]) + x[n-1], once per stage.
	ldax	ADCL
	wra	ap1,1.0
	rdax	y1,-1.0
	mulx	a1
	rda	ap1#,1.0
	wrax	y1,1.0
	wra	ap2,1.0
	rdax	y2,-1.0
	mulx	a2
	rda	ap2#,1.0
	wrax	y2,1.0
	wra	ap3,1.0
	rdax	y3,-1.0
	mulx	a3
	rda	ap3#,1.0
	wrax	y3,1.0
	wra	ap4,1.0
	rdax	y4,-1.0
	mulx	a4
	rda	ap4#,1.0
	wrax	y4,WET_GAIN

	wrax	DACL,1.0
	wrax	DACR,0
