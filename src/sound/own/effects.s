; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Sound effects: which of them are heard, on which of the eight voices, and the ring through which a recording comes out of the ROM.
;
; Everything about one picture is settled first, then it is sent.
;
; Costs of a voice: 0 to 4 it is silent, 5 silent with a note soon, 6 and 7 a tail or a second singer, 8 to 13 it sounds, 14 bass and drums, 15 the
; tune.
;
; The way of an effect: ask puts it into q_ask; effects_settle sees to its samples (pieces_there in rooms.s), chooses slot and voice for it (settle,
; seconds) and tells the chip (takes). From then on it stands in a slot until slots_over or slot_give clears that. A recording also has the ring in
; the sound memory: ring_new begins it, blocks_to fills it, and the ring_xxx say when.
; Registers: A8, X16 on the way in and out, D = sound_page, data bank 0, unless a head says something else: inside the choice X and Y have 8 bits.

; A row of EFFECT_TABLE
E_FLAGS		= 0			; F_xxx
E_NEED		= 1			; need x 12
E_VOLUME	= 2			; of the first voice, of the second
E_STEPS		= 4			; 2: from its first order to its end
E_BODY		= 6			; 2: from here on it gives way to a note
E_SCORE		= 8			; 2: where it lies in the sound memory. A recording: how many blocks it has
E_ROM		= 10			; 3: a recording's blocks
E_PAIR		= 10			; 2: instead of E_SCORE if it has two voices: the first one's score
E_PAIR_SECOND	= 12			; 1: ... and so many bytes behind that the second one's
E_LOUD		= 13			; 2: one byte for each 16 steps
E_SECOND_STEPS	= 15			; 1: of the second voice, / 16
F_RECORDING	= $01
F_ENDLESS	= $02
F_UNCUT		= $04
F_PAIR		= $08
F_NOISE		= $10
F_THERE		= $80

; The four slots. Their fields are pairs of bytes or words, so that one index, 0, 2, 4 or 6, does for all; the chip's number is half of it.
sl_fx		= slots			; SFX_n, 0 = free
sl_voice	= slots + 1
sl_of		= slots + 8		; NO_SLOT, or for a second voice the slot of its first one
sl_flags	= slots + 9		; E_FLAGS
sl_late		= slots + 16		; 1 = the chip has been told that it gives way to the next note
sl_need		= slots + 17
sl_first	= slots + 24		; clock at its first order. Until the chip has answered: anything
sl_end		= slots + 32		; clock at which it is over. Until the chip has answered: its length
sl_body		= slots + 40
sl_loud		= slots + 48		; address of its loudness
sl_last		= slots + 56		; the last step that has a loudness

ASKED_LATER	= $FF			; in q_ask: its samples are not there yet

; The limits of the choice
SOUNDING	= 14			; the first two effects may have a voice that costs so much now
THIRD_NOW	= 7			; a third one: now, and as long as its body lasts
THIRD_WORST	= 11
MOVES		= 12			; it leaves its voice if that gets something that costs so much
SECOND_WORST	= 4
TAKEN_LATE	= 6			; from this cost on a sound has to fall silent first

RING_E		= $FC34			; the ring for recordings
RING_BLOCKS	= 108
BLOCK_BYTES	= 9
FIRST_BLOCKS	= 12			; so many are there before the key goes down: 9 ms
SOON_BLOCKS	= 24			; ... so many right behind its TAKE, before those of others: 18 ms. Three TAKEs and the vertical blank can
					; take 8 ms together, and a recording that runs into the guard is not heard at all
NEXT_BLOCKS	= 36			; ... and so many behind all of them: 27 ms. They go in small messages: the first block of a message is
					; whole only when its last byte has come
SMALL_BLOCKS	= 12
BLOCKS_AHEAD	= 80			; 30 ms and what a late picture needs; never over what still sounds
BLOCKS_LOW	= 44			; fewer than these are too few to begin other work with: two pictures
BLOCKS_END	= 68			; ... and fewer than these to end a picture's work with: that took more than half a picture
BLOCKS_PACKET	= 28			; ... and fewer than these to begin the three effects of one more packet with
MESSAGE_BLOCKS	= 20
LOOP_PICTURES	= 16			; how often an endless sound is asked for again, if it has lost its voice or could have a better one

.segment "CODE"
.a8
.i16

; ---------------------------------------------------------------- slots

.segment "WRAMCODE"
; slots_over: effects that have come to their end are forgotten; the chip has let them go by itself, only a recording knows no end.
; Changes: A, X, Y, the slots; behind a recording p_ended and what send changes.
slots_over:
	ldx #6
@slot:
	lda sl_fx,x
	beq @next
	lda sl_flags,x
	and #F_ENDLESS
	bne @next
	rep #$20
	.a16
	lda <o_clock
	sec
	sbc sl_end,x
	sep #$20			; (keeps the sign)
	.a8
	bmi @next
	lda sl_flags,x
	and #F_RECORDING
	beq :+
	jsr slot_give
	bra @next
:	stz sl_fx,x
@next:
	dex
	dex
	bpl @slot
	rts

.segment "CODE"
; slot_give: the effect of slot X ends now. Its voice still reads its sample for up to 2 steps: p_ended.
; In:      X = slot, 0, 2, 4 or 6.
; Changes: A, Y, sl_fx, p_ended, m_p0, m_p1, m_kind, m_n and what send changes.
; Keeps:   X.
slot_give:
	stz sl_fx,x
	ldy <o_clock
	sty p_ended
	stz <m_p1
