; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 214
; NAME spirit_shot
; BANK 2
; Shot of the night spirit (type 214, made by 213): it flies to the right through everything, turns round, and bursts at the first wall on its way
; back. The original's 0x4512A0.
; States: 0 its first step, 1 flies.
SPIRIT_SHOT_PICTURE = TIME(2)
.if STEPS = 50
SPIRIT_SHOT_PULL = ACCEL($19)
SPIRIT_SHOT_PULL_STILL = ACCEL($19)
.else
SPIRIT_SHOT_PULL = 17				; in a step that counts
SPIRIT_SHOT_PULL_STILL = 19			; in the frame without one
.endif

	ROUTINE spirit_shot
	lda e_state
	dec a
	beq @flies
	bpl @ends
	inc e_state
	BITS_ON BIT_NO_WALLS
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_yspeed
	bne @flies
	HOLD HOLD_ACROSS
	bra @flies
@back:	lda e_bits			; walls count from now on
	and #BIT_NO_WALLS
	beq @moves
	BITS_OFF BIT_NO_WALLS
	bra @moves
@bursts:
	jmp @burst
@ends:	NEXT_OBJECT
; State 1: pulled to the left all the time
@flies:	lda e_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP
	bne @bursts
	.if STEPS <> 50
	lda step50
	bne @counts
	lda e_xspeed
	sec
	sbc #SPIRIT_SHOT_PULL_STILL
	sta e_xspeed
	bmi @back
	bra @moves
@counts:
	.endif
	lda e_animtimer
	inc a
	cmp #SPIRIT_SHOT_PICTURE + 1
	bcc @same
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
	lda e_xspeed
	sec
	sbc #SPIRIT_SHOT_PULL
	sta e_xspeed
	bmi @back
@moves:	MOVE_X
	MOVE_Y
@end:	NEXT_OBJECT


@burst:					; there where this step takes it
	lda e_xspeed
	sec
	sbc #SPIRIT_SHOT_PULL
	sta e_xspeed
	MOVE_X
	MOVE_Y
	NEW_HERE
	lda #24
	ldx #4
	CALL_NEAR smoke_right
	SOUND SOUND_WALL
	OBJECT_ENDS
