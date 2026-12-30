; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Samples and scores of the effects: which of them lie in the sound memory, and which are brought when. They come in pieces that have one address
; for ever (sound/own/convert/rooms.py lays them down). Pieces that are never wanted together may share bytes:
; whoever comes last has them.
; Four kinds of lists want pieces: the one for always, those of his weapons, that of the room, and an effect that is asked for before its own have
; come.
; sound.inc says when the game names a room or a weapon.
;
; A list is a byte with the number of its pieces, then a byte for each; its address 0 = no list. All lists lie in the bank of EFFECT_TABLE. `have`
; has a byte for each piece, 1 = it is there. Registers as in the whole of the sound: A8, X16 on the way in and out, D = sound_page, data bank 0,
; unless a head says something else.

; A piece in PIECES
P_ROM		= 0			; 3
P_TO		= 3			; 2: its address in the sound memory
P_BYTES		= 5			; 2
PIECE_BYTES	= 8

; Something that goes to the sound memory in several messages, a "context": pk is that of the pieces, lk that of the song's loads, ak that of a
; jingle. Offsets from its place in the direct page
K_FROM		= 0			; 3
K_TO		= 3			; 2
K_LEFT		= 5			; 2: 0 = nothing


.segment "WRAMCODE"
.a8
.i16
; some_bytes: the next message of a context, at most 189 bytes: always a multiple of three. What is left over goes in a last message that brings one
; or two bytes for the second time.
; In:      X = the context, with K_LEFT not 0.
; Out:     carry set = the chip did not answer: this message does not count. K_LEFT = 0: all of it is there.
; Changes: A, Y, the context, m_quarter, m_rest, o_word, m_kind, m_p0, m_p1, m_n, m_from and what send changes.
; Keeps:   X.
some_bytes:
	rep #$20
	.a16
	lda <K_LEFT,x
	cmp #MOST
	sep #$20
	.a8
	bcc :+
	lda #MOST / 3			; (most messages are full ones)
	sta <m_n
	bra @go
:	jsr thirds
	sta <m_n
	cmp #0
	bne @go
	rep #$20			; 1 or 2 bytes are left: back by so many that they become three
	.a16
	lda <K_LEFT,x
	sec
	sbc #3
	sta <o_word			; -2 or -1
	clc
	adc <K_FROM,x
	sta <K_FROM,x
	lda <o_word
	clc
	adc <K_TO,x
	sta <K_TO,x
	lda #3
	sta <K_LEFT,x
	sep #$20
	.a8
	inc <m_n
@go:
	lda #MEMORY
	sta <m_kind
	lda <K_FROM + 2,x
	sta <m_from + 2
	rep #$20
	.a16
	lda <K_FROM,x
	sta <m_from
	lda <K_TO,x
	sta <m_p0			; (and m_p1)
	sep #$20
	.a8
	phx
	jsr send
	plx
	bcs @lost
	; The context moves on by 3 * m_n
	rep #$20
	.a16
	lda <m_n
	and #$00FF
	sta <o_word
	asl a
	adc <o_word
	sta <o_word
	adc <K_FROM,x			; (a piece never crosses a border of 32 KB)
	sta <K_FROM,x
	lda <o_word
	clc
	adc <K_TO,x
	sta <K_TO,x
	lda <K_LEFT,x
	sec
	sbc <o_word
	sta <K_LEFT,x
	sep #$20
	.a8
	clc
@lost:
	rts

; thirds: how many exchanges of three bytes a number of bytes makes.
; In:      A = bytes, 0 to 255.
; Out:     A = m_quarter = A / 3; m_rest = what is left over.
; Keeps:   X, Y.
thirds:
	sta <m_rest
	lsr a
	lsr a
	sta <m_quarter
	lsr a
	lsr a
	pha
	clc
	adc <m_quarter
	sta <m_quarter
	pla
	lsr a
	lsr a
	clc
	adc <m_quarter			; 1/4 + 1/16 + 1/64: a little less than a third
	sta <m_quarter
	asl a
	adc <m_quarter
	eor #$FF
	sec
	adc <m_rest
:	cmp #3				; what is missing, a few thirds at the most
	bcc :+
	sbc #3
	inc <m_quarter
	bra :-
:	sta <m_rest
	lda <m_quarter
	rts

.segment "CODE"
.a8
.i16
; ---------------------------------------------------------------- what is wanted

; room_wanted: the game loads another room: its list is wanted from now on instead of the last one's. piece_goes_on brings what is missing.
; In:      r_music = number of the room, the original's.
; Changes: A, X, p_room, p_done.
room_wanted:
	rep #$20
	.a16
	lda <r_music
	and #$007F
	asl a
	tax
	lda f:LISTS_ROOMS,x
	sta <p_room
	sep #$20
	.a8
	stz <p_done
	rts

