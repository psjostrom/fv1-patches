; Julia Square: Julia with a rounded square LFO, a shape the Walrus Audio
; Julia offers besides sine and triangle.
;
; A delay-based chorus bends the pitch only while the delay moves. A square
; wave holds the delay still, so the pitch rests at normal, then swoops as the
; delay flips to its other side and rests again. Mixed with the dry signal,
; the two resting delays give two different chorus colours that trade places
; each half-cycle. The triangle is scaled by 3 and clipped, so each half-cycle
; rests for two thirds and moves for one third, and the cubic rounds the
; corners. Everything else is Julia, including the knob ranges.
;
; The Julia blends dry, chorus and vibrato with its D-C-V knob. The Arachnid's
; analog Mix knob does the same job when this program outputs only the wet
; signal. Mix fully dry is bypass, Mix at noon is chorus, and Mix fully wet is
; vibrato. The program therefore never mixes in dry signal itself.
;
; Controls
;   Control 1 (POT0)  Rate   0.1 Hz to 7.8 Hz, about 1.8 Hz at noon
;   Control 2 (POT1)  X      centre delay, 1 ms to 11.8 ms, 6.4 ms at noon
;   Control 3 (POT2)  Amount delay swing, 0 to 73 % of the centre delay, squared taper
;
; A BBD sets its delay with a clock. An LFO swings the clock by a percentage,
; so the delay swings by the same percentage of its length. Amount scales with
; X here for the same reason, so turning X up detunes more at the same
; Amount.
;
; Fs is 32768 Hz. Delay positions are fractions of the 32768-sample delay
; memory, which is the format ADDR_PTR takes. At this Fs that fraction is
; also the delay in seconds.

	equ	LAG_MIN		1/1024		; 32 samples, 0.98 ms
	equ	LAG_SPAN	0.010846	; noon is 6.4 ms, the centre delay of an EHX Small Clone
	equ	DEPTH_MAX	0.729		; swing at full Amount, as a fraction of the centre delay
	equ	RATE_LO		0.2154		; (0.1 Hz / 10 Hz) ^ (1/3)
	equ	RATE_SPAN	0.7061		; full Rate gives 10 Hz * (RATE_LO + RATE_SPAN) ^ 3 = 7.8 Hz
	equ	K_LP		0.784		; one-pole lowpass at 8 kHz, like a BBD's filters
	equ	K_POT		0.0005		; 60 ms knob smoothing, so knob steps do not blip the pitch
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level by ear

	mem	bbd		700		; the longest delay is 388 * 1.729 = 671 samples

	equ	phase		REG0		; LFO phase, 0 to 0.5 per cycle
	equ	ratep		REG1
	equ	depthp		REG2		; smoothed Amount knob
	equ	lagp		REG3		; smoothed X knob
	equ	depth		REG4
	equ	lag		REG5		; centre delay
	equ	lfo		REG6
	equ	raddr		REG7		; read position
	equ	tap0		REG8
	equ	tap1		REG9
	equ	nfrac		REG10		; minus the sub-sample part of raddr
	equ	onesmp		REG11		; one sample in ADDR_PTR units
	equ	lpin		REG12
	equ	lpout		REG13

	; Start the smoothed knobs at their real positions, so switching to
	; this program does not sweep the delay.
	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	wrax	phase,0
	ldax	POT2
	wrax	depthp,0
	ldax	POT1
	wrax	lagp,0

main:	ldax	ADCL
	rdfx	lpin,K_LP
	wrax	lpin,1.0
	wra	bbd,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,1.0
	mulx	depthp
	sof	DEPTH_MAX,0
	wrax	depth,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,1.0
	sof	LAG_SPAN,LAG_MIN
	wrax	lag,0

	; Phase step per sample is f / 65536, and
	; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3.
	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	sof	0.0390625,0			; 0.0390625 * 0.00390625 = 10 / 65536
	sof	0.00390625,0
	rdax	phase,1.0
	and	0x3fffff			; wraps the phase at 0.5
	wrax	phase,1.0

	; Triangle from -1 to 1, times 3 and clipped at +-1, then 1.5u - 0.5u^3
	; rounds the corners.
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	sof	1.9999,0
	sof	1.5,0
	wrax	lfo,1.0
	mulx	lfo
	sof	-0.25,0.75
	mulx	lfo
	sof	1.9999,0

	; Read position is lag * (1 + depth * lfo).
	mulx	depth
	mulx	lag
	rdax	lag,1.0
	wrax	raddr,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	raddr
	rdax	onesmp,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap1,0

	; ADDR_PTR ignores the low 8 bits of raddr, which hold the sub-sample
	; part. Fifteen doublings move those bits up to a fraction from 0 to 1.
	; An odd count of -2.0 steps keeps every step exact and leaves it negative.
	ldax	raddr
	and	0x0000ff
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	sof	-2.0,0
	wrax	nfrac,0

	; tap0 + frac * (tap1 - tap0)
	ldax	tap1
	rdax	tap0,-1.0
	mulx	nfrac
	sof	-1.0,0
	rdax	tap0,1.0

	rdfx	lpout,K_LP
	wrax	lpout,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
