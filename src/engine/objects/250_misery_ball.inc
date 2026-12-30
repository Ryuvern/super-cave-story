; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 250
; NAME misery_ball
; BANK 5
; BETWEEN x=ball_rest_x y=ball_rest_y
; Misery's black ball (type 250, made by 247): it chases Quote across and swings up and down around the height where it began. Right above him it
; stands still, flickers and turns into black lightning (251). e_ymark = that height. The original's 0x457180.
; States: 0 its first step, 1 chases him, 10 and 11 stands still for 10 steps.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "ball_rest_x", 2
OWN "ball_rest_y", 2
BALL_PULL	= POS($10)
BALL_FASTEST	= POS($200)
BALL_LIFTS	= POS($20)
BALL_HIGHEST	= POS($200)	; its fastest up and down
BALL_ABOVE	= POS($1000)		; so near to him across it stops
BALL_PICTURE	= TIME(2)
BALL_WAITS	= TIME(10)

	ROUTINE misery_ball
	FLIES_BEGINS e_ball_rest_x, e_ball_rest_y
	lda e_state
	dec a
	beq @chases
	bmi @first
	jmp @stops
@first:	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	stz e_xspeed
	lda #.loword(-BALL_HIGHEST)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@chases:
	lda p_x + 1
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_xspeed
	clc
	adc #BALL_PULL
	cmp #BALL_FASTEST + 1
	bmi @across
	lda #BALL_FASTEST
	bra @across
@same_x:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcc @right
@left:	lda e_xspeed
	sec
	sbc #BALL_PULL
	cmp #.loword(-BALL_FASTEST)
	bpl @across
	lda #.loword(-BALL_FASTEST)
@across:
	sta e_xspeed
	MOVE_BY_A e_x
; Up and down around e_ymark
	lda e_y + 1
	cmp e_ymark + 1
	beq @same_y
	bpl @below
@above:	lda e_yspeed
	clc
	adc #BALL_LIFTS
	cmp #BALL_HIGHEST + 1
	bmi @down
	lda #BALL_HIGHEST
	bra @down
@same_y:
	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	bcc @above
@below:	lda e_yspeed
	sec
	sbc #BALL_LIFTS
	cmp #.loword(-BALL_HIGHEST)
	bpl @down
	lda #.loword(-BALL_HIGHEST)
@down:	sta e_yspeed
	MOVE_BY_A e_y
	lda e_animtimer			; two pictures, three steps each
	inc a
	cmp #BALL_PICTURE + 1
	bcc @same
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@looks:	WITHIN e_x, p_x, BALL_ABOVE, @end
	lda e_y				; and he is below it
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	bpl @end
	lda #10
	sta e_state
@end:	jmp @finish

; State 10 and 11
@stops:	cmp #11 - 1
	beq @flickers
	cmp #10 - 1
	bne @end
	lda #11
	sta e_state
	stz e_timer
	HOLD 0
@flickers:				; its speed stays as it is, but it does not move
	lda e_timer
	inc a
	sta e_timer
	cmp #BALL_WAITS + 1
	bcs @strikes
	ldx #1
	and #2
	beq :+
	inx
:	cpx e_frame
	beq @end
	stx e_frame
	PICTURE_CHANGED
	jmp @finish
@strikes:
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_BLACK_LIGHTNING
	SOUND SOUND_LIGHTNING
	OBJECT_ENDS
@finish:	FLIES_ENDS e_ball_rest_x, e_ball_rest_y, FREE