; slot_say: tells the chip that slot X ends. In: m_p1 = 0: now, 1: when the next note of its voice begins. Changes as slot_give, but nothing in the
; slot. Keeps X
slot_say:
	phx
	txa
	lsr a
	sta <m_p0
	lda #GIVE
	sta <m_kind
	jsr send_short
	plx
	rts

.segment "WRAMCODE"
; tails: an effect that has fallen to its tail gives way to the next note of its voice, a second voice does so from its beginning. The chip sees to
; that by itself, to the step: it is told once.
; Changes: A, X, Y, sl_late, m_p0, m_p1, m_kind, m_n and what send changes.
tails:
	ldx #6
@slot:
	lda sl_fx,x
	beq @next
	lda sl_late,x
	bne @next
	lda sl_of,x
	bpl @now
	lda sl_flags,x
	and #F_UNCUT | F_ENDLESS
	bne @next
	rep #$20
	.a16
	lda <o_clock
	sec
	sbc sl_first,x
	sec
	sbc sl_body,x
	sep #$20
	.a8
	bmi @next
@now:
	inc sl_late,x
	lda #1
	sta <m_p1
	jsr slot_say
@next:
	dex
	dex
	bpl @slot
	rts

.segment "CODE"
; effect_stop: one effect ends, whether it sounds or still waits for its samples; if it does neither, nothing happens.
; In:      r_music = SFX_n. Only this byte is looked at.
; Changes: A, X, Y, held_fx and what slot_give changes.
effect_stop:
	ldx #6
@slot:
	lda sl_fx,x
	beq @next
	cmp <r_music
	bne @next
	jsr slot_give
@next:
	dex
	dex
	bpl @slot
	ldx #ASKED - 1			; one that waits for its samples
@one_waits:	lda held_fx,x
	cmp <r_music
	bne @other_one
	stz held_fx,x
@other_one:	dex
	bpl @one_waits
	rts

; effects_stop: all effects end, also those that wait. An endless one is asked for again in this picture if it is still wanted.
; Changes: A, X, Y, held_fx, q_ask, s_loop and what slot_give changes.
effects_stop:
	ldx #6
@slot:
	lda sl_fx,x
	beq @next
	jsr slot_give
@next:
	dex
	dex
	bpl @slot
	ldx #ASKED - 1
:	stz held_fx,x
	dex
	bpl :-
	ldx #0				; (those that have waited are asked for already in this picture: held_ask)
	stx <q_ask
	stx <q_ask + 2
	.assert ASKED = 4, error
	stz <s_loop
	rts

; ---------------------------------------------------------------- requests

; ask: one more for effects_settle. q_ask is kept in order: the lowest number, which is the most important effect, comes first, and each counts
; once. If there are more than ASKED the last one is left out.
; In:      A = SFX_n, 0 = none.
; Changes: A, X, Y, q_ask.
ask:
	sep #$10
	.i8
	tay
	beq @done
	ldx #0
@find:
	ldy <q_ask,x
	beq @here
	cmp <q_ask,x
	beq @done
	bcc @here
	inx
	cpx #ASKED
	bcc @find
@done:	rep #$10
	.i16
	rts
	.i8
@here:	ldy <q_ask,x			; the others move on, the last one falls out
	sta <q_ask,x
	tya
	beq @done
	inx
	cpx #ASKED
	bcc @here
	bra @done
	.i16

; held_ask: those that wait for their samples are asked for again; after HOLD_PICTURES pictures they are dropped.
; Changes: A, X, Y, held_fx, held_left, q_ask.
held_ask:
	ldx #ASKED - 1
@one:
	lda held_fx,x
	beq @next
	dec held_left,x
	beq @drop
	phx
	jsr ask
	plx
	bra @next
@drop:	stz held_fx,x
@next:
	dex
	bpl @one
	rts

; hold: the effect q_fx waits for its samples, if it does not do so already. (If ASKED of them wait it is lost.) Changes A, X, held_fx, held_left.
hold:
	ldx #ASKED - 1
@same:	lda held_fx,x
	cmp <q_fx
	beq @done
	dex
	bpl @same
	ldx #ASKED - 1
@free:	lda held_fx,x
	beq @here
	dex
	bpl @free
@done:	rts
@here:	lda <q_fx
	sta held_fx,x
	lda #HOLD_PICTURES
	sta held_left,x
	rts
.segment "WRAMCODE"
; held_drop: the effect q_fx does not wait any more. Changes A, X, held_fx.
held_drop:
	ldx #ASKED - 1
@same:	lda held_fx,x
	cmp <q_fx
	bne :+
	stz held_fx,x
:	dex
	bpl @same
	rts

.segment "CODE"
; loop_goes_on: the endless sound. When the game wishes another one the old one ends; the one that it wishes is asked for at once, and again every
; LOOP_PICTURES pictures.
; In:      r_state = the last wish, LOOP_xxx; p_paused: while the game stands there is none.
; Changes: A, X, Y, r_music, s_loop, s_loop_wait and what effect_stop and effects_settle change.
loop_goes_on:
	lda <r_state
	and #$0F
	bit <p_paused
	bpl :+
	lda #LOOP_NONE
:	cmp #LOOP_PROPELLER + 1
	bcs @done
	cmp <s_loop
	beq @same
	pha
	lda <s_loop
	beq :+
	jsr loop_number
	jsr effect_stop
:	pla
	sta <s_loop
	bra @ask
