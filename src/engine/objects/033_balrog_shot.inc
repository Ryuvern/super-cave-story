; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 33
; NAME balrog_shot
; BANK 2
; What flies up when Balrog (36) lands (type 33): it bounces along the floor until it touches a wall, for 250 steps at most, and ends in a puff.
; The original's 0x42CAC0. Its maker gives it its speeds.
; e_timer = steps it has lived. Eight are there at once.
.include "shared_moves.inc"

BALROG_SHOT_FALL = ACCEL($2A)
BALROG_SHOT_JUMP = LAUNCH_400_2A
BALROG_SHOT_LIFE = TIME(250)
BALROG_SHOT_PICTURE = TIME(2)

	ROUTINE balrog_shot
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT	; N stays that of e_touch
	bne @wall
	bmi @bounces
@flies:	lda e_yspeed
@up:	clc
	adc #BALROG_SHOT_FALL
	sta e_yspeed
	MOVE_BY_N e_y
	MOVE_X
	unless_tick @new
	lda e_timer
	beq @first
	inc a
	cmp #BALROG_SHOT_LIFE + 1
	bcs @old
	sta e_timer
@counted:
	lda e_animtimer
	inc a
	cmp #BALROG_SHOT_PICTURE + 1
	bcs @picture
	sta e_animtimer
@end:	NEXT_OBJECT
	.if STEPS <> 50
@new:	lda e_timer			; its first frame can be one without a tick
	bne @end
	bra @holds
	.endif
; The floor throws it up, always with the same speed
@bounces:
	HOLD_ON HOLD_DOWN
	lda #.loword(-BALROG_SHOT_JUMP)
	bra @up
@old:	; it ends where it would be after this step: there it is
@wall:	NEW_HERE
	EFFECT EFFECT_STOP
	THIS_HANDLE			; OBJECT_ENDS, near enough for the branches
	jsr object_ends
	bra @end
; Its first step: what the drawing has to know of its two speeds (HOLD)
@first:	inc e_timer
@holds:	lda #CHAIN_CLOSER | HOLD_DOWN	; it falls from here on, also when its first speed just comes out as 0
	ldx e_xspeed
	beq @no_way_across
	ora #HOLD_ACROSS
@no_way_across:
	ldx e_behind
	ora f:RECORDS + r_draw,x
	sta f:RECORDS + r_draw,x
	lda e_timer
	bne @counted
	NEXT_OBJECT
@picture:
	stz e_animtimer
	lda e_frame			; 0 and 1
	eor #1
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
