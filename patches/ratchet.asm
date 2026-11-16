; Ratchet: a tremolo whose beats roll now and then, like a drum machine's
; ratchets.
;
; Tremolo Sine pulses once per cycle. At the start of each cycle, Ratchet may
; roll instead: the cycle plays two, three or four quick pulses in place of
; one, or skips its pulse and stays down. Time sets the odds. A roll always
; fills exactly one cycle, so the beat never drifts. Every cycle and every
; pulse starts and ends with the volume down, so a roll never clicks. Rate
; and Amount are Tremolo's. The program outputs only the tremolo. Mix fully
; wet is the full effect, and less Mix blends steady dry signal back in.
;
; Controls
;   Control 1 (POT0)  Rate   pulse speed
;   Control 2 (POT1)  Time   odds a cycle rolls, Time squared: never, 1 in 4
;                            at noon, every cycle at full
;   Control 3 (POT2)  Amount how far the volume dips
;
; A roll is two, three or four pulses or a rest, with equal odds. The LFO
; reads the phase times n, wrapped, where n is the number of pulses, so a
; rest reads phase 0 all cycle, where the volume is down. The wave is Tremolo
; Sine's sine at a gain of 4, a rounded square.

	equ	DEPTH_LO	0.15		; dip = DEPTH_LO + DEPTH_SPAN * Amount, 15 % to 100 %.
	equ	DEPTH_SPAN	0.85		; The bottom of the knob is a dip that is just audible on the pedal.
	equ	RATE_HZ		20
	equ	RATE_LO		0.3803		; f = RATE_HZ * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.439		; 1.1 Hz to 11 Hz, Tremolo's range
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	equ	phase		REG0		; one cycle per 0.5
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	rnd		REG5		; free shift register
	equ	mult		REG6		; pulses this cycle / 4
	equ	lfo		REG7

	skp	RUN,main
	clr
	wrax	phase,0
	sof	0,0.25
	wrax	mult,0
	or	0x5a3c96
	wrax	rnd,0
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
	wrax	lagp,0

	; Step the 23-bit shift register every sample: x << 1, with the taps added
	; when bit 22 falls out. Thousands of steps lie between two cycles, so one
	; cycle's draw says nothing about the next.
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

	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	RATE_HZ/256,0
	sof	0.00390625,0
	rdax	phase,1.0
	wrax	phase,1.0
	sof	1.0,-0.5
	skp	NEG,wave
	wrax	phase,0

	; A new cycle rolls when rnd < Time squared. Bits 14 and 13, far below
	; the bits that decide the odds, pick 2, 3 or 4 pulses or a rest.
	ldax	lagp
	mulx	lagp
	sof	-1.0,0
	rdax	rnd,1.0
	skp	GEZ,plain
	ldax	rnd
	and	0x006000
	skp	ZRO,n2
	sof	1.0,-0.0009765625
	skp	ZRO,n3
	sof	1.0,-0.0009765625
	skp	ZRO,n4
	clr
	skp	0,setm
n2:	sof	0,0.5
	skp	0,setm
n3:	sof	0,0.75
	skp	0,setm
n4:	sof	0,0.999
	skp	0,setm
plain:	sof	0,0.25
setm:	wrax	mult,0

	; The LFO reads the phase times n, wrapped at 0.5: the phase times n / 4,
	; doubled and wrapped twice.
wave:	ldax	phase
	mulx	mult
	sof	1.9999,0
	and	0x3fffff
	sof	1.9999,0
	and	0x3fffff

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
