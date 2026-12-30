; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 29 75
; NAME looks_up
; BANK 1
; Two who look up while Quote is near: the Cthulhu (type 29) opens its eyes, Kanpachi (type 75) turns from his fishing. The original's 0x42C1A0 and
; 0x436540: the same routine twice. Neither moves. States: 0 new, 1 all the time. Pictures: 0 as they were, 1 looking.
LOOKS_UP_X	= POS($6000)
LOOKS_UP_ABOVE	= POS($6000)		; he is so far above, or
LOOKS_UP_BELOW	= POS($2000)		; so far below

	ROUTINE looks_up
	lda e_state
	dec a
	bne @other
@waits:
	WITHIN e_x, p_x, LOOKS_UP_X, @far
	bra @near_x
@far:	lda e_frame			; most of the time
	beq @end
	stz e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT
@near_x:
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, LOOKS_UP_BELOW, LOOKS_UP_ABOVE, @far	; A = the way from him to it, in half pixels
	lda e_frame
	bne @end
	inc e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@other:	bpl @end			; no state of its own
	inc e_state
	jmp @waits
