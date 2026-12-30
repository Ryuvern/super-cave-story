; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 65
; NAME bat
; BANK 0
; BETWEEN x=bat_rest_x y=bat_rest_y
; Bat, blue (type 65), in the First Cave: it hangs in the air and swings up and down around the place where it began. The original's 0x433FC0.
; States: 0 new, 1 waits up to 50 steps, 2 swings.
; e_ymark = that place, e_timer = steps until it starts. It never moves across, but a speed that somebody gave it counts.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "bat_rest_x", 2
OWN "bat_rest_y", 2
BAT_WAITS	= TIME(50)
BAT_FASTEST	= POS($300)
BAT_TURNS	= POS($10)
BAT_PICTURE	= TIME(2)
BAT_FIRST	= 2			; of its sprite's pictures: the three in which it flies are 2, 3 and 4

	ROUTINE bat
	FLIES_BEGINS e_bat_rest_x, e_bat_rest_y
	lda e_state
	cmp #2
	beq @flies
	bcs @moves			; no state of its own
	dec a
	beq @waits
	lda e_y				; its first step
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda e_frame
	bne :+
	lda #BAT_FIRST
	sta e_frame
	PICTURE_CHANGED
:	lda #1
	sta e_state
	lda #BAT_WAITS + 1
	jsr random_below
	sta e_timer
@waits:
	lda e_timer
	inc a
	sta e_timer
	cmp #BAT_WAITS
	bcc @moves
	stz e_timer
	lda #2
	sta e_state
	HOLD HOLD_DOWN
	lda #BAT_FASTEST
	sta e_yspeed
@moves:	lda e_yspeed
	bra @y
	; The second bytes decide, except within half a pixel
@same_x:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @left
	bra @right
@turns:	sta e_dir
	PICTURE_CHANGED
	bra @swings
@same_y:
	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	beq @moves			; just there: no change
	bcc @above
	bra @below
@slowest:
	lda #.loword(-BAT_FASTEST)
	bra @speed

@flies:	; It looks at him, left when he is at a smaller x
	lda p_x + 1
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_dir
	beq @swings
	lda #DIR_RIGHT
	bra @turns
@left:	lda e_dir
	cmp #DIR_LEFT
	beq @swings
	lda #DIR_LEFT
	bra @turns
@swings:
	lda e_y + 1
	cmp e_ymark + 1
	beq @same_y
	bmi @above
@below:	lda e_yspeed
	sec
	sbc #BAT_TURNS
	cmp #.loword(-BAT_FASTEST)
	bpl @speed
	bra @slowest
@above:	lda e_yspeed
	clc
	adc #BAT_TURNS
	cmp #BAT_FASTEST + 1
	bmi @speed
	lda #BAT_FASTEST
@speed:	sta e_yspeed
@y:	MOVE_BY_A e_y
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:
	lda e_animtimer			; three pictures, two steps each
	inc a
	cmp #BAT_PICTURE
	bcc @same
	lda e_frame
	inc a
	cmp #BAT_FIRST + 3
	bcc :+
	lda #BAT_FIRST
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@end:	FLIES_ENDS e_bat_rest_x, e_bat_rest_y, FREE
