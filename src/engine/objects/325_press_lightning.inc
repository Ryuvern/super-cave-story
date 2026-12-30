; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 325
; NAME press_lightning
; BANK 7
; SPRITES 449 450
; The lightning of the Heavy Press (type 325; src/bosses/8_heavy_press.inc): a ball that glows for 50 steps, then the stroke down to the floor. The
; original's 0x467FE0.
; States: 0 new, 1 the ball (pictures 0 to 2), 10 the stroke (3 to 6: the other sprite). e_timer = steps of the ball, e_animtimer = steps with this picture.
PRESS_BALL	= TIME(50)
PRESS_STROKE	= TIME(2)		; steps for each picture, less 1
PRESS_STROKE_HURTS = 10
PRESS_GROUND	= POS($A800)		; so far below it the stroke ends

	ROUTINE press_lightning
	unless_tick @end
	lda e_state
	dec a
	bne @other
@ball:	lda e_frame			; three pictures, another in each step
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	lda e_timer
	inc a
	sta e_timer
	cmp #PRESS_BALL + 1
	bcs @strikes
@end:	NEXT_OBJECT
; A = e_state - 1, any but 0. 10: the stroke, until its last picture is over
@other:	inc a
	beq @first
	cmp #10
	bne @end
	lda e_animtimer
	inc a
	cmp #PRESS_STROKE + 1
	bcs @next
	sta e_animtimer
	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #6 + 1
	bcs @ends
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
@ends:	OBJECT_ENDS
@first:	inc e_state
	SOUND SOUND_TELEPORT
	jmp @ball
; The ball is over: it strikes, and three clouds rise where it hits the floor
@strikes:
	lda #10
	sta e_state
	stz e_animtimer
	lda #3
	sta e_frame
	lda #PRESS_STROKE_HURTS
	sta e_damage
	SPRITE 450
	SOUND SOUND_LIGHTNING
	NEW_BESIDE 0, PRESS_GROUND
	ldx #3
	lda #0
	CALL_NEAR smoke_right
	NEXT_OBJECT
