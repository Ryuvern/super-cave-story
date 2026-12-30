; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The ports of the sound chip: messages, and what the chip shows between them.
;
; Only single bytes are written to the ports, never two with one 16-bit store: on a real console that can change port 3 as well, and port 3 has the
; heads. A port that is read while the chip writes it can show a mixture, so ports 0 to 2 are read twice until equal. For an answer in port 3 once is
; enough: a mixture that looks like the answer is the answer on its way.
;
; The three routines run from work RAM and are called by all the other parts of the sound: send and send_short bring the chip one message, look
; reads its clock.
MEMORY	= 0				; kinds of messages
SONG	= 2
TAKE	= 4
GIVE	= 6
LOUD	= 8
CHIP	= 10
START	= 12
PAUSE	= 14
RESUME	= 16
READY	= $7F				; port 3 after power-on
MOST	= 189				; bytes of a message: 63 exchanges

; A message waits no longer than 20 ms, 429,545 master clocks, for the answer to its head, and no longer than that again for those to its bytes. (The
; numbers are counted from the loops below: whoever changes a loop counts anew.)
PATIENCE	= 429545 / (15 * 8)	; for its head: 15 cycles of 8 in each look
PATIENCE_MORE	= 429545 / (LOOKS * 38 + 240)	; for all its bytes together: rounds of LOOKS looks, 38 master clocks each, and the way round
LOOKS		= 9

.segment "WRAMCODE"
.a8
.i16
; send: one message to the sound chip, and the wait for its answers. Every byte and every order that the driver gets goes through here.
; In:      m_kind = MEMORY, SONG and so on; m_p0, m_p1 = its two parameters; m_n = exchanges, 0 to 63; m_from = their bytes, 3 * m_n, in one bank.
; Out:     carry set = the chip did not answer. Then the message is given up, and nobody waits.
; Changes: A, X, Y, m_budget (less by the bytes), m_wait, m_turn, m_lost, m_given_up; its own instructions, into which it writes the address of the
;          bytes.
; Keeps:   m_kind, m_p0, m_p1, m_n, m_from. (send_short: m_n = 0)
; send_short: the same for a message that is only a head.
send_short:
	stz <m_n
send:
	lda <m_lost			; It has been silent for so long that nobody asks it any more: chip_watch in main.s tries again
	cmp #SILENT_CHIP
	bcc send_head
	lda #$FF			; and this picture has no bytes left: whoever sends until they are used up would not come back
	sta <m_budget + 1
	rts				; (carry set, by the comparison)
; There are bytes: their address goes into the instructions that read them
send_head:
	lda <m_n
	beq @head
	rep #$21			; clears carry
	.a16
	and #$003F			; Three lists side by side: each exchange has a byte of each third of the message
	sta <m_wait			; (for a moment)
	lda <m_from			; The counter goes from m_n down to 1: so each list is said to begin one byte earlier
	adc <m_wait
	dec a
	sta @byte_1 + 1
	clc
	adc <m_wait
	sta @byte_2 + 1
	lda <m_budget			; (what a picture may send: see main.s)
	sec
	sbc <m_wait
	sbc <m_wait
	sbc <m_wait
	sta <m_budget
	lda <m_from
	dec a
	sta @byte_0 + 1
	sta @byte_3 + 1
	inc a				; does it begin at the beginning of a bank?
	sep #$20
	.a8
	bne @in_bank
	lda <m_from + 2
	dec a				; (@byte_0 goes on into the next bank)
	bra @set_banks
@in_bank:	lda <m_from + 2
@set_banks:	sta @byte_0 + 3
	sta @byte_3 + 3
; The head: both parameters, the kind, and behind them port 3, which says that the three others hold
@head:
	ldx #.loword(-PATIENCE)
	stx <m_wait
	lda <m_p0
	sta APUIO0
	lda <m_p1
	sta APUIO1
	lda <m_kind
	sta APUIO2
	lda <m_turn			; A head is new if this bit is another one than in the head before
	eor #$40
	sta <m_turn
	ora <m_n
	ora #$80
	sta APUIO3
@h:	cmp APUIO3			; the chip gives the head back when it has taken it
	bne @h_later
	lda <m_n
	bne @bytes