@same:
	cmp #LOOP_NONE
	beq @done
	dec <s_loop_wait
	bne @done
@ask:
	lda #LOOP_PICTURES
	sta <s_loop_wait
	lda <s_loop
	beq @done
	jsr loop_number
	jsr ask
	jmp effects_settle
@done:
	rts
; loop_number: In: A = LOOP_xxx, not 0. Out: A = r_music = its effect. Changes X
loop_number:
	rep #$20
	.a16
	and #$000F
	tax
	sep #$20
	.a8
	lda f:loop_effects - 1,x
	sta <r_music
	rts
loop_effects:
	.byte SFX_40, SFX_41, SFX_58
	.assert LOOP_RIVER = 1 && LOOP_CORE = 2 && LOOP_PROPELLER = 3, error

; ---------------------------------------------------------------- the choice

; effects_settle: all effects of q_ask are chosen and sent; q_ask is empty afterwards. Those whose samples are not there yet wait (hold).
; Changes: A, X, Y, all variables of the choice (q_xxx, b_xxx, o_slot, o_part, o_waits), the slots, the pieces' variables (rooms.s), the ring's
;          (e_xxx), held_fx, held_left, t_ahead with what table_ahead changes, and what look and send change.
effects_settle:
	lda <q_ask
	bne :+
	rts
	; The song has only just begun: so many rows of its table are looked at (t_ahead: what the next picture makes ready, ROWS_MORE more than
	; there is)
:	ldx <t_ahead
	cpx #4 * (ROWS_SEEN + ROWS_MORE)
	bcs :+
	ldx #4 * ROWS_SEEN
	stx <t_ahead
	lda <s_runs
	bpl :+
	jsr table_ahead
:	sep #$10
	.i8
	stz <q_i
	stz <q_begins			; (until settle_all: not 0 = something has been sent)
@look:	; first: are the samples and the scores of all in the sound memory? What is missing is sent, and that may take some steps
	ldx <q_i
	lda <q_ask,x
	beq @looked
	sta <q_fx
	jsr pieces_there		; rooms.s
	bcc :+
	ldx <q_i			; not now
	lda #ASKED_LATER
	sta <q_ask,x
:	lda <p_sent
	tsb <q_begins
	inc <q_i
	lda <q_i
	cmp #ASKED
	bcc @look
@looked:	; what a later one of them got may lie over the pieces of an earlier one, which has no slot yet that would protect them: that one waits
	lda <q_begins
	beq settle_all
	stz <q_i
@still:
	ldx <q_i
	lda <q_ask,x
	beq settle_all
	bmi @on
	sta <q_fx
	rep #$10
	.i16
	jsr list_of_effect
	beq @has
	jsr list_missing
	bcs @has
	jsr hold
	sep #$10
	.i8
	ldx <q_i
	lda #ASKED_LATER
	sta <q_ask,x
@has:	sep #$10
	.i8
@on:	inc <q_i
	lda <q_i
	cmp #ASKED
	bcc @still
; The choice itself, and the sending
settle_all:				; from here on the clock stands
	stz <q_i
	stz <q_begins
	stz <q_begun
	stz <q_gone
	stz <q_levels
	stz q_loaded
	stz q_was
	ldx #6
	; q_was = the voices that effects have before the first of the new ones gets one
@was:
	lda sl_fx,x
	beq :+
	ldy sl_voice,x
	lda bits,y
	tsb q_was
:	dex
	dex
	bpl @was
@request:
	ldx <q_i
	lda <q_ask,x
	beq @all
	bmi @next
	sta <q_fx
	jsr effect_row
	lda <q_e + E_FLAGS
	bpl @next			; there is no such effect
	jsr keys
	jsr settle
@next:
	inc <q_i
	lda <q_i
	cmp #ASKED
	bcc @request
; All have been settled. A8, X8 up to here
@all:
	jsr seconds
	jsr takes
	rep #$10
	.i16
	ldx #0
	stx <q_ask
	stx <q_ask + 2
	.assert ASKED = 4, error
	rts

; What follows runs in work RAM, for a frame with many effects: each byte that the main CPU reads from the ROM lets the SA-1 wait.
.segment "WRAMCODE"
; effect_row: the row of an effect comes into the direct page. Who needs the row of an effect again looks at q_loaded first.
; In:      q_fx = the effect. Any sizes; comes back with A8, X8.
; Out:     q_e = its row, q_loaded = q_fx.
; Changes: A, X. Y loses its high byte.
effect_row:
	rep #$30
	.a16
	.i16
	lda <q_fx
	and #$007F
	sta q_loaded			; (and the byte behind it)
	asl a
	asl a
	asl a
	asl a
	tax
.repeat EFFECT_BYTES / 2, I
	lda f:EFFECT_TABLE + 2 * I,x
	sta <q_e + 2 * I
.endrepeat
	sep #$30
	.a8
	.i8
	rts

; settle: one request: it gets a slot and a voice, or it is left out. The numbers 1, 2, 3 and 5 below are those of its rules (4: it begins
; where 3 has found a voice).
; In:      q_fx = the effect, with its row q_e and its costs q_key. A8, X8.
; Out:     if it begins: the slot is filled but for sl_first, and stands behind the others in b_slot, with b_sounds; q_begins is one more. If not,
;          nothing but the variables of the choice has changed.
; Changes: A, X, Y, the slots, b_slot, b_sounds, q_begins, q_begun, q_gone, and for a moment q_lent, q_firsts, q_rivals, q_same, q_free, q_second,
;          q_slot, q_least, q_loud, q_low, q_voice, q_most, q_bound, q_mask.
settle:
	stz <q_lent
	stz <q_firsts
	stz <q_rivals
	lda #NO_SLOT
	sta <q_same
	sta <q_free
	sta <q_second
	; First a look at the four slots: which voices are lent, and which slot is free, has the same effect, has a second voice, or a rival
	ldx #6
