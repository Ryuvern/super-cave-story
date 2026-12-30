; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 21
; NAME chest_open
; BANK 0
; Chest, open (type 21): a still picture. With direction right it moves down by a tile in its first step. The original's 0x42A940.
; The script of a closed one (15) makes it, and in most rooms with a closed one the map has it in the same place for
; whoever comes back: the game's flags say which of the two is there.
CHEST_LOWER	= POS($2000)

	ROUTINE chest_open
	lda e_state
	beq @first
@end:	NEXT_OBJECT
@first:	inc e_state
	lda e_dir
	bne @end
	lda e_y
	clc
	adc #CHEST_LOWER
	sta e_y
	bcc @end
	inc e_y + 2
	NEXT_OBJECT