; All has arrived
@done:
	stz APUIO3
	stz <m_lost
	clc
	rts
; Not yet: m_wait counts up to 0, and then it is too late
@h_later:
	inc <m_wait
	bne @h
	inc <m_wait + 1
	bne @h
@lost:
	stz APUIO3
	inc <m_lost
	ldx m_given_up
	inx
	stx m_given_up
	sec
	rts
; The bytes, three with each exchange, from the last one down to the first; X is the number of the exchange, and the chip gives it back in port 3
@bytes:
	; The sound chip looks at port 3 again 15 of its cycles (314 master clocks) after its answer. If the next bytes stand there by then an
	; exchange takes 42 of its cycles, else 53. So nothing is wasted between the two: the ports are the direct page, the data bank is that of
	; the bytes, and the first byte is read while the chip is busy. An answer is seen at most 38 clocks after it came, and 190 clocks later the
	; next bytes stand there. But the chip looks at its clock only when it has to wait: so every eighth exchange comes too late on purpose, or
	; its steps would come up to 2.6 ms late.
	ldx <m_n			; (and m_n + 1, which 8 bits forget)
	phd
	phb
	ldy #PATIENCE_MORE		; (on the stack: it is counted down there, for all exchanges together)
	phy
	lda <m_from + 2
	pha
	plb
	pea $2100
	pld
	sep #$10
	.i8
@byte_0:
	lda f:$000000,x			; (the addresses are put in above)
@next:	sta <APUIO0
@byte_1:
	lda a:$0000,x
	sta <APUIO1
@byte_2:
	lda a:$0000,x
	sta <APUIO2
	stx <APUIO3
	txy
	dex
	beq @last
	txa
	and #7
	bne @byte_3
	jsr @late
@byte_3:
	lda f:$000000,x
	jsr @rest			; no answer comes before that: 260 clocks
	jsr @rest
	jsr @rest
@w:
.repeat LOOKS
	cpy <APUIO3
	beq @next
.endrepeat
; None of LOOKS looks has seen the answer: one round of the patience is gone. X = 0: it was the last exchange
@later:	pha
	rep #$20
	lda 2,s
	dec a
	sta 2,s
	sep #$20
	beq @given_up
	pla
	cpx #0
	bne @w
@last:	cpy <APUIO3
	bne @later
	clc
	bra @over
@given_up:
	pla
	sec
@over:	rep #$10
	.i16
	ply
	plb
	pld
	bcs :+
	jmp @done
:	jmp @lost
@late:	jsr @rest			; 440 clocks: so long that the chip waits, and looks at its clock
	jsr @rest
	jsr @rest
	jsr @rest
@rest:	rts

; look: reads what the chip shows: its clock, how long the song has had to wait, and how far it has read its strokes. The song's place (s_place)
; goes on with the clock, unless the song stands. Whoever has sent for a while calls it again before it counts in steps.
; Changes: A, o_word, o_port0, o_steps, o_waited, o_dry, o_read, o_clock, s_place.
; Keeps:   X, Y.
look:
:	lda APUIO1			; Groups that came too late: the song has waited that long. Before the clock, so that it never runs behind
	cmp APUIO1
	bne :-
	sta <o_word
:	lda APUIO0
	cmp APUIO0
	bne :-
	sta <o_word + 1
	sec
	sbc <o_port0			; steps since the last look, 0 to 255: nobody stays away for half a second
	sta <o_steps
	lda <o_word + 1
	sta <o_port0
	lda <o_word
	sec
	sbc <o_dry
	sta <o_waited
	lda <o_word
	sta <o_dry
:	lda APUIO2			; the last byte of the ring that has been read
	cmp APUIO2
	bne :-
	sta <o_read
	rep #$21			; (clears carry, too)
	.a16
	lda <o_steps
	and #$00FF
	sta <o_word
	adc <o_clock
	sta <o_clock
	lda <s_runs			; bit 7: the chip plays the song
	bit #$0080
	beq @stands
	lda <o_waited			; s_place + o_steps - o_waited
	and #$00FF
	eor #$FFFF
	sec
	adc <o_word
	clc
	adc <s_place
	sta <s_place
@stands:
	sep #$20
	.a8
	rts
