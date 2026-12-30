; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 329
; NAME building_fan
; BANK 1
; The fan on the building of the ending's laboratory (type 329, room 89): two pictures by turns, two steps each. e_animtimer = its steps, never set back.
; It has no states. The original's 0x4689E0.

	ROUTINE building_fan
	unless_tick @end
	lda e_animtimer
	inc a
	sta e_animtimer
	eor #2				; bit 1 the other way round = its picture
	and #2
	lsr a
	cmp e_frame
	beq @end
	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT
