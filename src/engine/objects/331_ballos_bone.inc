; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 331
; NAME ballos_bone
; BANK 7
; A bone that 332 throws up in the fights with Ballos (type 331): it bounces off the floor once (state 1) and breaks when it comes down again (10). The
; original's 0x468D70.
; States: 0 new, 1 has not touched the floor, 10 has bounced. e_animtimer = steps with this picture.
; It never lies on the floor, so it falls by hand and not by FALL.
.include "shared_moves.inc"
PRIEST_BONE_FALL	= ACCEL($40)
PRIEST_BONE_FASTEST	= SPEED($5FF)
PRIEST_BONE_TURNS	= TIME(3)

	ROUTINE ballos_bone
	lda e_state
	jeq @first
	bit e_touch
	jmi @floor			; TOUCH_FLOOR
@falls:	lda e_yspeed
	clc
	adc #PRIEST_BONE_FALL
@moves:	cmp #PRIEST_BONE_FASTEST + 1
	bmi :+
	lda #PRIEST_BONE_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	MOVE_X
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #PRIEST_BONE_TURNS + 1
	bcs @turns
	sta e_animtimer
@end:	NEXT_OBJECT
@turns:	stz e_animtimer
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne @at_wall
@spins:	lda e_frame
	inc a
	ldx e_dir
	dex				; DIR_LEFT: the only way that 332 throws them
	beq :+
	dec a
	dec a
:	and #3
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
@at_wall:				; it falls down along the wall: it may not shake against it
	HOLD HOLD_DOWN
	bra @spins

@first:	inc e_state
	HOLD_BY_SPEED
	HOLD_ON HOLD_DOWN
	bit e_touch
	jpl @falls
; The floor for the first time: up again
@bounces:
	lda #10
	sta e_state
	HOLD_ON HOLD_DOWN
	lda #.loword(PRIEST_BONE_FALL - LAUNCH_200_40)
	jmp @moves
@floor:	lda e_state
	cmp #10
	bne @bounces
	NEW_HERE
	EFFECT EFFECT_STOP
	OBJECT_ENDS
