; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 22
; NAME teleporter
; BANK 1
; Teleporter (type 22): while it works (state 1, which a script sets) it flickers, another picture in each step. The original's 0x42A9C0.

	ROUTINE teleporter
	lda e_state
	bne @works
	lda e_frame
	bne @first
@end:	NEXT_OBJECT
@works:	dec a
	bne @end			; no state of its own
	unless_tick @end
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
@first:	stz e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