@look:	; (downwards: the lowest one stays)
	lda sl_fx,x
	bne @used
	stx <q_free
	bra @seen
@used:
	ldy sl_voice,x
	lda bits,y
	tsb <q_lent
	lda sl_of,x
	bmi @first
	stx <q_second
	bra @seen
@first:
	inc <q_firsts
	lda sl_fx,x
	cmp <q_fx
	bne :+
	stx <q_same
:	lda sl_flags,x			; there is only one noise and one ring
	and <q_e + E_FLAGS
	and #F_NOISE | F_RECORDING
	beq @seen
	lda bits,x
	tsb <q_rivals
@seen:
	dex
	dex
	bpl @look

	; 1: the same effect still sounds: it begins anew in its slot
	ldx <q_same
	bmi @other
	jsr moved
	lda <q_e + E_FLAGS
	and #F_UNCUT
	beq @again
	lda <q_e + E_FLAGS		; ... but one that may not be cut goes on as it is; an endless one may move
	and #F_ENDLESS
	beq @out
	tya
	cmp sl_voice,x
	bne @again
@out:	rts
@again:	jmp @begins

@other:	; 2: a rival has the noise or the ring: only that one may make room
	lda <q_rivals
	bne @fight
	; 3: a slot that is free or that a second voice has
	ldx <q_free
	bpl @place
	ldx <q_second
	bmi @fight
	ldy sl_voice,x			; that one's voice may be had, too
	lda bits,y
	trb <q_lent
@place:
	lda #$FF
	sta <q_mask
	sta <q_bound
	lda #SOUNDING
	ldy <q_firsts
	cpy #2
	bcc :+
	lda #(THIRD_WORST + 1) * 16
	sta <q_bound
	lda #THIRD_NOW
:	sta <q_most
	jsr best
	bpl @again
	lda sl_fx,x			; none: the second voice keeps its own
	beq @fight
	ldy sl_voice,x
	lda bits,y
	tsb <q_lent

@fight:	; 5: the slot that is worth least now, among those that may be cut and have not begun in this picture. Of equal ones the lowest
	lda #NO_SLOT
	sta <q_slot
	ldx #6
@worth:
	lda sl_fx,x
	beq @not
	lda sl_of,x
	bpl @not
	lda <q_rivals
	beq :+
	and bits,x
	beq @not
:	lda bits,x
	and <q_begun
	bne @not
	lda sl_flags,x
	and #F_UNCUT
	bne @not
	jsr slot_worth
	ldy <q_slot
	bmi :+
	cmp <q_least
	beq :+
	bcs @not
:	sta <q_least
	stx <q_slot
@not:
	dex
	dex
	bpl @worth
	ldx <q_slot
	bmi @out
	ldy <q_e + E_LOUD		; what the new one is worth at its beginning
	sty <q_loud
	ldy <q_e + E_LOUD + 1
	sty <q_loud + 1
	lda [<q_loud]
	clc
	adc <q_e + E_NEED
	cmp <q_least
	bcs :+
	rts
:	jsr moved

@begins:	; It begins in slot X on voice Y
	jsr sounds
	phy
	ldy <q_begins
	sta b_sounds,y
	txa
	sta b_slot,y
	inc <q_begins
	lda bits,x
	tsb <q_begun
	lda sl_fx,x
	cmp <q_fx
	beq :+
	jsr second_of			; the second voice of what was here goes as well
	bmi :+
	jsr second_gone
:	pla
	sta sl_voice,x
	lda #NO_SLOT
	sta sl_of,x
	rep #$20
	.a16
	lda <q_e + E_STEPS
	inc a
	sta sl_end,x
	dec a
	dec a
	sta sl_last,x
	lda <q_e + E_BODY
	sta sl_body,x
	lda <q_e + E_LOUD
	sta sl_loud,x
	sep #$20
	.a8
	lda <q_e + E_FLAGS
	bit #F_ENDLESS
	beq slot_fill
	stz sl_last,x			; one loudness for ever
	stz sl_last + 1,x
; slot_fill: slot X belongs to the effect q_fx with the row q_e. In: A = E_FLAGS. Changes A, sl_flags, sl_need, sl_fx, sl_late. Keeps X, Y
slot_fill:
	sta sl_flags,x
	lda <q_e + E_NEED
	sta sl_need,x
	lda <q_fx
	sta sl_fx,x
	stz sl_late,x
	rts

; slot_worth: what the effect of slot X is worth now: the loudest that is still to come + sl_need; 0 = nothing is left of it. Out: A. A8, X8.
; Changes q_loud. Keeps X, Y
slot_worth:
	rep #$20
	.a16
	lda <o_clock
	sec
	sbc sl_first,x
	bpl :+				; (it has not begun yet)
	lda #0
:	cmp sl_last,x
	bcc :+
	lda sl_last,x
:	lsr a
	lsr a
	lsr a
	lsr a
	clc
	adc sl_loud,x
	sta <q_loud
	sep #$20
	.a8
	lda [<q_loud]
	beq :+
	clc
	adc sl_need,x
