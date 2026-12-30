; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 59
; NAME door_enemy
; BANK 2
; Door with an eye (type 59), in the First Cave: it opens its eye when Quote comes near, and shuts it when he goes. The original's 0x4321F0.
; States: 0 new, 1 shut, 2 opens, 3 open, 4 shuts.
; e_timer2 = how far the eye is open, 0 to 2: that is its picture, but for the one of a hit.
.include "shared_draw.inc"
DOOR_SEES	= POS($8000)
DOOR_PICTURE	= TIME(2)
DOOR_EYE_SHUT	= 3			; the picture while it shakes from a hit

	ROUTINE door_enemy
	lda e_state
	dec a
	beq @shut
	jmp @other
@shut:	WITHIN e_x, p_x, DOOR_SEES, @picture
	IF_WITHIN e_y, p_y, DOOR_SEES, @near
@picture:
	lda e_shaking
	bne @hit
	lda e_timer2
	cmp e_frame
	beq @end
@shows:	sta e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT
@hit:	lda #DOOR_EYE_SHUT
	cmp e_frame
	bne @shows
	NEXT_OBJECT
@near:	lda #2
	jmp @begins
@first:	inc e_state
	jmp @shut

@other:	bmi @first
	dec a
	beq @moves			; 2: it opens
	dec a
	bne @shuts
	WITHIN e_x, p_x, DOOR_SEES, @leaves
	WITHIN e_y, p_y, DOOR_SEES, @leaves
@same:	jmp @picture
@leaves:
	lda #4
@begins:
	sta e_state
	stz e_animtimer
	jmp @picture
@shuts:	dec a
	bne @same
	; The next picture every three steps, up to 2 or down to 0, and then the next state
@moves:	unless_tick @same
	lda e_animtimer
	inc a
	cmp #DOOR_PICTURE + 1
	bcc @keeps
	lda e_state
	cmp #4
	beq @less
	inc e_timer2
	bra @new
@less:	dec e_timer2
@new:	lda #0
@keeps:	sta e_animtimer
	ldx e_timer2
	lda e_state
	cmp #4
	beq @down
	cpx #2
	bne @same
	inc e_state			; open
	bra @same
@down:	txa
	bne @same
	lda #1
	sta e_state
	jmp @picture
