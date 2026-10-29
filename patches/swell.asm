; Swell: notes that bloom in without a pick attack, with a slow shimmer.
;
; An auto-swell watches your picking. Each new note resets the volume to zero
; and lets it rise again, so every note fades in like a bowed string or a
; volume pedal. A Julia-style chorus voice adds a slow shimmer to the swell.
; The program outputs only the swelled signal, so use Mix fully wet. Below
; full, the dry pick attack comes back through the Arachnid's analog dry.
;
; Controls
;   Control 1 (POT0)  Rate   shimmer speed, 0.1 Hz to 5 Hz
;   Control 2 (POT1)  Time   how long a note takes to bloom, 60 ms to 2 s
;   Control 3 (POT2)  Amount shimmer depth, up to 30 % of a 6 ms delay
;
; A note starts when a fast envelope (3 ms) jumps above twice a slow envelope
; (100 ms). The swell holds at zero while the fast envelope stays that high,
; about 70 ms, which covers the pick attack. It then rises as
; gain = 1 - e^(-t / Time), and the program plays gain squared, which starts
; gentler, the way a bowed note does.
;
; Delay positions are in units of 1024 samples (d / 1024).

	equ	CENTRE		0.192		; 197 samples, 6 ms, in d / 1024
	equ	DEPTH_MAX	0.3		; shimmer swing at full Amount, as a fraction of 6 ms
	equ	BLOOM_LO	-0.684		; rise k = 2 ^ (16 * (BLOOM_LO + BLOOM_SPAN * Time)):
	equ	BLOOM_SPAN	-0.316		; 60 ms to 2 s, the slowest the EXP scale reaches
	equ	K_FAST		0.01		; 3 ms envelope
	equ	K_SLOW		0.0003		; 100 ms envelope
	equ	FLOOR		0.01		; ignore jumps below this level, about -40 dB
	equ	RATE_LO		0.2154		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.578		; 0.1 Hz to 5 Hz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	mem	bbd		300

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	kbloom		REG5
	equ	fast		REG6		; envelopes of the input
	equ	slow		REG7
	equ	gain		REG8		; the swell, 0 to 1
	equ	lfo		REG9
	equ	u		REG10
	equ	tap0		REG11
	equ	diff		REG12

	skp	RUN,main
	clr
	wrax	phase,0
	wrax	gain,0
	wrax	fast,0
	wrax	slow,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
	wra	bbd,0

	; Envelopes, and a new note when the fast one passes twice the slow one.
	ldax	ADCL
	absa
	rdfx	fast,K_FAST
	wrax	fast,1.0
	rdfx	slow,K_SLOW
	wrax	slow,-2.0
	rdax	fast,1.0
	sof	1.0,-FLOOR
	skp	NEG,rise
	clr
	wrax	gain,0

	; The swell rises towards 1 at kbloom per sample.
rise:	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,BLOOM_SPAN
	sof	1.0,BLOOM_LO
	exp	1.0,0
	wrax	kbloom,0
	clr
	sof	0,0.999
	rdax	gain,-1.0
	mulx	kbloom
	rdax	gain,1.0
	wrax	gain,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,DEPTH_MAX
	wrax	depth,0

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

	; Read position is 6 ms * (1 + depth * lfo), interpolated.
	mulx	depth
	sof	CENTRE,CENTRE
	wrax	u,0.03125
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	1.0,0.0009765625
	sof	0.03125,0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x001fff
	log	1.0,0.625
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0

	; Play the shimmer at gain squared.
	mulx	gain
	mulx	gain
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