:	rts

; second_of: Out: Y = the slot of the second voice of slot X, negative = it has none. A8, X8. Changes A. Keeps X
second_of:
	ldy #0
@slot:
	lda sl_fx,y
	beq :+
	txa
	cmp sl_of,y
	beq @found
:	iny
	iny
	cpy #8
	bcc @slot
	ldy #NO_SLOT
	rts
@found:	cpy #0				; (not negative)
	rts
; second_gone: the second voice in slot Y ends; takes tells the chip. A8, X8. Changes A, sl_fx, q_gone. Keeps X, Y
second_gone:
	lda #0
	sta sl_fx,y
	lda bits,y
	tsb <q_gone
	rts

.segment "CODE"
; sounds: Out: A = 1 if a sound has to fall silent before slot X can begin on voice Y, else 0. A8, X8. Keeps X, Y
sounds:
	lda sl_fx,x
	beq :+
	tya
	cmp sl_voice,x
	beq @yes
:	lda sound_page + q_key,y
	and #$0F
	cmp #TAKEN_LATE
	bcs @yes
	lda #0
	rts
@yes:	lda #1
	rts

; moved: Out: Y = the voice of slot X, or a better one if that would cost the song much before the body of the effect is over. A8, X8. Changes A,
; q_bound, q_most, q_mask, q_low, q_voice. Keeps X
moved:
	ldy sl_voice,x
	lda sound_page + q_key,y
	cmp #MOVES * 16
	bcc @stays
	lda #MOVES * 16
	sta <q_bound
	lda #SOUNDING
	sta <q_most
	lda #$FF
	sta <q_mask
	jsr best
	bpl @stays
	ldy sl_voice,x
@stays:	rts

.segment "WRAMCODE"
; best: the voice that is missed least: the lowest cost as long as the body lasts, then the lowest now, then the highest number.
; In:      q_lent = the voices that effects have; q_most = the most that it may cost now; q_bound = keys from here on are too much; q_mask = what
;          counts of a key; q_key. A8, X8.
; Out:     Y = the voice, negative = there is none.
; Changes: A, q_low, q_voice.
; Keeps:   X.
best:
	ldy #NO_SLOT
	sty <q_voice
	sty <q_low
	ldy #7
@voice:
	lda bits,y
	and <q_lent
	bne @next
	lda sound_page + q_key,y
	cmp <q_bound
	bcs @next
	and #$0F
	cmp <q_most
	beq :+
	bcs @next
:	lda sound_page + q_key,y
	and <q_mask
	cmp <q_low
	bcs @next
	sta <q_low
	sty <q_voice
@next:
	dey
	bpl @voice
	ldy <q_voice
	rts

bits:	.byte 1, 2, 4, 8, 16, 32, 64, 128

; level_next: looks at one more row of the voices' table for this picture; keys calls it until it has as many as it needs.
; In:      q_levels = rows that have been looked at. A8, X8.
; Out:     q_levels is one more; q_costs + 8 x q_levels = for each voice 16 x the greatest number of all rows so far; with the second row also
;          q_now = that of the first two, not x 16.
; Changes: A, X, Y, q_levels, q_count, o_from.
level_next:
	rep #$30
	.a16
	.i16
	lda <q_levels
	and #$00FF
	asl a
	tax
	lda f:rows_ahead,x
	pha
	txa
	asl a
	asl a
	tay
	pla
	phy
	jsr row_find
	ply
	sep #$20
	.a8
	lda #4
	sta <q_count
@two:	; two voices in a byte, the first one in its low half
	lda a:0,x
	asl a
	asl a
	asl a
	asl a
	cmp q_costs,y
	bcs :+
	lda q_costs,y
:	sta q_costs + 8,y
	lda a:0,x
	and #$F0
	cmp q_costs + 1,y
	bcs :+
	lda q_costs + 1,y
:	sta q_costs + 9,y
	iny
	iny
	inx
	dec <q_count
	bne @two
	inc <q_levels
	lda <q_levels
	cmp #2
	bne @levels_known
	rep #$20
	.a16
	ldx #6
:	lda q_costs + 2 * 8,x
	lsr a
	lsr a
	lsr a
	lsr a
	and #$0F0F
	sta q_now,x
	dex
	dex
	bpl :-
	sep #$20
	.a8
@levels_known:	sep #$10
	.i8
	rts
rows_ahead:				; steps from now
	.word 0, 4, 64, 128, 192, 256
	.assert * - rows_ahead = 2 * (2 + FAR_LOOKS), error

; keys: what each voice would cost the song if the effect q_e had it: q_key = 16 x the most as long as its body lasts + what it costs now. All 0
; while the song stands. Whatever compares keys compares the first before the second.
; In:      q_e, q_levels and q_costs as level_next left them. A8, X8.
; Changes: A, X, Y, q_key, q_want and what level_next changes.
keys:
	bit <s_runs
	bmi @song
	ldx #7
:	stz <q_key,x
	dex
	bpl :-
	rts
@song:
	; q_want = rows of the table that the body reaches into, 64 steps each
	rep #$20
	.a16
	lda <q_e + E_BODY		; $FFFF: endless
	beq :+
	dec a
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	cmp #FAR_LOOKS
	bcc :+
	lda #FAR_LOOKS
:	sep #$21
	.a8
	adc #2 - 1			; (carry set) the first two rows are what it costs now
	sta <q_want
@more:
	lda <q_levels
	cmp <q_want
	bcs @enough
	jsr level_next
	bra @more
