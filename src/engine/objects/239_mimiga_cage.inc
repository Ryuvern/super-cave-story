; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 239
; NAME mimiga_cage
; BANK 4
; SPRITES 339 364
; Cages (type 239): looking left the large one of the jail (room 61), looking right the small ones in the hall of the Doctor (room 65). The
; original's 0x454DF0.
; Only the large one moves, by a tile; the small one stays where the room's list has it. The sprites hang on these places (tools/original/places).
CAGE_SMALL	= 364

	ROUTINE mimiga_cage
	lda e_state
	beq @first
	NEXT_OBJECT
@first:	inc e_state
	lda e_dir
	cmp #DIR_LEFT
	bne @small
	lda e_x				; the large one is the type's own sprite
	clc
	adc #POS($1000)
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	clc
	adc #POS($2000)
	sta e_y
	bcc :+
	inc e_y + 2
:	NEXT_OBJECT
@small:	SPRITE CAGE_SMALL
	NEXT_OBJECT