; guns_wanted: he has got a weapon, or a saved game brings several. One that he has given for it, or had in another saved game, shares bytes with it
; (GUN_RIVALS: the converter knows them) and is forgotten.
; In:      r_music = MUSIC_GUNS + a bit for each new weapon.
; Changes: A, X, p_guns, p_done, r_music.
guns_wanted:
	rep #$20
	.a16
	ldx #0				; twice the number of a weapon
@new:
	lsr <r_music
	bcc @next
	lda f:GUN_RIVALS,x
	trb <p_guns
	lda f:gun_bits,x
	tsb <p_guns
@next:
	inx
	inx
	lda <r_music
	and #$7FFF >> 1			; (bit 15 only says what it is: it is gone after the first step)
	bne @new
	sep #$20
	.a8
	stz <p_done
	rts
gun_bits:
	.word $0001, $0002, $0004, $0008, $0010, $0020, $0040, $0080, $0100, $0200, $0400, $0800, $1000, $2000, $4000, $8000

; song_pressed: asks before a piece is sent whether the song needs the time more: could a sound that it still loads come after its note? In front of
; every load that it still wants in the next two seconds lie so many bytes; the song gets about 43 a step beside a recording that sounds, and 32
; where new ones keep coming.
; Out:     carry set = yes, the song goes first.
; Changes: X, Y, p_at, p_to, o_from, o_word.
; Keeps:   A.
SONG_SPARE	= 48			; steps that have to be left then
song_pressed:
	pha
	lda <s_state
	cmp #S_PLAYS
	clc
	bne @out
	rep #$20
	.a16
	lda <l_next
	and #$00FF
	ldx <lk + K_LEFT
	stx <p_at			; bytes
	beq @one
	dec a				; it is on its way
	sta <p_to
	jsr load_entry
	bra @steps
; One load after the other, with p_at = the bytes up to and with it
@one:
	sta <p_to			; number of a load
	ldy #R_LOADS
	lda [<s_record],y
	and #$00FF
	dec a
	cmp <p_to
	bmi @no				; there are no more
	lda <p_to
	jsr load_entry
	ldy #L_BYTES
	lda [<o_from],y
	clc
	adc <p_at
	sta <p_at
; X = steps until its note. Are the bytes sent by then, at 32 a step, with SONG_SPARE left?
@steps:
	ldy #L_UNTIL_STEP
	lda [<o_from],y
	sec
	sbc <l_place
	tax
	iny
	iny
	lda [<o_from],y
	and #$00FF
	sbc <l_place + 2
	bmi @yes			; late already
	bne @no
	lda <p_at
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	clc
	adc #SONG_SPARE
	sta <o_word
	cpx <o_word
	bcc @yes
	cpx #1000			; two seconds
	bcs @no
	lda <p_to
	inc a
	bra @one
@yes:	sec
	bra :+
@no:	clc
:	sep #$20
	.a8
@out:	pla
	rts

; pieces_lost: another song comes, and what it brings reaches up to s_end: all pieces below are gone, but not the list of samples in front of the
; songs. An effect that still plays one of them ends.
; In:      s_end = the first address behind the song.
; Changes: A, X, Y, have, pk, p_piece, p_done, p_list, p_count, the slots with p_ended (slot_give) and what send changes.
pieces_lost:
	stz <p_done
	lda <pk + K_LEFT		; one that is on its way comes again from its beginning, if it still may
	ora <pk + K_LEFT + 1
	beq :+
	jsr piece_dropped
:	ldy #0
	ldx #0
@piece:
	rep #$20
	.a16
	lda f:PIECES + P_TO,x
	cmp #SONG_FIRST
	bcc :+				; (the list of samples)
	cmp <s_end
:	sep #$20
	.a8
	bcs @keeps
	lda f:PIECES + P_TO + 1,x	; (once more: which of the two comparisons was it?)
	cmp #>SONG_FIRST
	bcc @keeps
	lda #0
	sta have,y
@keeps:
	rep #$20
	.a16
	txa
	clc
	adc #PIECE_BYTES
	tax
	sep #$20
	.a8
	iny
	cpy #PIECES_COUNT
	bcc @piece
	; effects without their pieces
	ldx #6
@slot:
	lda sl_fx,x
	beq @next
	phx
	jsr list_of_effect
	beq @fine			; nothing of its own
	jsr list_missing
	plx
	bcs @next
	jsr slot_give
	bra @next
@fine:	plx
@next:
	dex
	dex
	bpl @slot
	rts

; list_of_effect: the pieces that an effect needs beside those that are always there.
; In:      A = SFX_n.
; Out:     X = the list; zero flag set = it needs none.
; Changes: A.
; Keeps:   Y.
list_of_effect:
	rep #$20
	.a16
	and #$007F
	asl a
	tax
	lda f:LISTS_EFFECTS,x
	tax
	sep #$20
	.a8
	cpx #0
	rts

