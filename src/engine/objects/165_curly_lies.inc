; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 165
; NAME curly_lies
; BANK 1
; Curly, collapsed (type 165): she lies on the bed; looking right, she shows it when Quote is near. The original's 0x448580. Where: the Camp, the
; Plantation, the Waterway Cabin. States: 0 new, 1 lies.
; NXEngine's pictures 1 and 0 are the original's 0 and 1.
CURLY_LIES_BED	= POS($1400)
CURLY_LIES_X	= POS($4000)
CURLY_LIES_Y	= POS($2000)

	ROUTINE curly_lies
	lda e_state
	dec a
	bne @to_other
@lies:	lda e_dir
	bne @still
	WITHIN e_x, p_x, CURLY_LIES_X, @still
	bra @near_x
@still:	lda e_frame
	dec a
	beq @end
	lda #1
	sta e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT
@to_other:
	jmp @other
@near_x:
	WITHIN e_y, p_y, CURLY_LIES_Y, @still
	lda e_frame
	beq @end
	stz e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@other:	bpl @end			; no state of its own
	inc e_state
	lda e_y				; onto the bed
	clc
	adc #CURLY_LIES_BED
	sta e_y
	bcc :+
	inc e_y + 2
:	jmp @lies
