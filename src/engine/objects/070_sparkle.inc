; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 70
; NAME sparkle
; BANK 1
; A glint on the floor (type 70): four pictures, four steps each, for ever. The original's 0x435AB0.
; e_animtimer = steps of this picture.
SPARKLE_STEPS	= TIME(4)

	ROUTINE sparkle
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #SPARKLE_STEPS
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
