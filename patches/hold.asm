; Hold: an auto-freeze. When you stop playing, the last moment keeps playing
; as a pad.
;
; While you play, the input goes into a one-second loop, and two grains replay
; scattered slices from just behind the playhead: a light cloud that follows
; you. The program compares your level with its recent peak. Once your playing
; falls below half that peak, recording stops. The loop keeps its last second,
; and the grains keep scattering over the moment before the stop, so that
; moment holds as a pad. A note louder than half the peak starts recording
; again with a 30 ms crossfade, and the pad lets go. A held pad fades at the
; rate Amount sets. Silence and hum below about -60 dB never restart recording,
; so the pad holds through a pause. The program outputs only the cloud. Mix at
; noon lays the pad under the guitar, and Mix fully wet is the pad alone.
;
; Controls
;   Control 1 (POT0)  Rate   grain length, 400 ms down to 50 ms
;   Control 2 (POT1)  Time   how much of the moment before the stop the
;                            grains scatter over, 40 ms to 550 ms, exponential
;   Control 3 (POT2)  Amount how long the pad lasts: it fades with a time
;                            constant of 2 s, 8 s at noon, and holds for good
;                            at full
;
; The level is a 15 ms average of the input. The peak follows the level up at
; once and falls back with an 8 s time constant, which is slower than a
; ringing chord dies away, so a chord freezes while it is still full.
; Recording runs while level > peak / 2 + FLOOR. FLOOR sits far below soft
; single notes and swells, which reach the FV-1 well under full scale.
;
; The loop is the whole delay memory, 32768 samples, read and rewritten in
; place, so a frozen loop keeps every sample unchanged. A frozen moment moves
; one sample further back every sample. agem counts the time since the stop
; minus one second, and holds at minus one second while recording. A new grain
; starts agem + len + scatter back, which the AND wraps into the loop: one
; grain length plus up to Time before the stop, so a grain ends before the
; stop.

	equ	LEN_LO		-0.0826		; grain = 2 ^ (16 * (LEN_LO + LEN_SPAN * Rate)) seconds:
	equ	LEN_SPAN	-0.1875		; 400 ms down to 50 ms, 141 ms at noon
	equ	WIN_LO		-0.2902		; scatter = 2 ^ (16 * (WIN_LO + WIN_SPAN * Time)) seconds:
	equ	WIN_SPAN	0.2363		; 40 ms to 550 ms, 148 ms at noon
	equ	FLOOR		0.0009765625	; -60 dB, the smallest SOF offset
	equ	K_ENV		0.002		; 15 ms level
	equ	K_REC		0.001		; 30 ms crossfade
	equ	WET_GAIN	1.35		; +1 dB, plus 1.6 dB for the overlap of two unrelated grains

	mem	buf		32767		; the whole delay memory

	equ	pha		REG0		; grain phases, 0 to 0.5 per grain
	equ	phb		REG1
	equ	inc		REG2
	equ	len		REG3		; grain length, d / 32768
	equ	win		REG4		; how far the grain starts scatter, d / 32768
	equ	rnd		REG5		; shift register, stepped every sample
	equ	tmp		REG6
	equ	env		REG7		; input level
	equ	pk		REG8		; its recent peak
	equ	rec		REG9		; 1 while recording, 0 while frozen, smoothed
	equ	agem		REG10		; time since the stop minus one second, d / 32768
	equ	onesmp		REG11		; one sample, d / 32768
	equ	fade		REG12		; the pad's level
	equ	offa		REG13		; where each grain reads, whole samples
	equ	offb		REG14
	equ	sum		REG15

	skp	RUN,main
	clr
	wrax	pha,0
	wrax	pk,0
	wrax	fade,0				; silent until something is recorded
	or	0x000100
	wrax	onesmp,0
	or	0x5a3c96
	wrax	rnd,0
	or	0x200000
	wrax	phb,0				; grain B starts half a grain later

main:	ldax	ADCL
	absa
	rdfx	env,K_ENV
	wrax	env,0
	ldax	pk
	sof	-0.0078125,0
	sof	0.00048828125,0			; -pk * 2^-18
	rdax	pk,1.0
	maxx	env,1.0
	wrax	pk,0

	; Record while level > peak / 2 + FLOOR. While frozen, agem counts up and
	; the OR wraps it from 0 back to minus one second.
	ldax	env
	rdax	pk,-0.5
	sof	1.0,-FLOOR
	skp	NEG,frz
	clr
	or	0x800000
	wrax	agem,0
	or	0x7fffff
	skp	0,smooth
frz:	ldax	agem
	rdax	onesmp,1.0
	or	0x800000
	wrax	agem,0
smooth:	rdfx	rec,K_REC
	wrax	rec,0

	; The loop: old + rec * (input - old), read and written in place.
	rda	buf,-1.0
	rdax	ADCL,1.0
	mulx	rec
	rda	buf,1.0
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

	; The grain length, and the phase step 0.5 / length = 2 ^ (16 * (-1 - x)).
	ldax	POT0
	sof	LEN_SPAN,LEN_LO
	wrax	tmp,1.0
	exp	1.0,0
	wrax	len,0
	ldax	tmp
	sof	-1.0,-1.0
	exp	1.0,0
	wrax	inc,0

	ldax	POT1
	sof	WIN_SPAN,WIN_LO
	exp	1.0,0
	wrax	win,0

	; fade = max(fade * (1 - 2^-16 * (1 - Amount)^2), rec). The product is
	; negative, so truncation still takes at least one step off a small fade.
	ldax	POT2
	sof	-1.0,0.999
	skp	GEZ,dok
	clr
dok:	wrax	tmp,1.0
	mulx	tmp
	sof	-0.0078125,0
	sof	0.001953125,0
	mulx	fade
	rdax	fade,1.0
	maxx	rec,1.0
	wrax	fade,0

	; Grain A. A new grain starts agem + len + scatter * random back.
	ldax	pha
	rdax	inc,1.0
	wrax	pha,1.0
	sof	1.0,-0.5
	skp	NEG,runa
	wrax	pha,0
	ldax	rnd
	mulx	win
	rdax	len,1.0
	rdax	agem,1.0
	and	0x7fff00
	wrax	offa,0
runa:	ldax	offa
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	pha
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	mulx	tmp
	wrax	sum,0

	; Grain B, half a grain later.
	ldax	phb
	rdax	inc,1.0
	wrax	phb,1.0
	sof	1.0,-0.5
	skp	NEG,runb
	wrax	phb,0
	ldax	rnd
	mulx	win
	rdax	len,1.0
	rdax	agem,1.0
	and	0x7fff00
	wrax	offb,0
runb:	ldax	offb
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	phb
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999
	mulx	tmp
	rdax	sum,1.0

	mulx	fade
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
