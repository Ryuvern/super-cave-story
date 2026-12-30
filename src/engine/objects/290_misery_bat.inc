; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 290
; NAME misery_bat
; BANK 4
; BETWEEN x=mbat_rest_x y=mbat_rest_y
; Misery's bat (type 290): she (283) lets them out in the fight beside the Undead Core. Seen from its 17th step on, it swings up and down around its
; place and flies off sideways, faster and faster, until it is out of the room. No wall stops it. The original's 0x4614A0. States: 0 new, 1 it is not there
; yet, 10 it flies.
; e_timer = steps until it is there, e_ymark = its place, e_animtimer = steps until the next picture, less 1: it counts down.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "mbat_rest_x", 2
OWN "mbat_rest_y", 2
MISERY_BAT_COMES	= TIME(16)
MISERY_BAT_PICTURE	= TIME(2)
MISERY_BAT_PULL	= POS($40)
MISERY_BAT_BEGINS	= POS($400)
MISERY_BAT_AWAY	= POS($10)
	.include "shared_moves.inc"

	ROUTINE misery_bat
	BETWEEN_BEGINS e_mbat_rest_x, e_mbat_rest_y
	lda e_state
	cmp #10
	jne @new
	lda e_y + 1			; out of the room? A number below 0 is above all others
	cmp map_bottom
	jcs @edge_y
@inside_y:
	cmp e_ymark + 1			; the second bytes decide, except within half a pixel
	jeq @same
	bcs @below
@above:	lda e_yspeed
	clc
	adc #MISERY_BAT_PULL
	bra @swings
@below:	lda e_yspeed
	sec
	sbc #MISERY_BAT_PULL
@swings:
	sta e_yspeed
	MOVE_BY_A e_y
	lda e_x + 1
	cmp map_right
	jcs @edge_x
@inside_x:
	lda e_dir
	bne @left
	lda e_xspeed
	clc
	adc #MISERY_BAT_AWAY
	bra @flies
@left:	lda e_xspeed
	sec
	sbc #MISERY_BAT_AWAY
@flies:	sta e_xspeed
	MOVE_BY_A e_x
	dec e_animtimer
	bpl @end
	jmp @picture
@end:	BETWEEN_ENDS e_mbat_rest_x, e_mbat_rest_y
@picture:
	lda #MISERY_BAT_PICTURE
	sta e_animtimer
	lda e_frame			; three pictures
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	jmp @end

; Within half a pixel of its height: the lowest bytes decide
@same:	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	jcc @above
	jmp @below
; Its height is the room's size or more, in half pixels: just at the edge it is still in the room. A height above the room is a large number here, so it
; counts as out of it, too
@edge_y:
	bne @gone
	lda e_y
	and #$00FF
	bne @gone
	lda e_y + 1
	jmp @inside_y
@edge_x:
	bne @gone
	lda e_x
	and #$00FF
	jeq @inside_x
@gone:	OBJECT_VANISHES

; State 0 and 1: it is hidden, and harms nobody
@new:	dec a
	beq @waits
	lda #1
	sta e_state
	inc a
	sta e_frame
	sta e_animtimer
	FACE_PLAYER
	PICTURE_CHANGED
	HIDE
@waits:
	lda e_timer
	inc a
	sta e_timer
	cmp #MISERY_BAT_COMES + 1
	bcs @comes
@stays:	jmp @end
; It is there now: it can be hit, it hurts, and it flies
@comes:	lda #10
	sta e_state
	lda #2
	sta e_damage
	BITS_ON BIT_SHOOTABLE
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	SHOW
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #MISERY_BAT_BEGINS
	sta e_yspeed
	MOVE_BY_A e_y
	lda e_xspeed			; an event may begin one anew that flies already
	beq @stays
	MOVE_BY_A e_x
	jmp @end
