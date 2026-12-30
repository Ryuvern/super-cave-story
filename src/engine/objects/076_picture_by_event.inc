; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 76 211
; NAME picture_by_event
; BANK 0
; Yamashita's flowers (type 76) and the small spike (211): the number of its event says which picture it shows, for ever. The original's 0x436650 and
; 0x450760. The spike hurts by its record, not by this routine.

	ROUTINE picture_by_event
	lda e_event
	cmp e_frame
	bne @first
	NEXT_OBJECT
@first:	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
