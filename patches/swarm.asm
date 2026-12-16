; Swarm: a cloud of short echoes that blur into a cavern, and glide in pitch
; when you move them.
;
; A multi-tap delay plays a few echoes at set times. Here up to six read taps
; sit along one delay line, spaced by Rate, each with its own small fixed
; offset, so close together they blur into a cavern and far apart they
; scatter. The farthest tap feeds back through two diffusers, so each pass is
; smeared more and the swarm builds into a wash. The spacing follows the knob
; slowly and settles in about a second, so moving Rate slides every tap at
; its own speed and the whole cloud bends in pitch, as in the EQD Afterneath's
; Drag.
; The taps are read without interpolation, so a moving swarm is grainy. The
; program outputs only the swarm. Mix at noon sets the swarm around the
; guitar, and Mix fully wet is the swarm alone.
;
; Controls
;   Control 1 (POT0)  Rate   tap spacing, 150 ms down to 5 ms, exponential,
;                            27 ms at noon. It glides, so turning it bends
;                            the pitch.
;   Control 2 (POT1)  X      feedback: none, 0.71 at noon, 0.95 at full
;   Control 3 (POT2)  Amount how many taps play: one at none, three and a
;                            half at noon, six at full
;
; Tap k reads the line k * spacing plus an offset back. The offsets are 0,
; 7, 19, 31, 43 and 61 ms, so short spacings still scatter. More taps would
; be louder, so the sum is scaled down as Amount rises.

	equ	SP_LO		-0.3161		; 6 * spacing = 2 ^ (16 * (SP_LO + SP_SPAN * (1 - Rate))), in ADDR_PTR units:
	equ	SP_SPAN		0.3066		; 6 * 150 ms at 7:00 down to 6 * 5 ms at full
	equ	K_SLEW		0.00006		; the spacing follows with a 0.5 s time constant
	equ	FB_MAX		0.95		; feedback = FB_MAX * (1 - (1 - X) ^ 2)
	equ	K_AP		0.6		; diffuser coefficient
	equ	K_DAMP		0.5		; one-pole lowpass in the feedback
	equ	IN_GAIN		0.5
	equ	N_SCALE		-0.59		; the sum times 1 - 0.59 * Amount
	equ	WET_GAIN	1.29
	; Tap offsets, in ADDR_PTR units: multiples of 32 samples, which sof's
	; offset holds exactly.
	equ	O2		0.0068359375	; 7 ms
	equ	O3		0.0185546875	; 19 ms
	equ	O4		0.0302734375	; 31 ms
	equ	O5		0.0419921875	; 43 ms
	equ	O6		0.0595703125	; 61 ms

	mem	line		31500		; first, so rmpa can address it from 0
	mem	ap1		156
	mem	ap2		223

	equ	sp		REG0		; 6 * spacing, gliding
	equ	fb		REG1
	equ	sum		REG2
	equ	gk		REG3		; one tap's gain
	equ	t6		REG4		; the farthest tap, which feeds back
	equ	lp		REG5

main:	ldax	POT0
	sof	1.0,-1.0			; Rate - 1
	sof	-SP_SPAN,SP_LO
	exp	1.0,0
	rdfx	sp,K_SLEW
	wrax	sp,0

	ldax	POT1
	sof	-1.0,0.999
	wrax	fb,1.0
	mulx	fb
	sof	-FB_MAX,FB_MAX
	wrax	fb,0

	; Tap 1 always plays. Tap k's gain is 5 * Amount - (k - 2), from 0 to 1.
	ldax	sp
	sof	0.1666667,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	sum,0

	ldax	POT2
	sof	1.25,0
	sof	1.9999,0
	sof	1.9999,0
	wrax	gk,0
	ldax	sp
	sof	0.3333333,O2
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	gk
	rdax	sum,1.0
	wrax	sum,0

	ldax	POT2
	sof	1.25,-0.25
	sof	1.9999,0
	sof	1.9999,0
	skp	GEZ,g3
	clr
g3:	wrax	gk,0
	ldax	sp
	sof	0.5,O3
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	gk
	rdax	sum,1.0
	wrax	sum,0

	ldax	POT2
	sof	1.25,-0.5
	sof	1.9999,0
	sof	1.9999,0
	skp	GEZ,g4
	clr
g4:	wrax	gk,0
	ldax	sp
	sof	0.6666667,O4
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	gk
	rdax	sum,1.0
	wrax	sum,0

	ldax	POT2
	sof	1.25,-0.75
	sof	1.9999,0
	sof	1.9999,0
	skp	GEZ,g5
	clr
g5:	wrax	gk,0
	ldax	sp
	sof	0.8333333,O5
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	gk
	rdax	sum,1.0
	wrax	sum,0

	ldax	POT2
	sof	1.25,-1.0
	sof	1.9999,0
	sof	1.9999,0
	skp	GEZ,g6
	clr
g6:	wrax	gk,0
	ldax	sp
	sof	1.0,O6
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	t6,1.0
	mulx	gk
	rdax	sum,1.0
	wrax	sum,0

	; The farthest tap, darkened, plus the input, through two diffusers into
	; the line.
	ldax	t6
	rdfx	lp,K_DAMP
	wrax	lp,1.0
	mulx	fb
	rdax	ADCL,IN_GAIN
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	wra	line,0

	ldax	POT2
	sof	N_SCALE,0.999
	mulx	sum
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
