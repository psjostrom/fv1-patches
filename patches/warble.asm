; Warble: random pitch drift, modelled on the Fairfield Circuitry Shallow Water.
;
; A periodic LFO repeats, and the ear learns the cycle. Like the Shallow
; Water, this program picks random delay targets at random intervals and
; glides to each through two smoothing filters, so the pitch wanders like a
; worn tape. The Shallow Water's Damp knob sets the glide. Here the glide
; follows Rate, and its lowpass gate is left out.
; The program outputs only the wet signal. Mix at noon is a seasick chorus, and
; Mix fully wet is a drifting vibrato.
;
; Controls
;   Control 1 (POT0)  Rate   how often the drift picks a new target, on average
;   Control 2 (POT1)  X      centre delay, 2 ms to 24 ms
;   Control 3 (POT2)  Amount delay swing, up to 70 % of the centre delay
;
; The random targets come from a 24-bit Galois shift register. The FV-1 has
; no shift instruction, so a doubling and two masks do the shift. Each tick
; also restarts the clock at a random phase, so the next tick comes after
; half to all of a period.
;
; Delay positions are in units of 2048 samples (d / 2048), so the sub-sample
; part of a position sits in its low 12 bits. ADDR_PTR takes d / 32768.

	equ	LAG_MIN		0.03125		; 64 samples, 2 ms
	equ	LAG_SPAN	0.3525		; full X is 786 samples, 24 ms
	equ	DEPTH_MAX	0.7		; swing at full Amount, as a fraction of the centre delay
	equ	RATE_LO		0.171		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.623		; 0.05 Hz to 5 Hz
	equ	K_LP		0.784		; one-pole lowpass at 8 kHz
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level

	mem	bbd		1400		; the longest delay is 786 * 1.7 = 1336 samples

	equ	phase		REG0		; target clock phase, 0 to 0.5 per tick
	equ	ratep		REG1
	equ	depthp		REG2
	equ	lagp		REG3
	equ	depth		REG4
	equ	lag		REG5
	equ	rnd		REG6		; shift register, also the held target
	equ	tmp		REG7
	equ	r3		REG8		; ratep cubed
	equ	kglide		REG9		; glide filter coefficient
	equ	s1		REG10
	equ	s2		REG11
	equ	u		REG12
	equ	tap0		REG13
	equ	diff		REG14
	equ	lpin		REG15
	equ	lpout		REG16
	equ	onesmp		REG17		; one sample in ADDR_PTR units

	skp	RUN,main
	clr
	or	0x000100
	wrax	onesmp,0
	or	0x5a3c96
	wrax	rnd,0
	wrax	phase,0
	wrax	s1,0
	wrax	s2,0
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
	wrax	depthp,DEPTH_MAX
	wrax	depth,0

	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,1.0
	sof	LAG_SPAN,LAG_MIN
	wrax	lag,0

	; The clock phase steps f / 65536 per sample. Each wrap at 0.5 is a tick.
	ldax	POT0
	sof	RATE_SPAN,RATE_LO
	wrax	ratep,1.0
	mulx	ratep
	mulx	ratep
	wrax	r3,0.0390625
	sof	0.00390625,0
	rdax	phase,1.0
	wrax	phase,1.0
	sof	1.0,-0.5
	skp	NEG,glide

	; Tick: step the shift register. rnd << 1 keeps bits 0-21 doubled, bit 22
	; moves to the sign bit, and a set sign bit before the shift adds the taps.
	ldax	rnd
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
	wrax	rnd,1.0
	and	0x1fffff
	wrax	phase,0

	; Two glide filters at 1.5 times the tick rate: k = 3 pi f / 32768.
glide:	ldax	r3
	sof	0.0536,0
	sof	0.0536,0
	wrax	kglide,0
	ldax	rnd
	rdax	s1,-1.0
	mulx	kglide
	rdax	s1,1.0
	wrax	s1,1.0
	rdax	s2,-1.0
	mulx	kglide
	rdax	s2,1.0
	wrax	s2,1.0

	; Read position is lag * (1 + depth * drift), interpolated between samples.
	mulx	depth
	mulx	lag
	rdax	lag,1.0
	wrax	u,0.0625
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	0.0625,0
	rdax	onesmp,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tap0,-1.0
	wrax	diff,0
	ldax	u
	and	0x000fff			; sub-sample part, times 2^-11
	log	1.0,0.6875			; times 2^11
	exp	1.0,0
	mulx	diff
	rdax	tap0,1.0

	rdfx	lpout,K_LP
	wrax	lpout,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
