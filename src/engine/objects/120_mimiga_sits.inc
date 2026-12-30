; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 120
; NAME mimiga_sits
; BANK 7
; Mimiga in Curly's house who sits still (type 120), two of them. The original's 0x43F280: it only chooses the picture by the direction.
MIMIGA_SITS	= 4

	ROUTINE mimiga_sits
	lda e_frame
	cmp #MIMIGA_SITS
	bne @first
	NEXT_OBJECT
@first:	lda #MIMIGA_SITS
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
