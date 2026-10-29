; Melt: each note comes out clean, then melts into a vibrato while it rings.
;
; The Julia's D-C-V knob blends dry, chorus and vibrato. This program turns
; that knob with your playing. A new note starts dry. While the note rings,
; the output crossfades into a Julia-style vibrato, passing through a chorus
; on the way, so held notes and chords melt as they fade. The next new note
; snaps back to dry within about 20 ms. The program outputs only this signal.
; Mix fully wet is the whole effect. Mix at noon keeps the dry guitar under
; it, so the melt only reaches a chorus.
;
; Controls
;   Control 1 (POT0)  Rate   wobble speed, 0.1 Hz to 7.8 Hz, about 1.8 Hz at
;                            noon, as on Julia
;   Control 2 (POT1)  Time   how fast a note melts: half melted 0.25 s to 4 s
;                            after the note starts, 1 s at noon, exponential
;   Control 3 (POT2)  Amount delay swing at full melt, 0 to 73 % of the 6.8 ms
;                            centre delay, squared taper, as on Julia
;
; A new note is the input's 15 ms level rising 2 dB above its 100 ms level
; and above -60 dB, as in Undertow. A jump of 2 dB does not move the melt,
; 3.5 dB un-melts halfway and 5 dB fully, so a pick un-melts it but a level
; that wavers barely moves it. clean holds how dry the output is. A new note
; raises it to the jump, and it then falls through two one-pole stages, so
; the melt starts slowly, speeds up and settles. A 10 ms smoother takes the
; steps out of the crossfade.
;
; The vibrato is Julia Sine's voice with Time fixed: an 8 kHz lowpass, a delay
; swung by a sine, read between two samples, and a second 8 kHz lowpass.
; RMPA ignores the low 8 bits of ADDR_PTR, and fifteen exact doublings scale
; those bits up to a fraction.

	equ	LAG		7/1024		; centre delay, 224 samples, 6.8 ms
	equ	DEPTH_MAX	0.729		; swing at full Amount, as a fraction of LAG
	equ	RATE_LO		0.2154		; f = 10 Hz * (RATE_LO + RATE_SPAN * Rate) ^ 3
	equ	RATE_SPAN	0.7061
	equ	M_LO		-0.7033		; melt step k = 2 ^ (16 * (M_LO + M_SPAN * Time)) / 2:
	equ	M_SPAN		-0.25		; half melted after 1.678 / (k * Fs), 0.25 s to 4 s
	equ	J_LO		0.0208		; 2 dB, in 16ths of an octave
	equ	FLOOR		0.0009765625	; -60 dB, the smallest SOF offset
	equ	K_LEV		0.002		; 15 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_FADE		0.003		; 10 ms crossfade smoother
	equ	K_LP		0.784		; one-pole lowpass at 8 kHz, like a BBD's filters
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB matches the Arachnid's dry level by ear

	mem	bbd		400		; the longest delay is 224 * 1.729 = 387 samples

	equ	phase		REG0		; LFO phase, 0 to 0.5 per cycle
	equ	ratep		REG1
	equ	depthp		REG2		; smoothed Amount knob
	equ	depth		REG3		; swing, d / 32768
	equ	lfo		REG4
	equ	pos		REG5		; read position, d / 32768
	equ	fr		REG6		; minus the sub-sample part of pos, 0 to -1
	equ	tmp		REG7
	equ	one		REG8		; one sample, 1 / 32768
	equ	lpin		REG9
	equ	lpout		REG10		; the vibrato
	equ	lev		REG11		; input level
	equ	slow		REG12		; the level, slower
	equ	k		REG13		; melt step
	equ	u1		REG14		; first stage of clean
	equ	u2		REG15		; clean, 1 at a new note, falling to 0
	equ	clean		REG16		; u2, smoothed

	; Start the smoothed Amount at its real position, so switching to this
	; program does not sweep the delay.
	skp	RUN,main
	or	0x000100
	wrax	one,0
	ldax	POT2
	wrax	depthp,0

main:	ldax	ADCL
	rdfx	lpin,K_LP
	wrax	lpin,1.0
	wra	bbd,0

	ldax	POT2
	rdfx	depthp,K_POT
	wrax	depthp,1.0
	mulx	depthp
	sof	DEPTH_MAX*LAG,0
	wrax	depth,0

	; Phase step per sample is f / 65536.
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

	; Triangle from -1 to 1, then 1.5u - 0.5u^3 rounds it into a sine.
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

	; Read at LAG + depth * lfo, between two samples.
	mulx	depth
	sof	1.0,LAG
	wrax	pos,1.0
	wrax	ADDR_PTR,1.0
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
	sof	-2.0,0				; x -32768
	wrax	fr,0
	rmpa	1.0
	wrax	tmp,0				; the sample at pos
	ldax	pos
	rdax	one,1.0
	wrax	ADDR_PTR,0
	rmpa	-1.0				; minus the sample one further back
	rdax	tmp,1.0
	mulx	fr
	rdax	tmp,1.0
	rdfx	lpout,K_LP
	wrax	lpout,0

	; A new note raises clean to the size of its jump.
	ldax	ADCL
	absa
	rdfx	lev,K_LEV
	wrax	lev,1.0
	rdfx	slow,K_SLOW
	wrax	slow,1.0
	sof	1.0,FLOOR
	log	-1.0,0
	wrax	tmp,0
	ldax	lev
	log	1.0,-J_LO
	rdax	tmp,1.0				; the jump past 2 dB
	skp	NEG,melt
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0			; x 32, so 3 dB past is 1, and it clips there
	wrax	tmp,1.0
	maxx	u1,1.0
	wrax	u1,0
	ldax	tmp
	maxx	u2,1.0
	wrax	u2,0

	; u1 falls towards 0, and u2 follows u1.
melt:	ldax	POT1
	sof	M_SPAN,M_LO
	exp	1.0,0
	sof	0.5,0
	wrax	k,0
	ldax	u1
	mulx	k
	sof	-1.0,0
	rdax	u1,1.0
	wrax	u1,1.0
	rdax	u2,-1.0
	mulx	k
	rdax	u2,1.0
	wrax	u2,1.0
	rdfx	clean,K_FADE
	wrax	clean,0

	; vibrato + clean * (dry - vibrato)
	ldax	ADCL
	rdax	lpout,-1.0
	mulx	clean
	rdax	lpout,1.0
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
