; Dissolve: lo-fi crumble, modelled on the OBNE Parting's Dissolve.
;
; Two things wear the sound down. A sample-and-hold lowers the sample rate, so
; the sound turns grainy and gains metallic overtones. A tick clock with ticks
; as long as Time sets gives every tick a chance to drop out, and a dropout
; mutes the sound for that tick with 3 ms fades. The program outputs only the
; crumbled sound, so use Mix fully wet for the full effect. Mix at noon keeps
; the dry signal under it, and the dropouts become dips.
;
; Controls
;   Control 1 (POT0)  Rate   how often it drops out: none, 17 % of ticks at
;                            noon, 70 % at full
;   Control 2 (POT1)  Time   tick length, so dropout length, 20 ms to 400 ms,
;                            exponential
;   Control 3 (POT2)  Amount how crushed: the sample rate falls from 32 kHz to
;                            1.5 kHz, exponential
;
; The dropouts come from a 24-bit Galois shift register, stepped every sample.

	equ	DEC_LO		-0.0625		; hold step = 2 ^ (16 * (DEC_LO + DEC_SPAN * Amount)):
	equ	DEC_SPAN	-0.2779		; 0.5, a new sample every sample, to 1.5 kHz
	equ	TICK_LO		-0.6475		; tick step = 2 ^ (16 * (TICK_LO + TICK_SPAN * Time)):
	equ	TICK_SPAN	-0.2701		; 20 ms ticks to 400 ms ticks
	equ	CHANCE_MAX	0.7
	equ	K_FADE		0.01		; 3 ms dropout fades
	equ	K_LP		0.68		; one-pole lowpass at 6 kHz takes the harshest edge off
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	equ	dph		REG0		; sample-and-hold clock, 0 to 0.5 per sample taken
	equ	tph		REG1		; tick clock, 0 to 0.5 per tick
	equ	depthp		REG2
	equ	lagp		REG3
	equ	hold		REG4		; the held sample
	equ	gate		REG5		; 0 during a dropout, 1 otherwise, faded
	equ	target		REG6
	equ	chance		REG7
	equ	rnd		REG8		; shift register
	equ	tmp		REG9
	equ	lp		REG10

	skp	RUN,main
	clr
	or	0x5a3c96
	wrax	rnd,0
	wrax	dph,0
	wrax	tph,0
	sof	0,0.999
	wrax	gate,1.0
	wrax	target,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

	; Sample and hold: take a new sample each time the clock wraps.
main:	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEC_SPAN
	sof	1.0,DEC_LO
	exp	1.0,0
	rdax	dph,1.0
	wrax	dph,1.0
	sof	1.0,-0.5
	skp	NEG,held
	wrax	dph,0
	ldax	ADCL
	wrax	hold,0

	; Step the shift register every sample, so the ticks read unrelated
	; values: rnd << 1, with the taps added when the sign bit falls out.
held:	ldax	rnd
	and	0x3fffff
	wrax	tmp,1.0
	rdax	tmp,1.0
	wrax	tmp,0
	ldax	rnd
	and	0x400000
	skp	ZRO,nob22
	ldax	tmp
	or	0x800000
	wrax	tmp,0
nob22:	ldax	rnd
	skp	GEZ,nob23
	ldax	tmp
	xor	0xc20001
	wrax	tmp,0
nob23:	ldax	tmp
	wrax	rnd,0

	; Odds of a dropout per tick: Rate^2 * CHANCE_MAX.
	ldax	POT0
	mulx	POT0
	sof	CHANCE_MAX,0
	wrax	chance,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,TICK_SPAN
	sof	1.0,TICK_LO
	exp	1.0,0
	rdax	tph,1.0
	wrax	tph,1.0
	sof	1.0,-0.5
	skp	NEG,fade
	wrax	tph,0

	; Tick: drop out with the given odds.
	ldax	rnd
	and	0x7fffff
	rdax	chance,-1.0
	skp	NEG,drop
	sof	0,0.999
	wrax	target,0
	skp	0,fade
drop:	clr
	wrax	target,0

	; The gate glides to its target over about 3 ms.
fade:	ldax	target
	rdax	gate,-1.0
	sof	K_FADE,0
	rdax	gate,1.0
	wrax	gate,0

	ldax	hold
	rdfx	lp,K_LP
	wrax	lp,1.0
	mulx	gate
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
