; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 341
; NAME ballos_smile
; BANK 7
; REST off
; The smile of Ballos the man (type 341; 340 is its parent) before his fight (room 87): three pictures, five steps each, once he has waited 50 steps for it
; (his state 11).
; It goes when he takes his stance and gets another picture. e_animtimer = steps of this picture. The original's 0x46B240.
; It has no states.
SMILE_WAITS	= TIME(50)
SMILE_HOLDS	= TIME(4)
SMILE_LAST	= 2

	ROUTINE ballos_smile
	ldx e_parent
	lda f:RECORDS + r_frame,x
	bne @gone
	lda f:RECORDS + r_state,x
	cmp #11
	bne @end
	lda f:RECORDS + r_timer,x
	cmp #SMILE_WAITS + 1
	bcc @end
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #SMILE_HOLDS + 1
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	cmp #SMILE_LAST
	bcs @end
	inc e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@gone:	OBJECT_ENDS
