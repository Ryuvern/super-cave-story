; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 242
; NAME bat_red
; BANK 1
; BETWEEN x=red_rest_x y=red_rest_y
; The red bat of the Last Cave (type 242, rooms 63 and 67): it comes out of a spawner (243), waits for 0 to 50 steps and flies in waves straight
; through the room, until it has left it. The original's 0x455710.
; States: 0 its first step, 1 waits, 2 flies. e_ymark = the height of its waves, e_timer = steps until it sets out.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_hover.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "red_rest_x", 2
OWN "red_rest_y", 2
.include "shared_long.inc"
RED_BAT_WAITS	= TIME(50)
RED_BAT_SPEED	= POS($100)
RED_BAT_MOST	= POS($300)
RED_BAT_PULL	= POS($10)
RED_BAT_PICTURE	= TIME(2)

	ROUTINE bat_red
	BETWEEN_BEGINS e_red_rest_x, e_red_rest_y
	lda e_state
	cmp #2
	jne @other
; State 2
	lda e_dir
	dec a				; DIR_LEFT
	bne @right
	lda e_x + 2			; out of the room on the left?
	jmi @ends
	lda e_x
	sec
	sbc #RED_BAT_SPEED
	sta e_x
	bcs @waves
	dec e_x + 2
	bra @waves
@right:	lda map_width			; ... on the right? Its width * 32 half pixels
	xba
	lsr a
	lsr a
	lsr a
	cmp e_x + 1
	jcc @ends
	jeq @edge
@inside:
	lda e_x
	clc
	adc #RED_BAT_SPEED
	sta e_x
	bcc @waves
	inc e_x + 2
@waves:	HOVER e_y, e_yspeed, e_ymark, RED_BAT_PULL, RED_BAT_MOST
@wings:
	lda e_animtimer			; three pictures, two steps each
	inc a
	cmp #RED_BAT_PICTURE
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
@end:	BETWEEN_ENDS e_red_rest_x, e_red_rest_y
@edge:	sep #$20			; just at the edge it is still inside
	.a8
	lda e_x
	rep #$20
	.a16
	jeq @inside
@ends:	OBJECT_VANISHES

@other:	dec a
	beq @waits
	inc e_state			; its first step
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #RED_BAT_WAITS + 1
	jsr random_below
	sta e_timer
@waits:	lda e_timer
	beq @sets_out
	dec e_timer
	jmp @wings
@sets_out:
	lda #2
	sta e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #RED_BAT_MOST
	sta e_yspeed
	MOVE_BY_A e_y
	lda #RED_BAT_SPEED
	ldx e_dir
	dex
	bne :+
	lda #.loword(-RED_BAT_SPEED)
:	sta e_xspeed
	MOVE_BY_A e_x
	jmp @wings
