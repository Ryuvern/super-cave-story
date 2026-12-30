; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 23
; NAME teleporter_lights
; BANK 1
; The lights above a teleporter (type 23) run round: eight pictures, two steps each. The original's 0x42AA70.
; e_animtimer = steps of this picture.
LIGHTS_STEPS	= TIME(2)

	ROUTINE teleporter_lights
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #LIGHTS_STEPS
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	and #7
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
