; Packet Loss: your guitar as a broken network stream, with bursts of lost
; packets that stutter or drop out, modelled on Goodhertz Lossy's packet
; loss.
;
; The guitar passes in packets. At each packet a burst of loss may start,
; with the odds that Rate sets. A burst lasts one packet or many: each lost
; packet is followed by another with the odds that Amount sets. A burst
; either repeats the last packet that got through, again and again, so the
; guitar sticks and buzzes like a stream that stalls, or drops out to
; silence. Three bursts in four repeat and one in four drops out. Between
; bursts the guitar passes clean, without delay. Each repeat fades in and
; out over 1 ms, so the stutter is hard but does not click. The program
; outputs the broken stream, so set Mix fully wet. Mix at noon lays the
; stutters over the clean guitar.
;
; Controls
;   Control 1 (POT0)  Rate   loss: the odds that a burst starts at a packet,
;                            Rate squared times 1/2: 1 in 8 at noon, 1 in 2
;                            at full
;   Control 2 (POT1)  Time   packet length, 10 ms to 120 ms, exponential
;   Control 3 (POT2)  Amount burst length: the odds that a burst goes on for
;                            another packet, none to 9 in 10
;
; The k-th repeat of a burst reads the packet before the burst, k packets
; back. A burst that would read more than 0.95 s back ends.

	equ	P_LO		-0.4152		; packet = 2 ^ (16 * (P_LO + P_SPAN * Time)) seconds:
	equ	P_SPAN		0.2240		; 10 ms to 120 ms, 35 ms at noon
	equ	CONT_MAX	0.9
	equ	OMAX		0.95
	equ	F		0.625		; fades: min(1, 1024 c), 1 ms
	equ	K_XF		0.03		; 1 ms crossfade between the guitar and a burst

	mem	buf		32000

	equ	one		REG0		; one sample, d / 32768
	equ	rnd		REG1		; shift register, stepped every sample
	equ	P		REG2		; packet length, whole samples
	equ	c		REG3		; samples left in the packet
	equ	bad		REG4		; 1 in a burst, else 0
	equ	bs		REG5		; bad, smoothed
	equ	rep		REG6		; 1 when the burst repeats, 0 when it drops out
	equ	off		REG7		; where the repeat reads, d / 32768
	equ	tmp		REG8
	equ	w		REG9

	skp	RUN,main
	or	0x000100
	wrax	one,0
	or	0x5a3c96
	wrax	rnd,0

main:	ldax	ADCL
	wra	buf,0

	; Step the 23-bit shift register: rnd << 1, with the taps added when bit
	; 22 falls out.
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
	sof	P_SPAN,P_LO
	exp	1.0,0
	and	0x7fff00
	wrax	P,0

	; At each packet end: in a burst, bits 22 to 16 of rnd decide whether it
	; goes on; out of one, bits 15 to 9 decide whether one starts and bits 8
	; and 7 whether it repeats.
	ldax	c
	rdax	one,-1.0
	wrax	c,1.0
	skp	GEZ,play
	ldax	P
	wrax	c,0
	ldax	bad
	skp	ZRO,start
	ldax	rnd
	and	0x7f0000
	rdax	POT2,-CONT_MAX
	skp	GEZ,stop
	ldax	off
	rdax	P,1.0
	wrax	off,1.0
	sof	1.0,-OMAX
	skp	NEG,play
stop:	clr
	wrax	bad,0
	skp	0,play
start:	ldax	POT0
	mulx	POT0
	wrax	tmp,0
	ldax	rnd
	and	0x00fe00
	rdax	tmp,-0.00390625			; u - r^2 / 2, on a scale of 2^-7
	skp	GEZ,play
	sof	0,0.999
	wrax	bad,0
	ldax	P
	wrax	off,0
	ldax	rnd
	and	0x000180
	skp	ZRO,drop
	sof	0,0.999
drop:	wrax	rep,0

	; A repeat, with 1 ms fades, crossfaded with the guitar.
play:	ldax	bad
	rdfx	bs,K_XF
	wrax	bs,0
	ldax	off
	wrax	ADDR_PTR,0
	rmpa	1.0
	wrax	tmp,0
	ldax	c
	log	1.0,F
	exp	1.0,0
	wrax	w,0
	ldax	P
	rdax	c,-1.0
	log	1.0,F
	exp	1.0,0
	mulx	w
	mulx	rep
	mulx	tmp
	rdax	ADCL,-1.0
	mulx	bs
	rdax	ADCL,1.0			; guitar + bs (repeat - guitar)
	wrax	DACL,0
