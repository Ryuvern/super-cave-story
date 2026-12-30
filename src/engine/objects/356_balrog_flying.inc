; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 356
; NAME balrog_flying
; BANK 1
; BETWEEN x=flying_rest_x y=flying_rest_y
; Balrog flies in the clouds with Quote and Curly on him (type 356, made by the scripts of Fall, room 71, and of the last flight, room 78), and away with
; them when the script says so. The original's 0x46E480.
; States: 0 new; 11: he swings around a place up and to the left of where he began; 20, 21: away; 22: out of the room.
; His speeds are the original's own, and he is shown between two of its steps (shared_between.inc). e_animtimer = steps with this picture of his wings.
.include "shared_between.inc"
OWN_FIELDS
OWN "flying_rest_x", 2
OWN "flying_rest_y", 2
FLYING_PULL	= POS(8)
FLYING_AWAY	= POS($400)
FLYING_AWAY_PULL = POS($10)
FLYING_DIPS	= POS($200)
FLYING_WINGS	= TIME(4)
FLYING_ENDS	= POS($78000)

	ROUTINE balrog_flying
	BETWEEN_BEGINS e_flying_rest_x, e_flying_rest_y
	lda e_state
	cmp #11
	beq @swings
	jmp @other
@swings:
	lda e_x + 1
	cmp e_xmark + 1
	beq @same_x
	bmi @right
@left:	lda e_xspeed
	sec
	sbc #FLYING_PULL
	bra @x
@same_y:
	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	bcc @down
	bra @up
@same_x:
	sep #$20
	.a8
	lda e_x
	cmp e_xmark
	rep #$20
	.a16
	bcs @left
@right:	lda e_xspeed
	clc
	adc #FLYING_PULL
@x:	sta e_xspeed
	MOVE_BY_A e_x
	lda e_y + 1
	cmp e_ymark + 1
	beq @same_y
	bmi @down
@up:	lda e_yspeed
	sec
	sbc #FLYING_PULL
	bra @y
@down:	lda e_yspeed
	clc
	adc #FLYING_PULL
@y:	sta e_yspeed
	MOVE_BY_A e_y
; The end of every step: his wings
@wings:
	lda e_animtimer
	inc a
	cmp #FLYING_WINGS + 1
	bcs @beat
	sta e_animtimer
	jmp @end
@beat:	stz e_animtimer
	lda e_frame
	inc a
	cmp #2
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
@end:	BETWEEN_ENDS e_flying_rest_x, e_flying_rest_y

; A = e_state, any but 11
@other:	cmp #21
	beq @away
	cmp #20
	beq @leaves
	cmp #22
	beq @gone
	cmp #0
	bne @no_state
	jmp @first
@gone:	stz e_xspeed			; out of the room
	stz e_yspeed
	HOLD 0
@no_state:
	jmp @wings

@leaves:
	inc a
	sta e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #.loword(-FLYING_AWAY)
	sta e_xspeed
	lda #FLYING_DIPS
	sta e_yspeed
@away:	lda e_yspeed
	sec
	sbc #FLYING_PULL
	sta e_yspeed
	inc e_animtimer			; his wings beat faster
	lda e_xspeed
	clc
	adc #FLYING_AWAY_PULL
	sta e_xspeed
	MOVE_BY_A e_x
	lda e_yspeed
	MOVE_BY_A e_y
	lda e_x + 1
	bmi @flies_on
	cmp #FLYING_ENDS / 256
	bcc @flies_on
	bne @out
	lda e_x
	and #$00FF
	beq @flies_on
@out:	inc e_state
@flies_on:
	jmp @wings
; State 0: his place, 6 pixels to the left and 16 higher, and the two on him
@first:
	lda #11
	sta e_state
	stz e_animtimer
	stz e_yspeed
	lda e_x
	sec
	sbc #6 * PIXEL
	sta e_xmark
	lda e_x + 2
	sbc #0
	sta e_xmark + 2
	lda e_y
	sec
	sbc #16 * PIXEL
	sta e_ymark
	lda e_y + 2
	sbc #0
	sta e_ymark + 2
	HOLD HOLD_ACROSS | HOLD_DOWN
	stz new_x			; they go to their places themselves
	stz new_x + 2
	stz new_y
	stz new_y + 2
	stz new_xspeed
	stz new_yspeed
	THIS_HANDLE
	stx new_parent
	lda #DIR_DOWN			; Curly
	sta new_dir
	MAKE TYPE_BALROG_PASSENGER, 170
	stz new_dir			; Quote
	MAKE TYPE_BALROG_PASSENGER, 170
	jmp @swings
