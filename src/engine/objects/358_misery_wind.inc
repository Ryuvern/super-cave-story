; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 358
; NAME misery_wind
; BANK 3
; Misery on the balcony in the ending (type 358, room 93): her hair in the wind (0), and from the script's state 10 on she looks at us. The original's
; 0x46E870.
; Pictures: 0 and 1 take turns; in state 10 her head turns through 2, then 3 and 4 take turns. 6 steps and one for each.
MISERY_WIND	= TIME(6)

	ROUTINE misery_wind
	unless_tick @end
	lda e_state
	beq @blows
	cmp #10
	bne @end
@blows:	lda e_animtimer
	inc a
	cmp #MISERY_WIND + 1
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_state
	bne @looks
	lda e_frame
	inc a
	cmp #2
	bcc @known
	lda #0
	bra @known
@looks:	lda e_frame
	inc a
	cmp #5
	bcc @known
	lda #3
@known:	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
