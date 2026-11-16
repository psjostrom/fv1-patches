; Momentum: a tremolo whose speed rides on how loud you play.
;
; A loud note bends the tremolo's speed away from Rate, and the speed glides
; back to Rate as the note fades. Right of noon, Time makes a loud note fast,
; so each note winds down like a spinning coin. Left of noon, Time makes a
; loud note slow, so each note speeds up as it fades, like a ball bouncing to
; rest. Noon is a steady tremolo. Rate and Amount are Tremolo's. The program
; outputs only the tremolo. Mix fully wet is the full effect, and less Mix
; blends steady dry signal back in.
;
; Controls
;   Control 1 (POT0)  Rate   speed in silence
;   Control 2 (POT1)  Time   how loudness bends the speed: a loud note runs up
;                            to 4 times slower (low) or faster (high), none at
;                            noon
;   Control 3 (POT2)  Amount how far the volume dips
;
; A peak follower with a 170 ms release tracks the input. Its level, from
; -36 dB to -12 dB below clipping, scales the bend from none to full. A guitar
; note fades through that range over a few seconds, and it fades by about as
; many dB each second, so the speed changes by a steady ratio each second.
; The wave is Tremolo Sine's sine at a gain of 4, a rounded square.

	equ	DEPTH_LO	0.15		; dip = DEPTH_LO + DEPTH_SPAN * Amount, 15 % to 100 %.
	equ	DEPTH_SPAN	0.85		; The bottom of the knob is a dip that is just audible on the pedal.
	equ	RATE_HZ		20
	equ	RATE_LO		0.3803		; f = RATE_HZ * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.439		; 1.1 Hz to 11 Hz, Tremolo's range
	equ	K_REL		0.99982		; peak follower release, 170 ms
	equ	LVL_C		1.0		; the bend grows over 4 / LVL_C octaves of level, 24 dB
	equ	LVL_LO		0.375		; -LVL_C * log2(level) / 16 at -36 dB, where the bend starts
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	equ	phase		REG0		; one cycle per 0.5
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	env		REG5
	equ	bend		REG6		; speed / (4 * Rate's speed)
	equ	lfo		REG7

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	env,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_SPAN
	sof	1.0,DEPTH_LO
	wrax	depth,0

	ldax	ADCL
	absa
	maxx	env,K_REL
	wrax	env,1.0

	; The level in octaves above -36 dB, over the 4 octaves up to -12 dB,
	; clipped to 0..1.
	log	LVL_C,LVL_LO
	sof	1.9999,0
	sof	1.9999,0
	skp	GEZ,loud
	clr
loud:	wrax	bend,0

	; bend = 2 ^ (4 * (Time - 0.5) * level - 2), in the EXP scale where x
	; means 2 ^ (16 x): a quarter with no level, 1/16 to 1 at full level.
	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,0.25
	sof	1.0,-0.125
	mulx	bend
	sof	1.0,-0.125
	exp	1.0,0
	wrax	bend,0

	; Rate's increment times 4 times bend.
	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	RATE_HZ/256,0
	sof	0.00390625,0
	sof	1.9999,0
	sof	1.9999,0
	mulx	bend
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
	; A gain of 4 rounds the sine toward a square. The accumulator clips at +-1.
	sof	1.9999,0
	sof	1.9999,0

	; ADCL * (1 - depth * (1 + lfo) / 2)
	sof	0.5,0.5
	mulx	depth
	sof	-1.0,0.999
	mulx	ADCL
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
