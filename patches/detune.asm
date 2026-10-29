; Detune: a pitch-shifted double, modelled on the DigiTech Whammy's Detune
; mode and the Eventide MicroPitch.
;
; A chorus wobbles the pitch up and down. A detune holds one copy a few cents
; sharp, so against the dry signal it beats steadily and sounds wide and thick
; without a wobble. The program outputs only the shifted copy. Mix at noon is
; the doubled detune, and Mix fully wet is the guitar slightly sharp.
;
; Controls
;   Control 1 (POT0)  Rate   a slow drift of the detune amount, 0.03 Hz to 3 Hz
;   Control 2 (POT1)  Time   delay before the shifted copy, 0 to 60 ms
;   Control 3 (POT2)  Amount detune, 0 to 50 cents sharp
;
; A pitch shifter reads a delay line slightly faster than it is written. The
; read point creeps towards the write point and must jump back a window
; length before it catches up. Two read points half a window apart take
; turns, with triangle windows that sum to one, so the jumps are never heard.
; Reading r times faster moves the read point (r - 1) samples closer per
; sample, and r - 1 = 2 ^ (cents / 1200) - 1 is close to cents * 0.000578.
;
; Delay positions are in units of 4096 samples (d / 4096), so the sub-sample
; part of a position sits in its low 11 bits. ADDR_PTR takes d / 32768.

	equ	WINDOW2		0.8		; two windows, 3277 samples, so one window is 50 ms
	equ	INC_K		0.003418	; INC_K * INC_K2 * 1.3 * 50 cents gives the phase step:
	equ	INC_K2		0.003357	; 50 * 0.000578 / 3277 * 1.3
	equ	DRIFT		0.3		; the drift swings the detune +- 30 %
	equ	LAG_MAX		0.48		; 1966 samples, 60 ms, in d / 4096
	equ	RATE_LO		0.1442		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.5252		; 0.03 Hz to 3 Hz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.37		; +1 dB, plus 1.7 dB for the crossfade between the read points

	mem	buf		3700		; the longest read is 60 ms + 50 ms back

	equ	phase		REG0		; window phase, 0 to 0.5 per window
	equ	dphase		REG1		; drift phase
	equ	ratep		REG2
	equ	depthp		REG3
	equ	lagp		REG4
	equ	lagw		REG5		; Time plus one window, d / 4096
	equ	u		REG6
	equ	tap0		REG7
	equ	diff		REG8
	equ	sum		REG9
	equ	onesmp		REG10		; one sample in ADDR_PTR units
	equ	phb		REG11

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	wrax	phase,0
	wrax	dphase,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
	wra	buf,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,LAG_MAX
	sof	1.0,0.4				; plus one window, 0.4 in d / 4096
	wrax	lagw,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,0

	; Drift: a triangle at the Rate frequency, from -1 to 1.
	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	0.0390625,0
	sof	0.00390625,0
	rdax	dphase,1.0
	and	0x3fffff
	wrax	dphase,1.0
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0

	; Window phase step: Amount * (1 + DRIFT * drift) / 1.3, times the constants.
	sof	DRIFT/1.3,1/1.3
	mulx	depthp
	sof	INC_K,0
	sof	INC_K2,0
	rdax	phase,1.0
	and	0x3fffff
	wrax	phase,1.0
	sof	1.0,0.25
	and	0x3fffff
	wrax	phb,0				; the second read point, half a window on

	; Read point A: lagw - window * 2 * phase, interpolated.
	ldax	phase
	sof	-WINDOW2,0
	rdax	lagw,1.0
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
	and	0x0007ff			; sub-sample part, times 2^-12
	log	1.0,0.75			; times 2^12, through log2 and back
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0
	wrax	tap0,0
	ldax	phase
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	mulx	tap0
	wrax	sum,0

	; Read point B, half a window on.
	ldax	phb
	sof	-WINDOW2,0
	rdax	lagw,1.0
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
	wrax	tap0,0
	ldax	phb
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999
	mulx	tap0
	rdax	sum,1.0

	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
