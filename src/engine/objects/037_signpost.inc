; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 37
; NAME signpost
; BANK 0
; Signpost (type 37): it flickers between two pictures, two steps each. The original's 0x42D760. What it says is its script's.
; e_animtimer = steps of this picture.
SIGNPOST_STEPS	= TIME(2)

	ROUTINE signpost
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #SIGNPOST_STEPS
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	and #1
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
