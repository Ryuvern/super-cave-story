; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 212
; NAME sky_dragon
; BANK 2
; BETWEEN x=dragon_rest_x y=dragon_rest_y
; Sky dragon (type 212) of the Outer Wall (room 53), of the flight at the end (71) and of the sky (78): it stands (state 1), takes off and hangs in
; the air (10), flies away to the right (20). In state 30 Sue is in its mouth (297). The original's 0x450810. dragon_frame = the original's picture:
; 0 and 1 it stands, 2 and 3 it flies. While Quote wears the Mimiga mask it flies with the two pictures behind those.
; States: 0 its first step, 11 hangs, 21 flies away, 31 Sue has been made; 10, 20 and 30, which scripts give it, last one step each. e_xmark,
; e_ymark = the place around which it swings.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "dragon_frame", 2
OWN "dragon_rest_x", 2
OWN "dragon_rest_y", 2
DRAGON_HANGS	= POS(8)
DRAGON_WITH_MASK = 2			; so many pictures further on
DRAGON_MASK	= $40			; in p_equipment
DRAGON_STANDS	= TIME(30)
DRAGON_FLAPS	= TIME(5)
DRAGON_HURRIES	= TIME(2)
DRAGON_AWAY	= POS($20)
DRAGON_RISES	= POS($10)
DRAGON_FASTEST	= POS($600)

; Its speed is changed by `pull`, towards a place; at the place itself it gets less. Changes A
.macro DRAGON_PULL pos, goal, speed, pull
	.local @minus, @known
	lda pos
	cmp goal
	lda pos + 2
	sbc goal + 2
	bpl @minus
	lda speed
	clc
	adc #pull
	bra @known
@minus:	lda speed
	sec
	sbc #pull
@known:	sta speed
.endmacro

	ROUTINE sky_dragon
	BETWEEN_BEGINS e_dragon_rest_x, e_dragon_rest_y
	lda e_state
	cmp #10
	bcs @busy
	dec a
	bmi @first
	bne @end
; State 1: two pictures in turn
@stands:
	lda e_animtimer
	inc a
	cmp #DRAGON_STANDS + 1
	bcc @same
	lda e_dragon_frame
	eor #1
	sta e_dragon_frame
	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@end:	.if STEPS <> 50		; it stands
	stz e_dragon_rest_x
	stz e_dragon_rest_y
	.endif
	NEXT_OBJECT
@first:	inc e_state
	lda e_y
	sec
	sbc #POS(4 * PIXEL)
	sta e_y
	bcs @stands
	dec e_y + 2
	bra @stands
@busy:	cmp #11
	bcc @rises
	bne :+
	jmp @hangs
:	cmp #21
	bne @speaks
@away:	jmp @leaves
; State 10: it takes off
@rises:	inc e_state
	lda #2
	sta e_dragon_frame
	stz e_animtimer
	stz e_yspeed
	lda e_x				; it swings around a place left of it and above
	sec
	sbc #POS(6 * PIXEL)
	sta e_xmark
	lda e_x + 2
	sbc #0
	sta e_xmark + 2
	lda e_y
	sec
	sbc #POS(16 * PIXEL)
	sta e_ymark
	lda e_y + 2
	sbc #0
	sta e_ymark + 2
	BITS_ON BIT_NO_WALLS
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @hangs
; State 20
@goes:	inc e_state
	BITS_ON BIT_NO_WALLS
	HOLD HOLD_ACROSS | HOLD_DOWN
	bra @away
; State 20, 30, or none that it knows
@speaks:
	cmp #20
	beq @goes
	cmp #30
	bne @end_2
	inc e_state
	stz new_x			; Sue finds her place in her own first step
	stz new_x + 2
	stz new_y
	stz new_y + 2
	NEW_PLAIN
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_SUE_IN_MOUTH
@end_2:	jmp @end

; State 11: it swings around its place, across and up and down
@hangs:
	DRAGON_PULL e_x, e_xmark, e_xspeed, DRAGON_HANGS
	DRAGON_PULL e_y, e_ymark, e_yspeed, DRAGON_HANGS
	lda e_animtimer
	inc a
	cmp #DRAGON_FLAPS + 1
	bcc @flaps_on
@flaps:	lda e_dragon_frame		; pictures 2 and 3 in turn
	inc a
	cmp #4
	bcc :+
	lda #2
:	sta e_dragon_frame
	lda #0
@flaps_on:
	sta e_animtimer
	lda p_equipment			; the mask can be put on and taken off at any time
	and #DRAGON_MASK
	beq @bare
	lda e_dragon_frame
	cmp #2
	lda #0
	bcc @bare
	lda #DRAGON_WITH_MASK
@bare:	clc
	adc e_dragon_frame
	cmp e_frame
	beq @moves
	sta e_frame
	PICTURE_CHANGED
@moves:	MOVE_X
	MOVE_Y
	BETWEEN_ENDS e_dragon_rest_x, e_dragon_rest_y

; State 21: faster and faster to the right
@leaves:
	DRAGON_PULL e_y, e_ymark, e_yspeed, DRAGON_RISES
	lda e_xspeed
	clc
	adc #DRAGON_AWAY
	cmp #DRAGON_FASTEST + 1
	bmi :+
	lda #DRAGON_FASTEST
:	sta e_xspeed
	lda e_animtimer
	inc a
	cmp #DRAGON_HURRIES + 1
	bcs :+
	jmp @flaps_on
:	jmp @flaps
