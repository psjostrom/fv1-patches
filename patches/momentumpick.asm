; Momentum Pick: a tremolo whose speed jumps at each pick and glides back.
;
; Momentum bends the speed by the input level, so the bend depends on how hot
; the guitar reaches the chip. Momentum Pick bends it by how far the level
; jumps above what was ringing, so a quiet guitar bends as far as a loud one.
; Each pick bends the speed away from Rate, and the speed glides back to Rate
; within about a second. Right of noon, Time makes a pick fast, so each pick
; winds down like a spinning coin. Left of noon, Time makes a pick slow, so
; the speed rises back like a ball bouncing to rest. Noon is a steady
; tremolo. Rate and Amount are Tremolo's. The program outputs only the
; tremolo. Mix fully wet is the full effect, and less Mix blends steady dry
; signal back in.
;
; Controls
;   Control 1 (POT0)  Rate   speed between picks
;   Control 2 (POT1)  Time   how a pick bends the speed: up to 4 times slower
;                            (low) or faster (high), none at noon
;   Control 3 (POT2)  Amount how far the volume dips
;
; A peak follower with a 170 ms release tracks the input, and a 1 s average
; follows the peak follower. The jump is the peak level over the average. A
; 2 dB jump bends nothing, and a 14 dB jump bends fully. On a pluck that
; fades 7 dB a second, the speed is back at Rate 0.9 s after the pick, at any
; level. The wave is Tremolo
; Sine's sine at a gain of 4, a rounded square.

	equ	DEPTH_LO	0.15		; dip = DEPTH_LO + DEPTH_SPAN * Amount, 15 % to 100 %.
	equ	DEPTH_SPAN	0.85		; The bottom of the knob is a dip that is just audible on the pedal.
	equ	RATE_HZ		20
	equ	RATE_LO		0.3803		; f = RATE_HZ * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.439		; 1.1 Hz to 11 Hz, Tremolo's range
	equ	K_REL		0.99982		; peak follower release, 170 ms
	equ	K_AVG		1/16384		; the smallest RDFX coefficient, a 1 s average at half rate
	equ	JUMP_LO		0.0208		; log2(10 ^ (2 / 20)) / 16, a 2 dB jump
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
	equ	avg		REG8
	equ	tick		REG9		; 0 and 0.5 on alternate samples

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	env,0
	wrax	avg,0
	wrax	tick,0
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
	wrax	env,0

	; The average steps on every other sample, which doubles the longest time
	; constant one RDFX can give.
	ldax	tick
	sof	-1.0,0.5
	wrax	tick,1.0
	skp	ZRO,jump
	ldax	env
	rdfx	avg,K_AVG
	wrax	avg,0

	; The jump in octaves, less 2 dB, over the 2 octaves up to 14 dB, clipped
	; to 0..1. bend holds log2(avg) / 16 until it is written.
jump:	ldax	avg
	log	1.0,0
	wrax	bend,0
	ldax	env
	log	1.0,0
	rdax	bend,-1.0
	sof	1.0,-JUMP_LO
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	skp	GEZ,loud
	clr
loud:	wrax	bend,0

	; bend = 2 ^ (4 * (Time - 0.5) * jump - 2), in the EXP scale where x
	; means 2 ^ (16 x): a quarter with no jump, 1/16 to 1 at a full jump.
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
