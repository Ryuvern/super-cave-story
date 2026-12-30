; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 38
; NAME fireplace
; BANK 1
; Fireplace (type 38): it burns, four pictures, four steps each, until a script puts it out (state 10; then 11). The original's 0x42D810.
; Any other state than 0, 10 and 11: the picture stands still.
; e_animtimer = steps of this picture.
FIRE_STEPS	= TIME(4)

	ROUTINE fireplace
	lda e_state
	bne @other
	lda e_behind
	cmp #NOT_DRAWN
	beq @lit
@burns:	unless_tick @end
	lda e_animtimer
	inc a
	cmp #FIRE_STEPS
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
@lit:	SHOW				; a script has lit it again
	bra @burns

@other:	cmp #11
	beq @out
	cmp #10
	bne @end			; no state of its own
	inc e_state
	NEW_HERE
	ldx #8
	txa
	CALL_NEAR smoke_right
@out:	lda e_behind
	cmp #NOT_DRAWN
	beq @end
	HIDE
	NEXT_OBJECT