@enough:
	lda <q_want
	asl a
	asl a
	asl a
	tay
	rep #$20
	.a16
.repeat 4, I
	lda q_costs + 2 * I,y
	ora q_now + 2 * I
	sta <q_key + 2 * I
.endrepeat
	sep #$20
	.a8
	rts

; row_find: which row of the voices' table holds so many steps from now. A stretch begins with a row of its own.
; In:      A = steps from now. A16, X16.
; Out:     X = the address of that row in TABLE_WINDOW.
; Changes: A, o_from.
.a16
.i16
row_find:
	clc
	adc <s_place
	sec
	sbc <s_before			; the table stands where song_goes_on left it: from there on are counted the steps
	bpl :+
	lda #0
:	ldx <t_get
	stx <o_from
	cmp <t_row			; in this row?
	; Not in this one: o_from goes on by the rest of this stretch, by whole rounds, and by the rows in the last one
	bcc @wrap
	sbc <t_row
	inx
	inx
	inx
	inx
	stx <o_from
	ldx <t_steps + 1		; the rest of its stretch
	cpx #$0100
	bcs @in
	cmp <t_steps
	bcc @in
	sbc <t_steps
	pha
	lda <t_steps
	jsr @rows
@round:
	pla
	ldx <t_round + 1
	cpx #$0100
	bcs @in
	cmp <t_round
	bcc @in
	sbc <t_round			; (a round shorter than half a second)
	pha
	lda <t_round
	jsr @rows
	bra @round
@in:	and #.loword(~15)
	jsr @rows
@wrap:	lda <o_from
	sec
	sbc #TABLE_WINDOW
	and #TABLE_BYTES - 1
	clc
	adc #TABLE_WINDOW
	tax
	rts
@rows:	; o_from goes on by the rows of A steps
	clc
	adc #15
	lsr a
	lsr a
	and #.loword(~3)
	clc
	adc <o_from
	sta <o_from
	rts
.a8
.i8

.segment "CODE"
; seconds: after all requests: in which order they are sent, and the second voices of those that have one: only where nothing sounds, and only if a
; slot is left.
; In:      b_slot, b_sounds, q_begins. A8, X8.
; Out:     o_slot, o_part, o_waits = the orders for takes, q_orders = how many.
; Changes: A, X, Y, q_i, the slots, b_sounds, q_gone and most other variables of the choice.
seconds:
	stz <q_i
	stz <q_orders
@begin:
	ldy <q_i
	cpy <q_begins
	bcc :+
	rts
:	ldx b_slot,y
	stx <q_slot
	jsr second_of			; the same effect had one already
	sty <q_same
	lda sl_flags,x
	and #F_PAIR
	bne :+
	jmp @alone
:
	lda sl_fx,x
	sta <q_fx
	cmp q_loaded			; (its costs are still there, too)
	beq :+
	jsr effect_row
	jsr keys
	; Not a voice that another effect leaves only now, either: that one's order may go behind this one, and until then the chip has two for the
	; same voice
:	lda q_was
	ldy <q_same
	bmi :+
	ldx sl_voice,y
	eor bits,x
:	sta <q_lent
	lda #NO_SLOT
	sta <q_free
	; Which voices are lent beside its own one, and is a slot free?
	ldx #6
@look:
	lda sl_fx,x
	beq @free
	cpx <q_same
	beq @next
	ldy sl_voice,x
	lda bits,y
	tsb <q_lent
	bra @next
@free:
	lda bits,x
	and <q_gone
	bne @next
	stx <q_free
@next:
	dex
	dex
	bpl @look
	ldx <q_same
	bpl :+
	ldx <q_free
	bmi @alone
:	lda #15
	sta <q_most
	lda #(SECOND_WORST + 1) * 16
	sta <q_bound
	lda #$F0
	sta <q_mask
	jsr best
	bmi @alone
	tya
	sta sl_voice,x
	lda <q_slot
	sta sl_of,x
	lda #0
	xba
	lda <q_e + E_SECOND_STEPS
	rep #$20
	.a16
	asl a
	asl a
	asl a
	asl a
	inc a
	sta sl_end,x
	sep #$20
	.a8
	lda <q_e + E_FLAGS
	jsr slot_fill
	ldy <q_same			; both begin together: the one that waits longer says when
	bmi :+
	lda #1
	ldy <q_i
	sta b_sounds,y
:	phx
	ldx <q_slot
	lda #1
	jsr @order
	plx
	lda #2
	jsr @order
	bra @on
@alone:
	ldy <q_same
	bmi :+
	jsr second_gone
:	ldx <q_slot
	lda #0
	jsr @order
@on:
	inc <q_i
	jmp @begin
; One more order: slot X is sent next. In: A = its part: 0 it plays alone, 1 the first of two, 2 the second
@order:
	ldy <q_orders
	sta o_part,y
	txa
	sta o_slot,y
	ldx <q_i
	txa				; ... and so many effects begin before this one
	clc
	adc b_sounds,x
	sta o_waits,y
	inc <q_orders
	rts

; takes: what has been settled goes to the chip. An effect begins 1 step after its message, 2 if a sound has to fall silent first, and 1 more for
; each effect before it, so that they never begin in the same step; the two voices of one do.
; In:      o_slot, o_part, o_waits, q_orders, q_gone. A8, X8.
; Out:     sl_first, sl_end = clocks. A8, X8.
; Changes: A, X, Y, q_i, q_slot, q_soft, q_volume, q_e, q_loaded, q_fx, o_three, the ring's variables, and what slot_give, look and send change.
takes:
	ldx #6
