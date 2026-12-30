; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 56
; NAME beetle_brown
; BANK 3
; Beetle, brown (type 56), in the Sand Zone: it flies from wall to wall, and leaves a wall only when Quote is in front of it at its height.
; The original's 0x4311D0.
; States: 0 new, 1 flies left, 2 on the left wall, 3 flies right, 4 on the right wall. While it shakes from a hit it flies at half speed.
BEETLE_PULL	= ACCEL($10)
BEETLE_FASTEST	= SPEED($400)
BEETLE_HIGH	= POS($1000)
BEETLE_SEES	= POS($20000)
BEETLE_PICTURE	= TIME(1)

; Pictures 1 and 2 in turn, two steps each. Changes A, X
.macro BEETLE_FLUTTERS
	.local @same, @end
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #BEETLE_PICTURE + 1
	bcc @same
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #1
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@end:
.endmacro
; At the wall: it holds on to it and looks back: state `number`, direction `direction`. That is the end of its step
.macro BEETLE_HOLDS_ON number, direction
	lda #number
	sta e_state
	stz e_frame
	stz e_xspeed
	.if direction
	lda #direction
	sta e_dir
	.else
	stz e_dir
	.endif
	PICTURE_CHANGED
	HOLD 0
	NEXT_OBJECT
.endmacro

	ROUTINE beetle_brown
	lda e_state
	lsr a
	bcs @flies
	beq @to_first
	lda e_y + 1			; on a wall: most of them, most of the time he is at another height
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, BEETLE_HIGH, BEETLE_HIGH, @stays
	jmp @same_height
@stays:	NEXT_OBJECT
@to_first:
	jmp @first
@to_right:
	jmp @right

@flies:	bne @to_right			; state 3
	lda e_xspeed
	sec
	sbc #BEETLE_PULL
	cmp #.loword(-BEETLE_FASTEST)
	bpl :+
	lda #.loword(-BEETLE_FASTEST)
:	sta e_xspeed
	ldx e_shaking
	bne @slow
@goes_left:
	MOVE_BY_A e_x
	BEETLE_FLUTTERS
	bit e_touch
	bvs @at_left
	NEXT_OBJECT
@slow:	cmp #$8000			; half of it, towards 0
	bcc :+
	inc a
	cmp #$8000
:	ror a
	bra @goes_left
@at_left:
	BEETLE_HOLDS_ON 2, DIR_RIGHT

; 3: the same to the right
@right:	lda e_xspeed
	clc
	adc #BEETLE_PULL
	cmp #BEETLE_FASTEST + 1
	bmi :+
	lda #BEETLE_FASTEST
:	sta e_xspeed
	ldx e_shaking
	bne @slow_right
@goes_right:
	MOVE_BY_A e_x
	BEETLE_FLUTTERS
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcs @at_right
	NEXT_OBJECT
@slow_right:
	cmp #$8000
	bcc :+
	inc a
	cmp #$8000
:	ror a
	bra @goes_right
@at_right:
	BEETLE_HOLDS_ON 4, DIR_LEFT

; It sits on a wall, and he is at its height: is he on the side that it looks to, and less than 256 pixels away?
@same_height:
	lda e_state
	cmp #2
	bne @right_wall
	WITHIN_ANY e_x, p_x, BEETLE_SEES, 0, @waits
	lda #3
	bra @leaves
@right_wall:
	lda e_x				; he is on its left, and nearer than that. X = the distance less 1
	clc
	sbc p_x
	tax
	lda e_x + 2
	sbc p_x + 2
	bmi @waits
	cmp #.hiword(BEETLE_SEES - 1)
	bcc :+
	bne @waits
	cpx #.loword(BEETLE_SEES - 1)
	bcs @waits
:
	lda #1
@leaves:
	sta e_state
	stz e_animtimer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_ACROSS
@waits:	NEXT_OBJECT
@first:	lda #1				; it only chooses its way
	ldx e_dir
	cpx #DIR_LEFT
	beq :+
	lda #3
:	sta e_state
	HOLD HOLD_ACROSS
	NEXT_OBJECT
