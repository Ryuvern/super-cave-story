; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 32
; NAME life_capsule
; BANK 0
; Life capsule (type 32): it glints, two pictures, three steps each. The original's 0x42CA10. What Quote gets from it is its script's.
; e_animtimer = steps of this picture.
CAPSULE_STEPS	= TIME(3)

	ROUTINE life_capsule
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #CAPSULE_STEPS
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
