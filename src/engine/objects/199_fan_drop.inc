; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 199
; NAME fan_drop
; BANK 2
; SMALL
; Drop in a current of air or water (type 199): fans (96 to 99), the generator 219 and the Core make them. It flies straight on in its direction
; with a speed of its own and is gone after its last picture. The original's 0x44E400. In the game the pool has it (src/pools).
.include "shared_moves.inc"
FAN_DROP_PICTURE = TIME(6)

	ROUTINE fan_drop
	lda e_state
	beq @first
@flies:	MOVE_X
	MOVE_Y
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #FAN_DROP_PICTURE + 1
	bcc @same
	inc e_frame
	lda e_frame
	cmp #5
	bcs @gone
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS

@first:	inc e_state
	lda #3
	jsr random_below
	sta e_frame
	PICTURE_CHANGED
	jsr @speed			; whichever way it flies, the original draws a speed for both
	ldx e_dir
	beq @right
	dex
	bne @across_known
	eor #$FFFF
	inc a
@right:	sta e_xspeed
@across_known:
	jsr @speed
	ldx e_dir
	cpx #DIR_UP
	beq @up
	bcc @known
	cpx #DIR_DOWN
	beq @down
	bra @known			; no such way: it stays
@up:
	eor #$FFFF
	inc a
@down:	sta e_yspeed
	HOLD HOLD_DOWN
	jmp @flies
@known:	HOLD HOLD_ACROSS
	jmp @flies

	; A = random(4, 8) * $100, a speed for this build. Changes X, Y, t_1, t_3
@speed:	lda #5
	jsr random_below
	clc
	adc #4
	xba
	SPEED_IS_A
	rts
