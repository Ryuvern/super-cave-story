; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 297
; NAME sue_in_mouth
; BANK 1
; SPRITES 136
; REST off
; Sue in the sky dragon's mouth (type 297): she goes where the dragon (212, her parent) goes. One picture, whatever her direction is. She has no states.
; The original's 0x461FD0.
; She never rests by the table, which knows nothing of the dragon.
OWN_FIELDS
OWN "sue_held", 2			; 1 = the drawing holds her, because the dragon flies
SUE_BESIDE	= POS($2000)
SUE_BELOW	= POS($1000)
SUE_PICTURE	= 9

	ROUTINE sue_in_mouth
	lda e_frame
	cmp #SUE_PICTURE
	bne @first
@goes:	ldx e_parent
	beq @end
	lda f:RECORDS + r_x,x
	clc
	adc #SUE_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	sta e_x + 2
	lda f:RECORDS + r_y,x
	clc
	adc #SUE_BELOW
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #0
	sta e_y + 2
	lda e_sue_held
	bne @end
	lda f:RECORDS + r_xspeed,x
	ora f:RECORDS + r_yspeed,x
	beq @end
	inc e_sue_held			; it has taken off, and never lands again
	HOLD HOLD_ACROSS | HOLD_DOWN
@end:	NEXT_OBJECT
@first:	lda #SUE_PICTURE
	sta e_frame
	stz e_dir			; the picture that looks to the right
	PICTURE_CHANGED
	bra @goes