@gone:
	lda bits,x
	and <q_gone
	beq :+
	lda sl_fx,x
	bne :+				; somebody else has the slot by now
	rep #$10
	.i16
	jsr slot_give
	sep #$10
	.i8
:	dex
	dex
	bpl @gone
	stz <q_i
@take:
	ldy <q_i
	cpy <q_orders
	bcc @order
	; All have been told. Now a recording among them gets its next blocks: they take up to 7 ms, and nobody else should wait for them
	lda <e_slot
	bmi :+				; (its first ones last for 15 ms)
	rep #$30
	.a16
	.i16
	lda #NEXT_BLOCKS
	jsr blocks_to
	sep #$30
	.a8
	.i8
:	rts
; One order: its message has the score, the steps until it begins, slot and voice, and the volume
@order:	ldx o_slot,y
	lda sl_fx,x
	sta <q_fx
	cmp q_loaded
	beq :+
	jsr effect_row
	ldy <q_i
	ldx o_slot,y
:	stx <q_slot
	rep #$20
	.a16
	lda <o_clock			; the song has just been told to stand: its voices fall silent right now
	sec
	sbc <s_silent
	cmp #3
	sep #$20
	.a8
	lda #1
	bcs :+
	inc a
:	clc
	adc o_waits,y
	sta <o_three + 2
	txa				; slot, and voice x 16
	lsr a
	sta <q_soft
	lda sl_voice,x
	asl a
	asl a
	asl a
	asl a
	tsb <q_soft
	lda o_part,y
	cmp #2
	lda <q_e + E_VOLUME
	bcc :+
	lda <q_e + E_VOLUME + 1
:	sta <q_volume
	lda o_part,y
	rep #$30
	.a16
	.i16
	bne @pair			; (A was looked at as a byte)
	lda <q_e + E_FLAGS
	and #F_RECORDING
	bne @recording
	lda <q_e + E_SCORE
	bra @score
@pair:
	and #$0002
	beq :+
	lda <q_e + E_PAIR_SECOND
	and #$00FF
:	clc
	adc <q_e + E_PAIR
	bra @score
@recording:
	jsr ring_new
	.a16
	lda #SCORE_RING
@score:
	sta <o_three
	sep #$20
	.a8
	lda <q_soft
	sta <m_p0
	lda <q_volume
	sta <m_p1
	jsr take_send
	jsr look			; the clock stands beside the answer: from here its steps are counted
	lda <q_slot
	rep #$20
	.a16
	and #$00FF
	tax
	lda <o_three + 2
	and #$00FF
	clc
	adc <o_clock
	sta sl_first,x
	clc
	adc sl_end,x
	sta sl_end,x
	lda <q_e + E_FLAGS
	and #F_RECORDING
	beq :+
	lda #SOON_BLOCKS
	jsr blocks_to
:	sep #$30
	.a8
	.i8
	inc <q_i
	jmp @take

; take_send: one TAKE. In: o_three = its score and the steps until it begins; m_p0 = slot + 16 x voice; m_p1 = volume. Changes A, X, Y, m_kind, m_n,
; m_from and what send changes.
.i16
take_send:
	lda #TAKE
	sta <m_kind
	jmp send_three

; ---------------------------------------------------------------- the ring for recordings

; ring_new: the recording of q_e begins in slot q_slot: its first blocks go into the ring. If another one is still in there, that falls silent
; first.
; In:      q_e, q_slot, q_soft, o_three + 2 = steps until it begins. A16, X16.
; Changes: A, X, Y, o_three, q_soft, e_slot, e_from, e_blocks, e_next, e_goal, e_count, e_at and what send changes.
.a16
ring_new:
	sep #$20
	.a8
	bit <e_slot
	bmi @free
	lda <o_three + 2		; (stays: one step more)
	inc a
	pha
	lda <q_soft
	sta <m_p0
	stz <m_p1
	ldx #SCORE_HUSH
	stx <o_three
	lda #1
	sta <o_three + 2
	jsr take_send
	pla
	sta <o_three + 2
	lda #8				; the next one is taken without a cut
	tsb <q_soft
@free:
	lda <q_slot
	sta <e_slot
	lda <q_e + E_ROM + 2
	sta <e_from + 2
	rep #$20
	.a16
	lda <q_e + E_ROM
	sta <e_from
	lda <q_e + E_SCORE
	sta <e_blocks
	lda #RING_E
	sta <e_at
	stz <e_next
	lda #FIRST_BLOCKS
	; fall through

; blocks_to: the ring gets the recording up to this block. Behind the newest one there is always a guard, a block that ends without a loop: blocks
; that come too late are silence. The guard goes first, at the ring's end to its beginning.
; In:      A = blocks from the recording's beginning. A16, X16.
; Changes: A, X, Y, e_goal, e_count, e_next, e_from, e_at, m_p0, m_p1, m_from, m_kind, m_n and what send changes.
blocks_to:
	cmp <e_blocks
	bcc :+
	lda <e_blocks
:	sta <e_goal
@more:
	lda <e_goal
	sec
	sbc <e_next
	beq :+
	bcs @some
:	rts
; One message, small at the beginning of a recording, and never over the ring's end
@some:	ldx #MESSAGE_BLOCKS
	ldy <e_next
	cpy #NEXT_BLOCKS
	bcs :+
	ldx #SMALL_BLOCKS