; list_missing: the first piece of a list that is not there.
; In:      X = the list, 0 = none.
; Out:     A = the piece; carry set = all are there.
; Changes: X, Y, p_list, p_count.
list_missing:
	cpx #0
	beq @all
	stx <p_list
	lda [<p_list]
	sta <p_count
	ldy #1
@piece:
	jsr list_piece
	lda have,x
	beq @missing
	iny
	dec <p_count
	bne @piece
@all:	sec
	rts
@missing:
	txa
	clc
	rts
; list_piece: Out: X = piece Y of the list p_list (Y = 1: the first one). Changes A. Keeps Y
list_piece:
	lda #0
	xba
	lda [<p_list],y
	tax
	rts

; ---------------------------------------------------------------- one piece after the other

; piece_goes_on: sends the next message of what is wanted and not there: first the rest of the piece that is on its way, then the first missing one
; of the lists, in the order always, weapons, room.
; Out:     carry set = nothing to do now, or the chip did not answer. p_done not 0 = whatever of the lists may come now is there.
; Changes: A, X, Y, pk, p_piece, p_done, p_again, p_asked, p_new, p_list, p_count, p_at, p_to, p_other, p_others, have, and what some_bytes changes.
piece_goes_on:
	ldx <pk + K_LEFT
	bne piece_message
	lda <p_done
	bne @nothing
	stz <p_again
	ldx #.loword(LIST_ALWAYS)
	jsr piece_find
	bcc piece_message
	ldx #0
; Twice the number of a weapon in X
@gun:
	rep #$20
	.a16
	lda f:gun_bits,x
	and <p_guns
	beq @next
	phx
	lda f:LISTS_GUNS,x
	tax
	sep #$20
	.a8
	jsr piece_find
	plx
	bcc piece_message
@next:	sep #$20
	.a8
	inx
	inx
	cpx #32
	bcc @gun
	ldx <p_room
	jsr piece_find
	bcc piece_message
	lda <p_again			; one that has to wait for an effect: look again the next time
	bne @nothing
	inc <p_done
@nothing:
	sec
	rts

; piece_message: one message of the piece p_piece, whose context is pk; behind its last one it counts as there.
; Out:     carry set = the chip did not answer: the piece has been dropped and comes again from its beginning.
; Changes: A, X, Y, pk, have, p_piece, p_done and what some_bytes changes.
piece_message:
	ldx #pk
	jsr some_bytes
	bcs @lost
	ldx <pk + K_LEFT
	bne @done
	lda #0				; all of it is there
	xba
	lda <p_piece
	tax
	lda #1
	sta have,x
	lda #NO_PIECE
	sta <p_piece
@done:	clc
	rts
@lost:	; the chip does not answer: from its beginning, in another picture
	jsr piece_dropped
	sec
	rts
; piece_dropped: what has come of the piece p_piece does not count, and it is wanted again. Changes A, X, p_piece, pk, p_done.
piece_dropped:
	lda #NO_PIECE
	sta <p_piece
	ldx #0
	stx <pk + K_LEFT
	stz <p_done
	rts

; piece_find: begins the first piece of a list that is missing and may come now.
; In:      X = the list, 0 = none.
; Out:     carry clear = pk has it, piece_message can send it; carry set = there is none.
; Changes: A, X, Y, p_list, p_count and what piece_begin changes.
piece_find:
	cpx #0
	beq @none
	stx <p_list
	lda [<p_list]
	beq @none
	sta <p_count
	ldy #1
@piece:
	jsr list_piece
	lda have,x
	bne @next
	txa
	phy
	jsr piece_begin
	ply
	bcc @done
@next:
	iny
	dec <p_count
	bne @piece
@none:	sec
@done:	rts

ENDS		= 8			; steps from one picture's o_clock to that of the next one: 8 or 9
; piece_begin: begins one piece, if its place is free: what lies there now is lost.
; In:      A = a piece that is not there.
; Out:     carry clear = pk and p_piece have it. Carry set = not now: the song that is in the chip reaches over its place, or an effect that sounds
;          needs what lies there, or has only just been told to end (p_again is not 0 for these two).
; Changes: A, X, Y, p_new, p_at, p_to, p_again, p_other, p_others, have, p_done, p_asked, p_piece, pk.
piece_begin:
	sta <p_new
	jsr piece_place
	ldx <p_at
	cpx #SONG_FIRST
	bcc @song_is_fine
	ldy <s_song
	beq @song_is_fine
	cpx <s_end
	bcs @song_is_fine
	sec
	rts
@waits:	inc <p_again
	sec
	rts
@song_is_fine:
	; Does an effect that sounds need a piece that has bytes in the same place?
	lda <p_new
	cmp #PIECES_ALWAYS
	bcc @comes			; nobody else ever has its place
	ldx #6
