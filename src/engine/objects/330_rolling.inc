; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 330
; NAME rolling
; BANK 7
; SPRITES 447
; Rolling block (type 330) in Sacred Ground B3 (room 82): it comes out of a block of the wall and rolls along the walls, clockwise around the inside of a
; room: left (state 10), up (20), right (30), down (40), further at each wall. The original's 0x468A90. e_timer2 = the original's picture, 0 to 2, two
; steps each; the sprite has them the other way round for right and down, by the direction of the start.
ROLLING_PULL	= ACCEL($40)
ROLLING_FASTEST	= SPEED($400)

; speed += (ROLLING_MORE) or -= (ROLLING_LESS) the pull, up to the fastest. Out: A = the speed
.macro ROLLING_MORE speed
	.local @known
	lda speed
	clc
	adc #ROLLING_PULL
	cmp #ROLLING_FASTEST + 1
	bmi @known
	lda #ROLLING_FASTEST
@known:	sta speed
.endmacro
.macro ROLLING_LESS speed
	.local @known
	lda speed
	sec
	sbc #ROLLING_PULL
	cmp #.loword(-ROLLING_FASTEST)
	bpl @known
	lda #.loword(-ROLLING_FASTEST)
@known:	sta speed
.endmacro

	ROUTINE rolling
	lda e_state
	cmp #30
	beq @right
	bcs @to_down
	cmp #20
	beq @to_up
	cmp #10
	beq @left
	jmp @first
@to_down:
	jmp @down
@to_up:	jmp @up
; State 10: to the left, until a wall is there
@left:	stz e_yspeed
	ROLLING_LESS e_xspeed
	MOVE_BY_A e_x
	bit e_touch
	bvc @to_turns
	lda #20
	bra @next_down
; State 30: to the right
@right:	stz e_yspeed
	ROLLING_MORE e_xspeed
	MOVE_BY_A e_x
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @to_turns
	lda #40
@next_down:				; from now on up or down
	sta e_state
	HOLD HOLD_DOWN
	jmp @turns
@to_turns:
	jmp @turns
; State 40: down
@down:	cmp #40
	bne @turns
	stz e_xspeed
	ROLLING_MORE e_yspeed
	MOVE_BY_A e_y
	bit e_touch
	bpl @turns
	lda #10
	bra @next_across
; State 20: up
@up:	stz e_xspeed
	ROLLING_LESS e_yspeed
	MOVE_BY_A e_y
	lda e_touch
	and #TOUCH_UP
	beq @turns
	lda #30
@next_across:
	sta e_state
	HOLD HOLD_ACROSS
; The end of every step: its picture
@turns:	unless_tick @picture
	lda e_animtimer
	inc a
	cmp #TIME(2)
	bcc @turn_counted
	lda e_timer2
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_timer2
	lda #0
@turn_counted:
	sta e_animtimer
@picture:
	lda e_timer2
	ldx e_dir
	dex				; DIR_LEFT
	beq @side_known
	eor #$FFFF			; 2 - A
	clc
	adc #3
@side_known:
	cmp e_frame
	beq @end
	sta e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT

; State 0: left or right first
@first:	cmp #0
	bne @turns
	lda e_dir
	cmp #DIR_LEFT
	beq @starts_left
	lda #30
	bra @begins_so
@starts_left:
	lda #10
@begins_so:
	sta e_state
	HOLD HOLD_ACROSS
	lda e_y + 1			; the block that it comes out of, with three clouds behind everything else
	.repeat 5
	lsr a
	.endrepeat
	tay
	lda e_x + 1
	.repeat 5
	lsr a
	.endrepeat
	tax
	lda #0
	jsr change_tile
	bra @turns