:	stx <e_count
	cmp <e_count
	bcc :+
	txa
:	sta <e_count
	asl a				; bytes
	asl a
	asl a
	adc <e_count
	adc <e_at
	.assert RING_E + RING_BLOCKS * BLOCK_BYTES = $10000, error
	bcc @fits
	lda #0				; the ring ends where the memory does: only up to there
	sec
	sbc <e_at
	ldx #0				; / 9
	sec				; (0 - an address has borrowed)
:	inx
	sbc #BLOCK_BYTES
	bne :-
	stx <e_count
	lda #RING_E
@fits:
	pha				; there the next blocks go
	sta <m_p0			; (m_p1 is the byte behind it)
	lda #.loword(guard)
	sta <m_from
	sep #$20
	.a8
	stz <m_from + 2
	lda #MEMORY
	sta <m_kind
	lda #1
	sta <m_n
	jsr send
	lda <e_from + 2
	sta <m_from + 2
	lda <e_count
	asl a
	adc <e_count
	sta <m_n			; 3 exchanges for each block
	rep #$20
	.a16
	lda <e_from
	sta <m_from
	lda <e_at
	sta <m_p0
	sep #$20
	.a8
	jsr send
	rep #$21
	.a16
	lda <e_count
	adc <e_next
	sta <e_next
	lda <e_count
	asl a
	asl a
	asl a
	adc <e_count
	adc <e_from			; (a recording never crosses a border of 32 KB)
	sta <e_from
	pla
	sta <e_at
	jmp @more
.a8
guard:	.byte $01, 0, 0			; a block's head with the mark for its end; the six bytes behind it do not matter

; The routines below keep the recording in the ring going. All do nothing if there is none.
; ring_meanwhile: ring_goes_on in the middle of work that takes longer than a picture; it reads the clock first. Changes as ring_goes_on, and what
; look changes.
ring_meanwhile:
	jsr look
	; fall through

; ring_goes_on: once in a picture: the ring gets the blocks of the next BLOCKS_AHEAD; if the effect is over, the ring is free.
; Changes: A, X, Y, e_slot, o_word and what blocks_to changes.
ring_goes_on:
	lda <e_slot
	bmi @done
	rep #$20
	.a16
	and #$00FF
	tax
	sep #$20
	.a8
	lda sl_fx,x
	beq @over
	lda sl_flags,x
	and #F_RECORDING
	bne :+
@over:	lda #NO_SLOT
	sta <e_slot
@done:	rts
:	rep #$20
	.a16
	jsr ring_place
	clc
	adc #BLOCKS_AHEAD
	jsr blocks_to
	sep #$20
	.a8
	rts

; ring_kept: between two messages of other work, which can take several pictures beside the whole game: the recording that sounds gets its next
; blocks if fewer than BLOCKS_LOW lie ready. They do not count in this picture's bytes. Changes A, X, Y and what look and ring_goes_on change, but
; not m_budget.
; ring_topped: the same at the end of a picture's work, if that was long: when the next vertical blank comes just before `wai`, the work after it is
; left out, and there may be more pictures without any.
; ring_between: ring_kept between the strokes of a song and its loads; not beside long sounds, whose own next blocks are due as soon.
ring_between:
	ldx longs_at
	beq ring_kept
	rts
ring_topped:
	ldx #BLOCKS_END
	bra :+
ring_kept:
	ldx #BLOCKS_LOW
:	lda <e_slot
	bmi @done
	phx
	jsr look
	rep #$20
	.a16
	lda <e_slot
	and #$00FF
	tax
	lda <e_next
	cmp <e_blocks
	bcs @enough			; all of it is there
	jsr ring_place
	clc
	adc 1,s
	cmp <e_next
	bcc @enough
	plx
	sep #$20
	.a8
	ldx <m_budget
	phx
	jsr ring_goes_on
	plx
	stx <m_budget
	rts
@enough:
	plx
	sep #$20
	.a8
@done:	rts

; ring_packet: between two packets that have waited: no more than the recording needs until the next one is done, for the song's strokes come behind
; the last of them.
; Changes: A, X, Y and what look and blocks_to change.
ring_packet:
	lda <e_slot
	bmi @done
	jsr look
	rep #$20
	.a16
	lda <e_slot
	and #$00FF
	tax
	jsr ring_place
	pha
	clc
	adc #BLOCKS_PACKET
	cmp <e_next
	pla
	bcc @enough
	adc #BLOCKS_LOW - 1		; (the carry is set)
	jsr blocks_to
@enough:
	sep #$20
	.a8
@done:	rts

; ring_place: at which block the recording of slot X is now: 341 blocks in 128 steps.
; In:      X = slot. A16, X16.
; Out:     A = the block, 0 before it has begun.
; Changes: Y, e_goal, o_word.
; Keeps:   X.
.a16
ring_place:
	lda <o_clock
	sec
	sbc sl_first,x
	bpl :+
	lda #0
:	pha
	and #$007F
	jsr @times_341
	asl a				; / 128
	xba
	and #$00FF
	bcc :+
	ora #$0100
:	sta <e_goal
	pla
	asl a
	xba
	and #$00FF			; steps / 128: the product fits for a recording of up to 49 s
	jsr @times_341
	clc
	adc <e_goal
	rts
@times_341:				; 1 + 4 x (1 + 4 x (1 + 4 x (1 + 4)))
	sta <o_word
	ldy #4
:	asl a
	asl a
	adc <o_word
	dey
	bne :-
	rts
.a8
