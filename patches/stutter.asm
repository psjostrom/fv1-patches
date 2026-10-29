; Stutter: Scramble through a dark echo. A tremolo whose pulses come loose in
; time, chopping your playing and its repeats.
;
; The input goes into an echo whose repeats pass through two diffusers and a
; dark lowpass, so each repeat smears and darkens. One voice plays that echo
; in pulses, each faded in and out by a triangle, so with no Amount it is a
; plain full-depth tremolo with no repeats. As Amount rises, the repeats grow,
; and more pulses play a slice from a random point back within the echo time
; instead of the present, at normal speed and pitch. When you stop, the
; pulses keep chopping the repeats as they fade. The program outputs only the
; pulses. Mix sets the depth: noon is a half-depth tremolo, and fully wet is
; full depth.
;
; Controls
;   Control 1 (POT0)  Rate   tremolo speed, 1 Hz to 12 Hz, exponential
;   Control 2 (POT1)  Time   echo time, 150 ms at 7:00, 350 ms at noon and
;                            950 ms at full, exponential. A pulse from the
;                            past reaches from 50 ms back to the echo time.
;   Control 3 (POT2)  Amount the odds that a pulse comes from the past, from
;                            none to every pulse, half at noon, and the
;                            repeats: feedback up to 70 %
;
; A present pulse reads one sample back. A pulse from the past reads a fixed
; distance back for its whole length, so it plays forwards at normal speed.
; Where it starts and whether it comes from the past come from different bits
; of one random number, so the two choices do not follow each other. Time is
; smoothed, so turning it glides the echo instead of stepping it.

	equ	INC_LO		-1.0		; phase step = 2 ^ (16 * (INC_LO + INC_SPAN * Rate)):
	equ	INC_SPAN	0.2241		; 1 Hz to 12 Hz, 3.5 Hz at noon
	equ	R_LO		-0.2076		; reach = 2 ^ (16 * (R_LO + R_SPAN * Time)) seconds:
	equ	R_SPAN		0.1981		; 100 ms to 900 ms, 300 ms at noon
	equ	NEAR		0.05		; a pulse from the past starts at least 50 ms back
	equ	FB_MAX		0.7
	equ	K_AP		0.6		; diffuser allpass coefficient
	equ	K_LP		0.5		; one-pole lowpass at 3.6 kHz on the repeats
	equ	K_POT		0.0005		; 60 ms knob smoothing
	equ	WET_GAIN	1.122		; +1 dB, so the pulses peak at the dry level

	mem	buf		31500		; the echo and the pulses read up to 50 ms + 900 ms back
	mem	ap1		223
	mem	ap2		379

	equ	ph		REG0		; pulse phase, 0 to 0.5 per pulse
	equ	inc		REG1
	equ	rnd		REG2		; shift register, stepped every sample
	equ	off		REG3		; read point, d / 32768
	equ	reach		REG4		; the echo time less NEAR, d / 32768
	equ	tmp		REG5
	equ	env		REG6
	equ	lp		REG7		; the repeats, lowpassed
	equ	lagp		REG8
	equ	fbk		REG9		; the feedback gain

	; The chip zeroes every register when a program loads. The first pulse
	; reads one sample back, like every present pulse.
	skp	RUN,main
	or	0x000100
	wrax	off,0
	or	0x5a3c96
	wrax	rnd,0

	; The feedback turns down as the repeats get loud: Amount * FB_MAX *
	; (1 - 2 * level), never below zero.
main:	ldax	lp
	absa
	rdfx	env,0.002
	wrax	env,-2.0
	sof	1.0,0.999
	skp	GEZ,fbok
	clr
fbok:	mulx	POT2
	sof	FB_MAX,0
	wrax	fbk,0

	; The echo reads NEAR + reach back. The input and the diffused, darkened
	; repeats go into the buffer.
	ldax	POT1
	rdfx	lagp,K_POT
	wrax	lagp,R_SPAN
	sof	1.0,R_LO
	exp	1.0,0
	wrax	reach,1.0
	sof	1.0,NEAR
	and	0x7fff00
	wrax	ADDR_PTR,0
	rmpa	1.0
	rdfx	lp,K_LP
	wrax	lp,1.0
	mulx	fbk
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

	ldax	ph
	rdax	inc,1.0
	wrax	ph,1.0
	sof	1.0,-0.5
	skp	NEG,play
	wrax	ph,0

	; A new pulse. Bits 15 to 9 are uniform below 2^-7, so the odds are
	; scaled to match. The top bits pick where a pulse from the past starts.
	ldax	rnd
	and	0x00fe00
	rdax	POT2,-1/128
	skp	GEZ,now
	ldax	rnd
	mulx	reach
	sof	1.0,NEAR
	and	0x7fff00
	skp	0,pick
now:	clr
	or	0x000100
pick:	wrax	off,0

play:	ldax	off
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	ph
	sof	1.9999,-0.5
	absa
	sof	-1.9999,0.999			; triangle window, 1 - |4 phase - 1|
	mulx	tmp
	sof	WET_GAIN,0
	wrax	DACL,1.0
	wrax	DACR,0
