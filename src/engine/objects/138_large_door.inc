; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 138
; NAME large_door
; BANK 2
; Half of a large door (type 138, in Labyrinth I and in the Sand Zone), to the left the left one: a script lets it slide open (state 10), a pixel in
; every eighth step. The original's 0x442590. There the frame of the door hides what has slid past it (the picture gets narrower, and the left
; half's object stays where it is). Here both halves' objects slide, and the drawing takes the columns away that have gone past the frame (e_own_10,
; src/sprites/cuts.s): the picture is the same.
; States: 0 new, 1 is shut, 10 begins to open, 11 slides. e_timer = steps of its way, e_xmark = where it stood.
DOOR_COLUMNS	= $4000				; CUT_COLUMNS: e_own_10 counts columns, at the picture's left edge
DOOR_RIGHT	= $8000				; CUT_RIGHT: ... at its right one
LARGE_DOOR_STEP	= 8				; TIME(8)
LARGE_DOOR_OPEN	= TIME(104)

	ROUTINE large_door
	lda e_state
	dec a
	bne @other
@end:	NEXT_OBJECT
@other:	bpl :+
	jmp @first
:
	cmp #11 - 1
	beq @slides
	cmp #10 - 1
	bne @end
	inc e_state
	stz e_timer
	BITS_ON BIT_NO_WALLS
@slides:
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	and #LARGE_DOOR_STEP - 1
	bne @end
	SOUND SOUND_QUAKE
	lda e_timer
	cmp #LARGE_DOOR_OPEN
	beq @gone
	.repeat 3
	lsr a
	.endrepeat
	ldx e_dir
	dex				; DIR_LEFT
	beq :+
	ora #DOOR_RIGHT
:	ora #DOOR_COLUMNS
	sta e_own_10
	THIS_HANDLE
	jsr object_cut
	lda e_timer
	.repeat 6			; a pixel for 8 steps
	asl a
	.endrepeat
	ldx e_dir
	dex				; DIR_LEFT
	beq @left
	clc
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	adc #0
	sta e_x + 2
	NEXT_OBJECT
@left:	eor #$FFFF
	sec
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	sbc #0
	sta e_x + 2
	NEXT_OBJECT
@gone:	OBJECT_ENDS
@first:	inc e_state
	lda e_dir
	dec a
	beq @to_right
	lda e_x				; the map holds each half 8 pixels too far from the other
	sec
	sbc #POS(8 * PIXEL)
	sta e_x
	bcs @here
	dec e_x + 2
	bra @here
@to_right:
	lda e_x
	clc
	adc #POS(8 * PIXEL)
	sta e_x
	bcc @here
	inc e_x + 2
@here:	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	NEXT_OBJECT
