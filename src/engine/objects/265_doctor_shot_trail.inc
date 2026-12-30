; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 265
; NAME doctor_shot_trail
; BANK 5
; SMALL
; What the Doctor's shots (264, 266) leave behind: three pictures, four steps each. Picture 0 of its sprite is the shot itself, so whoever makes a trail
; gives it 1. In the game it is a small thing of the pool. The original's 0x459B30.
TRAIL_PICTURE	= TIME(3)

	ROUTINE doctor_shot_trail
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #TRAIL_PICTURE + 1
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #4
	bcs @gone
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
@gone:	OBJECT_ENDS
