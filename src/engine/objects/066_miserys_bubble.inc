; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 66
; NAME miserys_bubble
; BANK 1
; Misery's bubble (type 66): it flies to the object with the event 1000 (Toroko, in the Shack), takes it away and rises to the upper left.
; The original's 0x4342B0. States: 0 new, 1 flies to that one, 2 rises with it.
; e_xmark, e_ymark = where that one stood when the bubble began. The sprite has the original's first two pictures in the other order.
.include "shared_far.inc"
BUBBLE_FETCHES	= 1000
BUBBLE_FAST	= SPEED($400)
BUBBLE_PULL	= ACCEL($20)
BUBBLE_FASTEST	= SPEED($5FF)
BUBBLE_NEAR	= POS($600)
BUBBLE_GONE	= POS($1000)		; so far above the room

	ROUTINE miserys_bubble
	lda e_state
	dec a
	jne @other
@flies:	unless_tick @there
	lda e_animtimer			; two pictures, two steps each
	inc a
	cmp #TIME(1) + 1
	bcc @same
	lda e_frame
	and #1
	eor #1
	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@there:	WITHIN e_x, e_xmark, BUBBLE_NEAR, @moves
	WITHIN e_y, e_ymark, BUBBLE_NEAR, @moves
	lda #2
	sta e_state
	sta e_frame
	PICTURE_CHANGED
	lda #BUBBLE_FETCHES
	jsr object_of_event
	bcs :+
	jsr object_delete
:	SOUND SOUND_BUBBLING
@moves:	MOVE_X
	MOVE_Y
	NEXT_OBJECT

@other:	bmi @first
	dec a
	bne @moves
	lda e_xspeed			; away with it
	sec
	sbc #BUBBLE_PULL
	cmp #.loword(-BUBBLE_FASTEST)
	bpl :+
	lda #.loword(-BUBBLE_FASTEST)
:	sta e_xspeed
	lda e_yspeed
	sec
	sbc #BUBBLE_PULL
	cmp #.loword(-BUBBLE_FASTEST)
	bpl :+
	lda #.loword(-BUBBLE_FASTEST)
:	sta e_yspeed
	lda e_y + 1
	bpl :+
	cmp #.loword(-BUBBLE_GONE / 256)
	bcc @gone
:	unless_tick @moves_too
	ANIMATE TIME(3), 2, 3
@moves_too:
	jmp @moves
@gone:	OBJECT_ENDS

; New: it looks for that one, and flies to where it is now. As long as there is none it stays new
@first:	lda e_frame
	bne :+
	inc e_frame			; the original's picture 0
	PICTURE_CHANGED
:	lda #BUBBLE_FETCHES
	jsr object_of_event
	bcs @moves_too
	lda f:RECORDS + r_x,x
	sta e_xmark
	sec
	sbc e_x
	sta way_x
	lda f:RECORDS + r_x + 2,x
	sta e_xmark + 2
	sbc e_x + 2
	sta way_x + 2
	lda f:RECORDS + r_y,x
	sta e_ymark
	sec
	sbc e_y
	sta way_y
	lda f:RECORDS + r_y + 2,x
	sta e_ymark + 2
	sbc e_y + 2
	sta way_y + 2
	jsr angle_of
	THROW BUBBLE_FAST
	inc e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @flies
