; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Resting by type and state: an object whose routine does nothing while Quote
; is far away is taken out of both walks, and comes back when he is near. The table is rest_made.inc, made by make_rest.py. Only in a build with -D
; RESTING=1: the comparison build has none of this.
;	rest_start	nothing rests: from list_open, for every room
;	rest_wake	before the first walk: who has to run again in this step
;	rest_look	behind everything else of a step: who may rest from the next step on
;			It also takes those that rest far from the screen out of the drawing's chain, and brings them back (REST_UNSEEN)
;	REST_ALL	a bit of rest_slice: at the next rest_wake everything wakes (the water's level sets it). Tiles that change wake who is near: void_boxes
; Whoever writes into the record of another object, or hits it, calls object_wake for it; a bit that is left here is cleaned up.
;
; For all routines here: SA-1, A and X 16 bits. "DB, D as in LISTS" = as ENTER_LISTS (engine.inc) leaves them; rest_wake and rest_look are called with
; DB = 0 and any D, which come back. A, X, Y and the flags are lost unless a head says "keeps".
.include "engine.inc"
.ifdef RESTING
.import cam_x, cam_y
.import object_woken, relink_woken, link_woken, wake_all
.export rest_start, rest_wake, rest_look

.segment "ENGINE_DATA"
.include "rest_made.inc"
REST_ROW	= 12
ROWS		= rest_rows - 1		; a row's number is odd, so that r_go says who rests by the table (wake_all, object_become)
REST_ON_SCREEN	= 1
REST_FULL	= 2
REST_STATE_RUNS	= 4
bit_of:	.word 1, 2, 4, 8, 16, 32, 64, 128

.segment "ENGINE"
BITS		= .loword(REST_BITS)
NOTES		= .loword(REST_NOTES)
.assert ^REST_BITS = ^RECORDS .and ^REST_NOTES = ^RECORDS, error, "With the records in one bank"
.assert REST_NOTES = REST_BITS + 32, error, "rest_start clears both"
.assert ^TURNS = ^RECORDS, error, "... and sets this"
REST_WALK	= 4			; so many objects it passes in a step, at most: those that rest already or have no row. One with a row is enough for a step
REST_SLICE	= 4			; bytes of REST_BITS in a step: an eighth
SCREEN_REACH	= 96 + REST_MARGIN	; what does not rest in the picture is off the screen from so far beside it
; One that rests so far beside the screen is in nobody's way: the drawing would pass it in every frame, 33 cycles. 96 pixels: what the drawing itself
; keeps for the largest pictures; the rest: what the camera moves in eight steps, 16 pixels in each. It has REST_UNSEEN in its field go, where its row
; is (list.s, seen)
UNSEEN_REACH	= 96 + 8 * CAMERA_FAST
CAMERA_FAST	= 16			; pixels in a step. Faster, and more than an eighth of all that rest are looked at: two eighths for less than twice as far, and so on
QUOTE_FAST	= 6			; half pixels in a step. At 60 steps he walks 1.3 pixels and falls 2.5: so 5 at most

; The helpers' locals: no routine of a type runs while these do
rs_row		= h_2
rs_flags	= h_3
rs_state	= t_8			; inside rest_row only
rs_all		= h_how
rs_dx		= way_x
rs_list		= way_x + 2		; three handles, up to way_y + 3
rs_woken	= h_range_x
REST_LISTED	= 3			; so many are woken one by one; for more the walks' ways are made anew in one pass
rs_i		= h_at_x
rs_word		= h_at_x + 2
rs_n		= h_count
; All of them are in the block from w_masks to w_reached_y, and `<rs_row` finds them only in the page LISTS
.assert .hibyte(w_masks) = .hibyte(LISTS) .and .hibyte(w_reached_y + 5) = .hibyte(LISTS), error, "rest.s reads its locals through the direct page"
.assert .hibyte(rest_at) = .hibyte(LISTS) .and .hibyte(rest_noted) = .hibyte(LISTS), error, "... and its variables"

; The bits: record n has bit n / 8 of the slice n mod 8, four bytes for each slice. So neighbours, which a room's list makes of the objects
; that stand together, are asked in different steps: 22 of them in one step cost 6,300 cycles.

; rest_start: nobody rests, and nothing is noted. D, DB as ENTER_LISTS leaves them. Leaves X negative, which list_open uses. Keeps Y. Changes A.
rest_start:
	ldx #32 + REST_NOTE - 2
@clear_bits:
	stz a:BITS,x
	dex
	dex
	bpl @clear_bits
	stz <rest_at
	stz <rest_slice
	stz <rest_noted
	lda #2				; a wall of light takes its second picture in the room's first step, a fan in its second one: as the original's
	sta a:.loword(TURNS)
	rts

; rest_row: the row of the table for object X as it is now. C = 0: X = the row, Y = the object. C = 1: it has none, X is still the object.
; DB, D as in LISTS. Changes A, Y, t_8.
rest_row:
	lda a:REC + r_type,x
	asl a
	txy
	tax
	lda f:rest_index,x
	beq @none
	tax
	lda a:REC + r_state,y
	sta <rs_state
@row:	lda f:ROWS,x
	cmp <rs_state
	beq @found
	inc a				; $FFFF: any state
	beq @found
	lda f:ROWS + 2,x
	bmi @none			; the type's last one
	txa
	clc
	adc #REST_ROW
	tax
	bra @row
@none:	tyx
	sec
	rts
@found:	clc
	rts

; rest_far: may object Y rest where it is, by row X? C = 0: yes, Quote is outside of both distances, and it is off the screen if it has to be. C = 1:
; no. Quote's place is that of this step's rest_wake. DB, D as in LISTS. Keeps X, Y. Changes A, rs_dx. 43 cycles when he is far away in x and it may
; rest on the screen, 79 when it is off the screen.
.macro APART field, quote		; half pixels from middle to middle. A place may be negative: over the room's upper edge, or left of it
	lda a:REC + field + 1,y
	sec
	sbc <quote
	bpl :+
	eor #$FFFF
	inc a
:
.endmacro
rest_far:
	APART r_x, rest_px
	cmp f:ROWS + 4,x		; its routine looks at him while he is nearer in x and in y
	bcc @near_x
	cmp f:ROWS + 8,x		; ... and the program tests him against it
	bcc @contact_x
@outside:
	lda f:ROWS + 2,x
	lsr a				; REST_ON_SCREEN
	bcc @screen
	clc
	rts
@near_x:
	sta <rs_dx			; near in x, so y decides; the contact has a distance of its own
	APART r_y, rest_py
	cmp f:ROWS + 6,x
	bcc @no
	cmp f:ROWS + 10,x
	bcs @outside
	lda <rs_dx
	cmp f:ROWS + 8,x
	bcs @outside
@no:	sec
	rts
@contact_x:
	APART r_y, rest_py
	cmp f:ROWS + 10,x
	bcs @outside
	sec
	rts
@screen:
	lda a:REC + r_x + 1,y		; it may rest only off the screen: x
	cmp #$8000
	ror a				; whole pixels
	sec
	sbc f:cam_x
	clc
	adc #SCREEN_REACH
	cmp #256 + 2 * SCREEN_REACH
	bcs @off
	lda a:REC + r_y + 1,y
	cmp #$8000
	ror a
	sec
	sbc f:cam_y
	clc
	adc #SCREEN_REACH
	cmp #224 + 2 * SCREEN_REACH
	bcs @off
	sec
	rts
@off:	clc
	rts

; What a step must not have changed in an object that may rest: these fields, and with REST_FULL those too that a routine counts and keeps. The ones
; that change most often come first: a comparison ends at the first difference
NOTE_TYPE	= 0
NOTE_STATE	= 2
NOTE_ALWAYS	= 4
NOTE_FULL	= NOTE_ALWAYS + 2 * 8
.assert NOTE_FULL + 2 * 14 = REST_NOTE, error, "REST_NOTES has a word for each of them"
.macro NOTE_THEM at, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14
	.ifnblank f1
	lda a:REC + f1,x
	sta a:NOTES + at
	NOTE_THEM (at + 2), f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14
	.endif
.endmacro
.macro SAME_THEM no, at, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14
	.ifnblank f1
	lda a:REC + f1,x
	cmp a:NOTES + at
	bne no
	SAME_THEM no, (at + 2), f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14
	.endif
.endmacro

; rest_note: keeps what object Y is like, by the row X, for the next step's rest_same. DB, D as in LISTS. Keeps Y. Leaves X = Y. Changes A.
rest_note:
	lda f:ROWS + 2,x
	tyx
	stx <rest_noted
	and #REST_FULL
	beq :+
	NOTE_THEM NOTE_FULL, r_timer, r_animtimer, r_frame, r_timer2, r_xmark, r_xmark + 2, r_ymark, r_ymark + 2, r_own, r_own_2, r_own_4, r_own_6, r_own_8, r_own_10
:	lda a:REC + r_type,x
	sta a:NOTES + NOTE_TYPE
	lda a:REC + r_state,x
	sta a:NOTES + NOTE_STATE
	NOTE_THEM NOTE_ALWAYS, r_x, r_x + 2, r_y, r_y + 2, r_xspeed, r_yspeed, r_touch, r_shaking
	rts

; rest_same: C = 0: object X is still like that, by rs_flags (the row's REST_*). C = 1: it is not. DB, D as in LISTS. Keeps X, Y. Changes A.
rest_same:
	lda <rs_flags
	and #REST_FULL
	beq :+
	SAME_THEM @other, NOTE_FULL, r_timer, r_animtimer, r_frame, r_timer2, r_xmark, r_xmark + 2, r_ymark, r_ymark + 2, r_own, r_own_2, r_own_4, r_own_6, r_own_8, r_own_10
:	lda <rs_flags
	and #REST_STATE_RUNS
	bne @always
	lda a:REC + r_state,x
	cmp a:NOTES + NOTE_STATE
	beq @always
@other:	sec
	rts
@always:
	SAME_THEM @other, NOTE_ALWAYS, r_x, r_x + 2, r_y, r_y + 2, r_xspeed, r_yspeed, r_touch, r_shaking
	clc
	rts

; rest_bit: Y = the byte of object X in REST_BITS (even), A = its bit in that word. Any D, any DB. Keeps X.
rest_bit:
	phx
	txa
	asl a
	xba				; the number of its record, up to 255
	pha
	and #$0007
	asl a
	asl a
	tay				; its slice
	pla
	lsr a
	lsr a
	lsr a				; its bit there, 0 to 31
	cmp #16
	bcc :+
	iny
	iny
:	and #$000F
	cmp #8
	bcc :+
	and #$0007
	asl a
	tax
	lda f:bit_of,x
	xba
	plx
	rts
:	asl a
	tax
	lda f:bit_of,x
	plx
	rts

; rest_look: the object that it noted in the step before rests now if this step has changed nothing in it; then it notes the next one. DB = 0. Changes
; A, X, Y, t_*, rs_*.
rest_look:
	lda water_moves
	beq :+
	lda #REST_ALL			; the level of the water is something that every object looks at
	tsb rest_slice
	stz rest_noted
	rts
:
	.if STEPS <> 50			; in a frame that does not count a clock stands still, and who only waits for it looks like one that rests: such a frame
	lda f:step50			; proves nothing. What was noted stays, and the next frame counts
	bne :+
	rts
:
	.endif
	ENTER_LISTS
	ldx <rest_noted
	beq @go_on
	stz <rest_noted
	lda a:REC + r_type,x
	cmp a:NOTES + NOTE_TYPE
	bne @go_on			; gone, or another one in its record
	lda a:REC + r_place,x
	bmi @go_on
	jsr rest_row
	bcs @go_on
	lda f:ROWS + 2,x
	sta <rs_flags
	stx <rs_row
	jsr rest_far
	bcs @go_on
	tyx
	jsr rest_same
	bcs @go_on
	jsr rest_bit
	ora a:BITS,y
	sta a:BITS,y
	jsr object_rest
	lda <rs_row
	sta a:REC + r_go,x		; its type and state stay as they are while it rests, and nobody else needs this field: rest_wake has no row to look for
@go_on:
	lda #REST_WALK			; then the next one that could rest: it is noted now and asked in the next step
	sta <rs_n
	ldx <rest_at
	beq @first
	lda a:REC + r_type,x
	bpl @one
@first:	ldx a:REC + r_next		; record 0 is both ends of the list
@one:	txy
	beq @end
	lda a:REC + r_type,x
	bmi @next
	lda a:REC + r_place,x
	bmi @next
	jsr rest_row
	bcs @next
	jsr rest_far
	bcs @no
	jsr rest_note
@no:	tyx
	lda a:REC + r_next,x
	tax
	bra @end
@next:	lda a:REC + r_next,x
	tax
	dec <rs_n
	bne @one
@end:	stx <rest_at
	LEAVE_LISTS
	rts

; far_or_near: object Y, which rests on: is it far from the screen? Then it leaves the drawing's chain, if it is in it and the link before it has no
; flags for it (they would be lost); else it comes back. DB, D as in LISTS. Keeps Y. Changes A, X, t_1. 37 cycles when it is far in x and out already.
far_or_near:
	lda a:REC + r_x + 1,y		; x on the screen, with UNSEEN_REACH at both sides
	cmp #$8000
	ror a				; whole pixels
	sec
	sbc <rest_cx
	clc
	adc #UNSEEN_REACH
	cmp #256 + 2 * UNSEEN_REACH
	bcs @unseen
	lda a:REC + r_y + 1,y		; y the same
	cmp #$8000
	ror a
	sec
	sbc <rest_cy
	clc
	adc #UNSEEN_REACH
	cmp #224 + 2 * UNSEEN_REACH
	bcs @unseen
	lda a:REC + r_go,y		; it can be seen: back into the chain, if it is out
	bpl @done
	tyx
	jsr seen
	txy
	bra @done
@unseen:
	lda a:REC + r_go,y
	bmi @done
	ldx a:REC + r_behind,y
	cpx #NOT_DRAWN			; nobody sees it anyway
	beq @done
	lda a:REC + r_draw,x
	bmi @done			; the link before it holds flags for it: they would be lost
	tyx
	jsr hide_here
	lda a:REC + r_go,x
	ora #REST_UNSEEN
	sta a:REC + r_go,x
	txy
@done:	rts

; rest_wake: of the objects that rest by the table, an eighth is looked at: whoever may not rest any more runs again from this step on.
; When Quote or the camera moves faster, as many eighths as his way in this step has of the usual ones: so between two looks at one object he has gone
; no further than REST_MARGIN, however fast he was, and a hit that throws him does not have all of them looked at in the fullest steps.
; All wake when REST_ALL is set. DB = 0. Changes A, X, Y, t_*, rs_*.
; THIS_MOVED: rs_all grows to the number of eighths that this way asks for: 1 for a way below `fast` in a step, 2 from there on, one more for each
; further `fast` - 1, all 8 at most. `before` = the place now
.macro THIS_MOVED place, before, fast
	.local @more, @most, @usual
	lda f:place
	tax
	sec
	sbc before
	stx before
	bpl :+
	eor #$FFFF
	inc a
:	cmp #fast
	bcc @usual
	ldx #1
@more:	inx
	sbc #fast - 1			; carry is set
	cpx #8				; all of them
	bcs @most
	cmp #fast
	bcs @more
@most:	cpx rs_all
	bcc @usual
	stx rs_all
@usual:
.endmacro
rest_wake:
	lda boxes_void			; a shot or a script has changed tiles: who rests beside them runs in this step already. What the objects change
	cmp #BOXES_BETWEEN		; themselves, far_walk_after finds
	bne :+
	jsr void_boxes
	lda #BOXES_TOLD			; Quote's walls and the boss look for themselves in this step (step_player_walls, step_boss): cleared here, a block that a
	sta boxes_void			; shot has taken away would stand on for Quote until he comes to other tiles. far_walk_after clears it
:	lda #1
	sta rs_all
	THIS_MOVED p_x + 1, rest_px, QUOTE_FAST		; eight steps of at most 5 half pixels: the 20 pixels of REST_MARGIN
	THIS_MOVED p_y + 1, rest_py, QUOTE_FAST
	THIS_MOVED cam_x, rest_cx, CAMERA_FAST
	THIS_MOVED cam_y, rest_cy, CAMERA_FAST
	stz rs_woken
	lda rest_slice
	bpl :+
	jmp @all
:	lda resting
	bne :+
	rts
:	ENTER_LISTS
	ldy <rest_slice
	lda <rs_all			; so many eighths
	.assert REST_SLICE = 4, error
	asl a
	asl a
	adc <rest_slice
	sta <rs_n			; behind the last byte. Over the end it goes on at the first one
	and #31
	sta <rest_slice
@word:	lda a:BITS,y
	beq @none
	sta <rs_word
	sty <rs_i
	; The record of the word's first bit: the slice's number, and 128 further in its second word
	tya
	asl a
	asl a
	asl a
	asl a
	asl a
	.assert REST_SLICE * 32 = RECORD_SIZE, error
	bit #2 * 32
	beq :+
	eor #(2 * 32) | (16 * 8 * RECORD_SIZE)
:	tay
@bit:	lsr <rs_word
	bcc @clear
	lda a:REC + r_type,y
	bmi @stale
	lda a:REC + r_place,y
	bpl @stale			; somebody else has woken it
	lda a:REC + r_go,y		; its row (rest_look)
	beq @stale			; ... and it rests for another reason now (object_rest)
	and #.loword(~REST_UNSEEN)
	tax
	jsr rest_far
	bcs @wakes
	jsr far_or_near
	bra @clear
@wakes:
	ldx <rs_woken			; noted for the walks' ways, as long as the list has room; all are counted
	cpx #2 * REST_LISTED
	bcs :+
	sty <rs_list,x
:	inx
	inx
	stx <rs_woken
	tyx
	jsr object_woken
	txy
@stale:	tyx				; it does not rest by the table any more: its bit goes
	jsr rest_bit
	eor #$FFFF
	and a:BITS,y
	sta a:BITS,y
	txy
@clear:	tya				; the slice's next record: eight further
	clc
	adc #8 * RECORD_SIZE
	tay
	lda <rs_word
	bne @bit
	ldy <rs_i
@none:	iny
	iny
	cpy <rs_n
	bcs @ways
	cpy #32
	bcc :+
	lda <rs_n
	sbc #32
	beq @ways
	sta <rs_n
	ldy #0
:	jmp @word
	; The walks' ways to those that woke
@ways:	ldx <rs_woken
	beq @done
	cpx #2 * REST_LISTED + 1
	bcs @many
@each:	dex
	dex
	stx <rs_woken
	lda <rs_list,x
	tax
	jsr link_woken
	ldx <rs_woken
	bne @each
	bra @done
@many:	jsr relink_woken
@done:	LEAVE_LISTS
	rts
	; REST_ALL
@all:	and #.loword(~REST_ALL)
	sta rest_slice
	lda resting
	beq @nobody
	ENTER_LISTS
.repeat 16, N
	stz a:BITS + 2 * N
.endrepeat
	jsr wake_all
	LEAVE_LISTS
@nobody:
	rts
.endif
