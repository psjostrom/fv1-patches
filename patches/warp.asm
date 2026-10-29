; Warp: skewed vibrato and chorus with a worn tone, modelled on the Chase Bliss
; Warped Vinyl.
;
; A plain LFO rises and falls at the same speed, so the pitch bends sharp and
; flat by the same amount. The Warped Vinyl's Warp control skews the wave, so
; it rises fast and falls slowly, and the pitch lurches one way and drifts
; back, like a warped record. This program skews its LFO the same way, rounds
; the corners, and darkens the sound with two 4.5 kHz lowpass stages. The
; program outputs only the wet signal. Mix at noon is a lurching chorus, and
; Mix fully wet is a warped vibrato.
;
; Controls
;   Control 1 (POT0)  Rate   0.1 Hz to 7.8 Hz, about 1.8 Hz at noon, like Julia
;   Control 2 (POT1)  Time   how far the fall lags behind the rise: from even
;                            (half the cycle each way) to a rise in a tenth of
;                            the cycle and a fall over the rest
;   Control 3 (POT2)  Amount delay swing, 0 to 73 % of 7 ms, squared taper
;
; The skewed wave rises as phase / a while phase < a, then falls as
; (1 - phase) / (1 - a). The divisions go through log2 and back: 1 / (16 a) =
; 2 ^ (-4 - log2 a), and four doublings make up the 16.
;
; Delay positions are in units of 1024 samples (d / 1024).

	equ	CENTRE		0.2236		; 229 samples, 7 ms, in d / 1024
	equ	DEPTH_MAX	0.729		; swing at full Amount, as a fraction of 7 ms
	equ	SKEW_MAX	0.4		; the rise shrinks from half the cycle to a tenth
	equ	RATE_LO		0.2154		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.7061		; 0.1 Hz to 7.8 Hz
	equ	K_LP		0.58		; one-pole lowpass at 4.5 kHz, twice
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	mem	bbd		420		; the longest delay is 229 * 1.73 = 396 samples

	equ	phase		REG0
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	rise		REG5		; a, the share of the cycle spent rising
	equ	fall		REG6		; 1 - a
	equ	ra		REG7		; 1 / (16 a)
	equ	rb		REG8		; 1 / (16 (1 - a))
	equ	lfo		REG9
	equ	u		REG10
	equ	tap0		REG11
	equ	diff		REG12
	equ	lpin		REG13
	equ	lpout		REG14

	skp	RUN,main
	clr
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

	; a = 0.5 - SKEW_MAX * Time, and the two scaled reciprocals.
	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,-SKEW_MAX
	sof	1.0,0.5
	wrax	rise,1.0
	log	-1.0,-0.25
	exp	1.0,0
	wrax	ra,0
	ldax	rise
	sof	-1.0,0.999
	wrax	fall,1.0
	log	-1.0,-0.25
	exp	1.0,0
	wrax	rb,0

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

	; The skewed wave, 0 to 1, from the phase stretched to 0..1.
	sof	1.9999,0
	rdax	rise,-1.0
	skp	GEZ,down
	rdax	rise,1.0
	mulx	ra
	skp	0,scale
down:	sof	-1.0,0
	rdax	fall,1.0
	mulx	rb
scale:	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0

	; From -1 to 1, then 1.5u - 0.5u^3 rounds the corners.
	sof	1.9999,-1.0
	wrax	lfo,1.0
	mulx	lfo
	sof	-0.25,0.75
	mulx	lfo
	sof	1.9999,0

	; Read position is 7 ms * (1 + depth * lfo), interpolated.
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

	rdfx	lpout,K_LP
	wrax	lpout,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
