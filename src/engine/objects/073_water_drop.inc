; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 73
; NAME water_drop
; BANK 2
; SPRITES 76 77
; SMALL
; Drop of water, or of lava (to the right) (type 73): it falls and glitters until it meets a wall, the ground or water. The original's 0x435FC0.
; The sprinkler (72) and others throw it.
; In the game the pool has it (src/pools). e_timer = steps that it has lived: in the first ten it can leave the water that it was splashed from.
; e_own (water_drop_flies) = 1: its first step is behind it.
WATER_DROP_FALL	= ACCEL($20)
WATER_DROP_FASTEST = SPEED($5FF)
OWN_FIELDS
OWN "water_drop_flies", 2

	ROUTINE water_drop
	lda e_own
	bne @falls
	jmp @first
@falls:	lda e_yspeed
	clc
	adc #WATER_DROP_FALL
	cmp #WATER_DROP_FASTEST + 1
	bmi :+
	lda #WATER_DROP_FASTEST
:	sta e_yspeed
	unless_tick @moves
	lda #5
	jsr random_below
	sta e_frame
	PICTURE_CHANGED
	inc e_timer
@moves:	lda e_timer
	cmp #TIME(10) + 1
	bcc @flies
	lda e_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_WATER
	bne @ends
@flies:	MOVE_X
	MOVE_Y
	lda map_height			; below the room? A row has 32 half pixels
	.repeat 5
	asl a
	.endrepeat
	cmp e_y + 1
	beq @edge
	bpl @end
@ends:	OBJECT_ENDS
@edge:	lda e_y
	and #$00FF
	bne @ends
@end:	NEXT_OBJECT

; New: the drop of lava gets its own sprite, and the drawing knows which way it moves
@first:	inc e_own
	lda e_dir
	bne :+
	SPRITE 77
:	ldy #.loword(CHAIN_CLOSER | HOLD_DOWN)
	lda e_xspeed
	beq :+
	ldy #.loword(CHAIN_CLOSER | HOLD_ACROSS | HOLD_DOWN)
:	tya
	ldx e_behind
	ora f:RECORDS + r_draw,x
	sta f:RECORDS + r_draw,x
	jmp @falls
