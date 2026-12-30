; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 349
; NAME statue_base
; BANK 1
; SPRITES 0
; A place that a script speaks about (type 349), without a picture: four in the Statue Chamber (room 86), one on the Outer Wall (room 53). In its first step
; it moves half a tile to the right (direction left) or a tile down (direction right). States: 0 new, 1 nothing more to do. The original's 0x46CAC0.
STATUE_BESIDE	= POS($1000)
STATUE_LOWER	= POS($2000)

	ROUTINE statue_base
	lda e_state
	beq @first
@end:	NEXT_OBJECT
@first:	inc e_state
	lda e_dir
	beq @down
	dec a
	bne @end
	lda e_x
	clc
	adc #STATUE_BESIDE
	sta e_x
	bcc @end
	inc e_x + 2
	NEXT_OBJECT
@down:	lda e_y
	clc
	adc #STATUE_LOWER
	sta e_y
	bcc @end
	inc e_y + 2
	NEXT_OBJECT
