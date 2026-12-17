; Parting: random catches in an echo whose clock jumps an octave up or down,
; modelled on the OBNE Parting's Chance and Glitch knobs.
;
; The input passes a gate before it enters the echo. A slice clock ticks every
; half echo time. At each tick the gate opens for one slice with the odds
; that Amount sets, so only random pieces of your playing are caught. Two
; grains read the echo. At each tick the clock may also jump, with the odds
; that X sets.
; A jumped grain reads at double speed, an octave up, or at half speed, an
; octave down, 50/50. The echo feeds back through two diffusers and a dark
; lowpass, so the catches repeat and smear, and a jumped repeat that feeds back
; can jump again. The program outputs only the echo. Mix at noon layers the
; catches over the guitar. Mix fully wet is the catches alone, silent until
; something is caught.
;
; Controls
;   Control 1 (POT0)  Rate   echo time, 640 ms at 7:00 to 100 ms at full,
;                            exponential
;   Control 2 (POT1)  X      glitch: the odds that the clock jumps at a tick,
;                            X squared times 1/2: 1 in 8 at noon, 1 in 2 at
;                            full
;   Control 3 (POT2)  Amount chance: the odds that a slice is caught, Amount
;                            squared: 1 in 4 at noon, every slice at full
;
; A grain is half the echo time D long. A normal grain reads D back. An
; octave-up grain starts D + D / 2 back and moves one sample nearer each
; sample, so it reads two samples per sample and ends at D. An octave-down
; grain starts D back and moves half a sample further back each sample, so it
; plays each sample twice, and the lowpass smooths the steps. The two grains
; share one phase: grain A starts when it wraps and grain B when it passes a
; quarter, so their triangle windows always sum to one. Grain A sets the clock
; at each tick, and grain B takes the same clock half a grain later.

	equ	D_LO		-0.2076		; D = 2 ^ (16 * (D_LO + D_SPAN * (1 - Rate))) seconds:
	equ	D_SPAN		0.1674		; 640 ms at 7:00 to 100 ms at full, 253 ms at noon
	equ	GLITCH_MAX	0.5
	equ	FEEDBACK	0.6
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.5		; one-pole lowpass at 3.6 kHz
	equ	K_GATE		0.006		; 5 ms gate fades
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.09		; +1 dB with every slice caught, where the fixed repeats add level

	mem	buf		31500		; an octave-up grain reads up to 1.5 * 640 ms back
	mem	ap1		223
	mem	ap2		379

	equ	ph		REG0		; grain phase, 0 to 0.5 per grain
	equ	inc		REG1
	equ	dly		REG2		; D, an even number of samples, d / 32768
	equ	lagp		REG4
	equ	env		REG5
	equ	rnd		REG6		; shift register, stepped every sample
	equ	tmp		REG7
	equ	chance		REG8
	equ	godds		REG9		; odds that the clock jumps
	equ	catch		REG10		; 1 while the current slice is caught
	equ	gate		REG11		; catch, smoothed
	equ	offa		REG12		; where each grain reads, d / 32768
	equ	offb		REG13
	equ	stpa		REG14		; how far each read moves back per sample
	equ	stpb		REG15
	equ	kq		REG16		; the clock's step, set at each tick
	equ	s0		REG17		; the clock's start point
	equ	wa		REG18		; grain A's window. Grain B's is 1 - wa.
	equ	lp		REG19
	equ	fb		REG20		; last echo, before the output gain

	skp	RUN,main
	clr
	wrax	ph,0
	wrax	stpa,0
	wrax	fb,0
	or	0x5a3c96
	wrax	rnd,0

main:	ldax	catch
	rdfx	gate,K_GATE
	wrax	gate,0
	ldax	ADCL
	mulx	gate
	wrax	tmp,0

	; The gated input and the diffused echo go into the buffer. The feedback
	; turns down as the echo gets loud: FEEDBACK * (1 - 2 * output level),
	; never below zero.
	ldax	fb
	absa
	sof	WET_GAIN,0
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	sof	FEEDBACK,0
	mulx	fb
	rda	ap1#,K_AP
	wrap	ap1,-K_AP
	rda	ap2#,K_AP
	wrap	ap2,-K_AP
	rdax	tmp,1.0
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
	mulx	POT1
	sof	GLITCH_MAX,0
	wrax	godds,0
	ldax	POT2
	mulx	POT2
	wrax	chance,0

	; The echo time, and the phase step for a grain of D / 2:
	; 0.5 / (D / 2) = 2 ^ (16 * (-1 - x + 1/16)).
	ldax	POT0
	xor	0x7fffff			; 1 - Rate, so the echo gets shorter clockwise
	rdfx	lagp,K_POT
	wrax	lagp,D_SPAN
	sof	1.0,D_LO
	wrax	tmp,1.0
	exp	1.0,0
	and	0x7ffe00
	wrax	dly,0
	ldax	tmp
	sof	-1.0,-0.9375
	exp	1.0,0
	wrax	inc,0

	; Grain A starts when the phase wraps, and the clock may jump.
	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,nowrap
	wrax	ph,0
	ldax	rnd
	rdax	godds,-1.0
	skp	GEZ,norm
	ldax	rnd
	and	0x000100			; a low bit picks up or down
	skp	ZRO,down
	clr
	or	0xffff00			; up: one sample nearer each sample
	wrax	kq,0
	ldax	dly
	sof	1.5,0				; D + D / 2
	skp	0,setq
down:	clr
	or	0x000080			; down: half a sample further back each sample
	wrax	kq,0
	ldax	dly
	skp	0,setq
norm:	clr
	wrax	kq,0
	ldax	dly
setq:	wrax	s0,1.0
	wrax	offa,0
	ldax	kq
	wrax	stpa,0

	; Grain B starts when the phase passes a quarter, on the same clock. The
	; slice clock ticks here too, and bits 15 to 9, uniform below 2^-7, decide
	; the catch.
nowrap:	ldax	ph
	sof	1.0,-0.25
	skp	NEG,nob
	rdax	inc,-1.0
	skp	GEZ,nob
	ldax	s0
	wrax	offb,0
	ldax	kq
	wrax	stpb,0
	ldax	rnd
	and	0x00fe00
	rdax	chance,-0.0078125
	and	0x800000
	sof	-1.0,0
	wrax	catch,0

nob:	ldax	offb
	rdax	stpb,1.0
	wrax	offb,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	wrax	wa,0
	ldax	offa
	rdax	stpa,1.0
	wrax	offa,1.0
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdax	tmp,-1.0
	mulx	wa
	rdax	tmp,1.0				; B + wa * (A - B)

	rdfx	lp,K_LP
	wrax	lp,1.0
	wrax	fb,WET_GAIN
	wrax	DACL,1.0
	wrax	DACR,0
