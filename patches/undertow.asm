; Undertow: Backwash's reversed grain cloud, which sinks while you play new
; notes and rises when you hold a note or stop.
;
; Two grains take turns replaying slices of the last second backwards, as in
; Backwash, each from a random point 150 ms to 350 ms behind the playhead.
; Each grain plays with the odds that Amount sets and otherwise stays silent,
; so the cloud runs from sparse swells to an unbroken cloud. X feeds the
; cloud back through two diffusers, so the reversed swells smear into a wash.
; Each new note pushes the cloud down within 40 ms, and the harder the note
; starts, the further the cloud sinks, up to 20 dB. It stays down for 445 ms.
; Then it rises back over about half a second. While you keep playing new
; notes, the guitar sits on top with the cloud far under it. When you hold a
; note or stop, the cloud comes up around it. The cloud keeps forming while it
; is down, so it rises full. The program outputs only the cloud. Mix at noon
; floats it under the guitar, and Mix fully wet is the cloud alone.
;
; Controls
;   Control 1 (POT0)  Rate   grain length, 300 ms at 7:00 to 72 ms at full,
;                            exponential
;   Control 2 (POT1)  X      wash: feedback up to 90 %
;   Control 3 (POT2)  Amount density: the odds that a grain plays, from
;                            half to every grain, 3 in 4 at noon
;
; A new note is the input's 15 ms level rising 2 dB above its 100 ms level
; and above -60 dB. The program compares their logarithms, so the jump is a
; ratio. A jump of 2 dB does not move the cloud, 3.5 dB sinks it halfway and
; 5 dB sinks it fully, so a pick sinks it but a level that wavers, like a
; chorused note, barely moves it. Each new note restarts a count of the hold.
; While the hold runs, the cloud stays at the deepest dip since the hold
; began. cnt holds minus the samples left, in units of 2^-14, so a full count
; is half a second.
;
; A grain starts at its scattered point and moves two samples further back
; each sample, which plays the stretch before that point in reverse at normal
; speed. The two grains share one phase: grain A starts when it wraps and
; grain B when it passes a quarter, so their triangle windows always sum to
; one. Each grain decides at its start whether it plays. A silent grain sets
; its read point to zero, and a read point of zero skips the read, so the
; grain adds nothing from one window zero to the next. The low 16 bits of
; the random number decide, and the top bits pick the start point, so the
; two choices do not follow each other.

	equ	INC_LO		-0.8916		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Rate)):
	equ	INC_SPAN	0.12964		; 300 ms grains at 7:00 to 72 ms grains at full, 147 ms at noon
	equ	NEAR		0.15		; grains start 150 ms back,
	equ	SPREAD		0.2		; up to 350 ms back
	equ	H_FULL		0x8e0800	; the hold, minus 14588 samples, 445 ms, in units of 2^-14
	equ	J_LO		0.0208		; 2 dB, in 16ths of an octave
	equ	FLOOR		0.0009765625	; -60 dB, the smallest SOF offset
	equ	DEPTH		0.9		; -20 dB while down
	equ	K_LEV		0.002		; 15 ms level
	equ	K_SLOW		0.0003		; 100 ms level
	equ	K_DOWN		0.000763	; 40 ms
	equ	K_UP		0.000183	; 170 ms
	equ	FB_MAX		0.9
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.6		; one-pole lowpass at 5 kHz
	equ	WET_GAIN	1.35

	mem	buf		31907		; a grain reads up to 350 ms + 2 * 300 ms back
	mem	ap1		223
	mem	ap2		379

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	g		REG2		; -1 if a grain that starts now plays, else 0
	equ	two		REG3		; two samples, d / 32768, and one count
	equ	env		REG4
	equ	rnd		REG5		; shift register, stepped every sample
	equ	offa		REG6		; where each grain reads, d / 32768, 0 if silent
	equ	offb		REG7
	equ	lev		REG8		; input level
	equ	slow		REG9		; the level, slower
	equ	tmp		REG10
	equ	wa		REG11		; grain A's window. Grain B's is 1 - wa.
	equ	cnt		REG12		; minus the hold left
	equ	duck		REG13		; how far the cloud is down, 0 to 1, smoothed
	equ	gain		REG14		; 1 - DEPTH * duck
	equ	held		REG15		; the deepest dip since the hold began
	equ	lp		REG17
	equ	fb		REG18		; last cloud, before the output gain

	; The chip zeroes every register when a program loads, so only the
	; constants and the seed need setting.
	skp	RUN,main
	or	0x000200
	wrax	two,0
	or	0x5a3c96
	wrax	rnd,0

	; The input and the diffused cloud go into the buffer. The feedback turns
	; down as the cloud gets loud: X * FB_MAX * (1 - 2 * output level),
	; never below zero.
main:	ldax	fb
	absa
	sof	WET_GAIN,0
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	POT1
	sof	FB_MAX,0
	mulx	fb
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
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

	ldax	POT0
	sof	INC_SPAN,INC_LO
	exp	1.0,0
	wrax	inc,0

	; Bits 15 to 0 of rnd are uniform below 2^-7. A grain that starts now
	; plays when they fall below (1/2 + 0.51 * Amount) / 128, so every grain
	; plays from Amount 0.99.
	ldax	rnd
	and	0x00ffff
	rdax	POT2,-0.51/128
	sof	1.0,-0.5/128
	and	0x800000
	wrax	g,0

	; A new note restarts the hold and sinks the cloud by its jump, while the
	; hold runs. Once it has run out, the cloud comes back up. A note during
	; the rise holds the cloud where it is or sinks it further, so the cloud
	; never rises faster than the rise.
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

	; Grain A starts when the phase wraps, 150 ms to 350 ms back. A silent
	; grain gets a read point of zero.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,nowrap
	wrax	ph,0
	ldax	g
	skp	ZRO,aoff
	ldax	rnd
	sof	SPREAD,NEAR
	and	0x7fff00
aoff:	wrax	offa,0

	; Grain B starts when the phase passes a quarter.
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	g
	skp	ZRO,boff
	ldax	rnd
	sof	SPREAD,NEAR
	and	0x7fff00
boff:	wrax	offb,0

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
	ldax	offa
	skp	ZRO,aout
	rdax	two,1.0
	wrax	offa,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
aout:	rdax	tmp,-1.0
	mulx	wa
	rdax	tmp,1.0				; B + wa * (A - B)

	; The feedback takes the cloud before the duck, so it keeps forming.
	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	mulx	gain
	wrax	DACL,1.0
	wrax	DACR,0
