; Rewind: what you just played plays forwards, then melts into itself
; backwards.
;
; Two grains take turns. Grain A plays forwards at normal speed from a random
; point about 63 ms behind the playhead. Halfway through A, grain B starts at
; the point A has reached and plays backwards from there while A fades out,
; so the music turns around inside a crossfade instead of at one instant.
; Halfway through B, a new grain A starts fresh from about as far back. Every
; half grain gets a random length, so the turns do not fall on a beat. Each
; grain plays with the odds that Rate sets, and a silent grain leaves a gap.
; Feedback sends the grains back into the buffer, where later grains fold
; them again. A slow wow on the output drifts the pitch a few cents, like
; tape. The program outputs only the grains. Mix at noon rocks them under the
; guitar, and Mix fully wet is the rewind alone.
;
; Controls
;   Control 1 (POT0)  Rate   the odds that a grain plays, 25 % to every grain
;   Control 2 (POT1)  Time   grain length, 70 ms to 300 ms, each half
;                            stretched or shrunk at random by up to a sixth
;                            of an octave
;   Control 3 (POT2)  Amount repeats: feedback up to 70 %
;
; A forward grain reads one fixed distance back. A backward grain starts at
; that same distance and moves two samples further back each sample, which
; plays the music in reverse at normal speed. When B starts it reads right
; next to A, so the two copies part from a point where B is still silent.
; The two grains share one phase: grain A starts when it wraps and grain B
; when it passes a quarter, so their triangle windows always sum to one.
;
; Each grain decides at its start whether it plays, from the low 16 bits of
; the shift register, which are independent of the high bits that pick its
; start point and length. Its gate is -1 to play or 0 for silence, and it
; multiplies the grain's samples, so a silent grain is silent from one window
; zero to the next. The gate inverts the grains, so the feedback and the
; output gain are negative to turn them back.
;
; The wow moves a short delay with a 0.5 Hz sine, read between samples. Its
; positions are in units of 2048 samples (d / 2048), so the sub-sample part
; sits in the low 12 bits. The wow line sits at the top of delay memory.

	equ	INC_LO		-0.7607		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Time + jitter)):
	equ	INC_SPAN	-0.1312		; 70 ms grains to 300 ms grains, 145 ms at noon
	equ	JITTER		0.0104		; a sixth of an octave, in EXP units
	equ	ODDS_LO		0.25		; odds that a grain plays: ODDS_LO + ODDS_SPAN * Rate,
	equ	ODDS_SPAN	0.76		; every grain from Rate 0.99
	equ	LAG		0.06337		; forward grains start LAG * (1 +- SCATTER) back, in seconds
	equ	SCATTER		0.3
	equ	FB_MAX		0.7
	equ	WOW_INC		64		; 0.5 Hz: 0.5 / 32768 * 0.5 * 2^23
	equ	CENTRE		0.0234375	; 48 samples, d / 2048
	equ	SWING		0.0154		; 31.5 samples either way: 5 cents at 0.5 Hz
	equ	WOWBASE		0.9921875	; the wow line's address, d / 32768
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz
	equ	WET_GAIN	1.38		; +1 dB, plus 1.8 dB for the overlap of two unrelated grains

	mem	buf		32511		; a backward grain reads up to 260 ms + 2 * 337 ms back
	mem	wow		255

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	jit		REG2
	equ	ga		REG3		; grain A's gate, -1 to play, 0 for silence
	equ	two		REG4		; two samples, d / 32768
	equ	env		REG5
	equ	rnd		REG6		; shift register, stepped every sample
	equ	offa		REG7		; where each grain reads, d / 32768
	equ	offb		REG8
	equ	tmp		REG9
	equ	wa		REG10		; grain A's window. Grain B's is 1 - wa.
	equ	wph		REG11		; wow phase, 0 to 0.5 per cycle
	equ	lfo		REG12
	equ	u		REG13		; wow read position, d / 2048
	equ	tap0		REG14
	equ	diff		REG15
	equ	lp		REG16
	equ	fb		REG17		; last output, inverted, before the output gain
	equ	gb		REG18		; grain B's gate

	skp	RUN,main
	clr
	wrax	ph,0
	wrax	fb,0
	or	0x000200
	wrax	two,0
	or	0x5a3c96
	wrax	rnd,0

	; The input and the repeats go into the buffer. The feedback turns down as
	; the output gets loud: Amount * FB_MAX * (1 - 2 * output level), never
	; below zero. The level is measured after the output gain, because grains
	; that play the same stretch twice add up to more than the average shows.
main:	ldax	fb
	absa
	sof	WET_GAIN,0
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	POT2
	sof	-FB_MAX,0
	mulx	fb
	rdax	ADCL,1.0
	wra	buf,0

	; Step the 23-bit shift register: rnd << 1, with the taps added when bit
	; 22 falls out. rnd stays in [0, 1), so it is also a uniform random number.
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

	ldax	POT1
	sof	INC_SPAN,INC_LO
	rdax	jit,1.0
	exp	1.0,0
	wrax	inc,0

	; Grain A starts when the phase wraps, at LAG * (1 + SCATTER * random),
	; and plays forwards. Grain B starts when the phase passes a quarter, where
	; A has got to, and plays backwards. Each start draws a new length for the
	; next half grain and the odds that the grain plays. The low 16 bits are
	; uniform below 2^-7, so the odds are scaled to match.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,nowrap
	wrax	ph,0
	ldax	rnd
	sof	2*SCATTER*LAG,(1-SCATTER)*LAG
	and	0x7fff00
	wrax	offa,0
	ldax	rnd
	sof	2*JITTER,-JITTER
	wrax	jit,0
	ldax	rnd
	and	0x00ffff
	rdax	POT0,-ODDS_SPAN/128
	sof	1.0,-ODDS_LO/128
	and	0x800000
	wrax	ga,0
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	offa
	wrax	offb,0
	ldax	rnd
	sof	2*JITTER,-JITTER
	wrax	jit,0
	ldax	rnd
	and	0x00ffff
	rdax	POT0,-ODDS_SPAN/128
	sof	1.0,-ODDS_LO/128
	and	0x800000
	wrax	gb,0

nob:	ldax	offb
	rdax	two,1.0
	wrax	offb,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	gb
	wrax	tmp,0
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	wrax	wa,0
	ldax	offa
	wrax	ADDR_PTR,0
	rmpa	1.0
	mulx	ga
	rdax	tmp,-1.0
	mulx	wa
	rdax	tmp,1.0				; -(B + wa * (A - B))
	wra	wow,0

	; Wow: a sine, t * (1.5 - 0.5 t^2) from a triangle t.
	or	WOW_INC
	rdax	wph,1.0
	and	0x3fffff
	wrax	wph,1.0
	sof	1.0,-0.25
	absa
	sof	1.9999,0
	sof	1.9999,-0.5
	sof	1.9999,0
	wrax	lfo,1.0
	mulx	lfo
	sof	-0.25,0.75
	mulx	lfo
	sof	2*SWING,CENTRE

	; Read the wow line between two samples.
	wrax	u,0.0625
	sof	1.0,WOWBASE
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tap0,0
	ldax	u
	sof	0.0625,WOWBASE
	rdax	two,0.5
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

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,-WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
