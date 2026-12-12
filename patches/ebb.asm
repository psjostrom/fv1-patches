; Ebb: Rewind's turning grains, which sink while you play new notes and rock
; back up when you hold a note or stop.
;
; Two grains take turns, as in Rewind. Grain A plays forwards at normal speed
; from a random point about 63 ms behind the playhead. Halfway through A,
; grain B starts at the point A has reached and plays backwards from there
; while A fades out, so the music turns around inside a crossfade. Every half
; grain gets a random length, so the turns do not fall on a beat. Each grain
; plays with the odds that Rate sets and otherwise stays silent, so the turns
; run from sparse to constant. Feedback sends the grains back into the buffer,
; where later grains fold them again. Each new note pushes the grains down
; within 40 ms, as in Undertow, and the harder the note starts, the further
; they sink, up to 20 dB. They stay down for 445 ms, then rise back over about
; half a second. The grains keep forming while they are down, so they rise
; full. The program outputs only the grains. Mix at noon rocks them under the
; guitar, and Mix fully wet is the grains alone.
;
; Controls
;   Control 1 (POT0)  Rate   density: the odds that a grain plays, from
;                            1 in 4 to every grain, 5 in 8 at noon
;   Control 2 (POT1)  Time   grain length, 70 ms to 300 ms, exponential,
;                            each half stretched or shrunk at random by up
;                            to a sixth of an octave
;   Control 3 (POT2)  Amount repeats: feedback up to 70 %
;
; A forward grain reads one fixed distance back. A backward grain starts at
; that same distance and moves two samples further back each sample, which
; plays the music in reverse at normal speed. The two grains share one phase:
; grain A starts when it wraps and grain B when it passes a quarter, so their
; triangle windows always sum to one. Each grain decides at its start whether
; it plays. A silent grain A sets ga to zero, and a silent grain B sets its
; read point to zero. Either zero skips the read, so the grain adds nothing
; from one window zero to the next. Grain B still starts where a silent
; grain A would have got to. The low 16 bits of the random number decide,
; and the top bits pick the start point and the length, so the choices do
; not follow each other.
;
; A new note is the input's 15 ms level rising 2 dB above its 100 ms level
; and above -60 dB. The program compares their logarithms, so the jump is a
; ratio. A jump of 2 dB does not move the grains, 3.5 dB sinks them halfway
; and 5 dB sinks them fully, so a pick sinks them but a level that wavers,
; like a chorused note, barely moves them. Each new note restarts a count of
; the hold. While the hold runs, the grains stay at the deepest dip since the
; hold began. cnt holds minus the samples left, in units of 2^-14, so a full
; count is half a second.

	equ	INC_LO		-0.7598		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Time + jitter)):
	equ	INC_SPAN	-0.13245	; 70 ms grains to 300 ms grains, 145 ms at noon
	equ	JITTER		0.0104		; a sixth of an octave, in EXP units
	equ	LAG		0.063		; forward grains start 63 ms back,
	equ	SCATTER		0.3		; scattered by up to 30 %
	equ	H_FULL		0x8e0800	; the hold, minus 14588 samples, 445 ms, in units of 2^-14
	equ	J_LO		0.0208		; 2 dB, in 16ths of an octave
	equ	FLOOR		0.0009765625	; -60 dB, the smallest SOF offset
	equ	DEPTH		0.9		; -20 dB at the deepest
	equ	K_LEV		0.002		; 15 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_DOWN		0.000763	; 40 ms
	equ	K_UP		0.000183	; 170 ms
	equ	FB_MAX		0.7
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz
	equ	WET_GAIN	1.38		; +1 dB, plus 1.8 dB for the overlap of two unrelated grains

	mem	buf		25000		; a backward grain reads up to 82 ms + 2 * 337 ms back

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	jit		REG2
	equ	two		REG3		; two samples, d / 32768, and one count
	equ	env		REG4
	equ	rnd		REG5		; shift register, stepped every sample
	equ	offa		REG6		; where each grain reads, d / 32768. offb is 0 if B is silent.
	equ	offb		REG7
	equ	tmp		REG8
	equ	wa		REG9		; grain A's window. Grain B's is 1 - wa.
	equ	lp		REG10
	equ	fb		REG11		; last output, before the output gain
	equ	g		REG12		; -1 if a grain that starts now plays, else 0
	equ	lev		REG13		; input level
	equ	slow		REG14		; the level, slower
	equ	cnt		REG15		; minus the hold left
	equ	duck		REG16		; how far the grains are down, 0 to 1, smoothed
	equ	gain		REG17		; 1 - DEPTH * duck
	equ	held		REG18		; the deepest dip since the hold began
	equ	ga		REG19		; -1 while grain A plays, 0 while it is silent

	; The chip zeroes every register when a program loads, so only the
	; constants and the seed need setting.
	skp	RUN,main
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
	sof	FB_MAX,0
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

	; Bits 15 to 0 of rnd are uniform below 2^-7. A grain that starts now
	; plays when they fall below (1/4 + 0.76 * Rate) / 128, so every grain
	; plays from Rate 0.99.
	ldax	rnd
	and	0x00ffff
	rdax	POT0,-0.76/128
	sof	1.0,-0.25/128
	and	0x800000
	wrax	g,0

	; A new note restarts the hold and sinks the grains by its jump, while
	; the hold runs. Once it has run out, the grains come back up. A note
	; during the rise holds the grains where they are or sinks them further,
	; so they never rise faster than the rise.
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
	skp	NEG,count
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0
	sof	1.9999,0			; x 32, so 3 dB past is 1, and it clips there
	maxx	held,1.0
	maxx	duck,1.0
	wrax	held,0
	or	H_FULL
	skp	0,hold
count:	ldax	cnt
	skp	ZRO,up
	rdax	two,1.0
hold:	wrax	cnt,0
	ldax	held
	rdfx	duck,K_DOWN
	wrax	duck,1.0
	skp	0,level
up:	wrax	held,0				; ACC is 0
	rdfx	duck,K_UP
	wrax	duck,1.0
level:	sof	-DEPTH,0.999
	wrax	gain,0

	; Grain A starts when the phase wraps, at LAG * (1 + scatter * random),
	; and plays forwards. Grain B starts when the phase passes a quarter, where
	; A has got to, and plays backwards. Each start draws whether the grain
	; plays and a new length for the next half grain.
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
	ldax	g
	wrax	ga,0
	ldax	rnd
	sof	2*JITTER,-JITTER
	wrax	jit,0
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	g
	skp	ZRO,boff
	ldax	offa
boff:	wrax	offb,0
	ldax	rnd
	sof	2*JITTER,-JITTER
	wrax	jit,0

nob:	ldax	offb
	skp	ZRO,bout
	rdax	two,1.0
	wrax	offb,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
bout:	wrax	tmp,0
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	wrax	wa,0
	ldax	ga
	skp	ZRO,aout
	ldax	offa
	wrax	ADDR_PTR,0
	rmpa	1.0
aout:	rdax	tmp,-1.0
	mulx	wa
	rdax	tmp,1.0				; B + wa * (A - B)

	; The feedback takes the grains before the duck, so they keep forming.
	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	mulx	gain
	wrax	DACL,1.0
	wrax	DACR,0