@slot:
	lda sl_fx,x
	beq @next
	phx
	jsr list_of_effect
	beq @fine
	stx <p_other
	lda f:EFFECT_TABLE & $FF0000,x
	sta <p_others
@theirs:
	inx
	lda f:EFFECT_TABLE & $FF0000,x
	jsr shares
	bcs @sounds
	dec <p_others
	bne @theirs
@fine:	plx
@next:	dex
	dex
	bpl @slot
	; It may come: what lies there now is lost
	.assert PIECES_COUNT > PIECES_ALWAYS, error
	ldx #PIECES_COUNT - 1
@old:
	lda have,x
	beq @was_not
	txa
	jsr shares
	bcc @was_not
	rep #$20
	.a16
	; An effect that has been told to end in this picture may be the one that plays it. Nothing else comes over a piece that is there but those
	; of another room or weapon
	lda <o_clock
	sec
	sbc p_ended
	cmp #ENDS
	sep #$20			; (keeps the carry)
	.a8
	bcc @ended
	stz have,x
	stz <p_done
@was_not:
	dex
	cpx #PIECES_ALWAYS
	bcs @old
@comes:	stz p_asked
	lda <p_new
	sta <p_piece
	jsr piece_row
	lda f:PIECES + P_ROM + 2,x
	sta <pk + K_FROM + 2
	rep #$20
	.a16
	lda f:PIECES + P_ROM,x
	sta <pk + K_FROM
	lda f:PIECES + P_TO,x
	sta <pk + K_TO
	lda f:PIECES + P_BYTES,x
	sta <pk + K_LEFT
	sep #$20
	.a8
	clc
	rts
@sounds:
	plx
@ended:	jmp @waits

; piece_row: In: A = piece. Out: X = its place in PIECES. Changes A. Keeps Y
piece_row:
	rep #$20
	.a16
	and #$00FF
	asl a
	asl a
	asl a
	tax
	sep #$20
	.a8
	rts

; piece_place: In: A = piece. Out: p_at, p_to = its first address, the first one behind it. Changes A, X. Keeps Y
piece_place:
	jsr piece_row
	rep #$20
	.a16
	lda f:PIECES + P_TO,x
	sta <p_at
	clc
	adc f:PIECES + P_BYTES,x
	sta <p_to
	sep #$20
	.a8
	rts

; shares: do two pieces lie over each other? In: A = piece; p_at, p_to = the place of the other one. Out: carry set = it has bytes between them.
; Changes A. Keeps X, Y
shares:
	phx
	jsr piece_row
	rep #$20
	.a16
	lda f:PIECES + P_TO,x
	cmp <p_to
	bcs @no
	adc f:PIECES + P_BYTES,x
	dec a
	cmp <p_at			; its last byte: carry set = not below
	bra :+
@no:	clc
:	sep #$20
	.a8
	plx
	rts

; pieces_there: before an effect is settled: what it lacks is sent at once, in front of all else.
; In:      q_fx = the effect. A8, X8.
; Out:     carry clear = all is there. Carry set = it can not begin now: it is asked for again in the next pictures (hold), or never if its place
;          belongs to the song. p_sent not 0 = something was sent, which took some steps.
; Changes: A, X, Y, p_mine, p_sent, p_asked, held_fx, held_left, what piece_begin, piece_message, list_missing and ring_kept change, and what look
;          changes.
.i8
pieces_there:
	rep #$10
	.i16
	stz <p_sent
	lda have + PIECES_ALWAYS - 1	; (0: the chip fell silent in the middle of its beginning and answers again. What is always there comes first)
	beq @later
	lda <q_fx
	jsr list_of_effect
	beq @there
	stx <p_mine
@look:
	ldx <p_mine
	jsr list_missing
	bcs @there
	cmp <p_piece			; is it on its way?
	beq @send
	pha
	lda <p_piece
	cmp #NO_PIECE
	beq :+
	lda p_asked			; another one is. Of those that effects wait for one comes after the other, all else has to wait
	bne @behind
	jsr piece_dropped
:	pla
	stz <p_again
	jsr piece_begin
	bcs @not
	inc p_asked
@send:
	ldx <m_budget
	bmi @later
	inc <p_sent
	jsr piece_message
	bcs @later
	ldx <pk + K_LEFT
	beq @look			; the next one that it lacks
	; (a recording that sounds must not run dry meanwhile)
	jsr ring_kept
	bra @send
@behind:
	pla
	bra @later
@not:
	lda <p_again
	beq @never
@later:
	jsr hold
	sec
	bra @done
@never:
	jsr held_drop
	sec
	bra @done
@there:
	jsr held_drop
	lda <p_sent
	beq :+
	jsr look			; that took some steps
:	clc
@done:
	sep #$10
	.i8
	rts
.i16
