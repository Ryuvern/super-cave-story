; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 20 101
; NAME computer
; BANK 0
; Computer (20) and the one in the power room (101): the screen flickers, three pictures, four steps each. The one that looks left stands still, by its
; pictures. The original's 0x42A830 and 0x43B410.
; e_animtimer = steps of this picture.
COMPUTER_STEPS	= TIME(4)

	ROUTINE computer
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #COMPUTER_STEPS
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
