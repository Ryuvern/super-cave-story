; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 85
; NAME terminal
; BANK 1
; Terminal (type 85), in the Egg Observation Room, in the Core and elsewhere: it lights up when Quote comes near, and flickers from then on (state 1),
; another picture in each step. The original's 0x4383D0.
TERMINAL_X	= POS($1000)
TERMINAL_UP	= POS($2000)
TERMINAL_DOWN	= POS($1000)

	ROUTINE terminal
	lda e_state
	bne @lights
	lda e_frame
	bne @goes_dark
@waits:	WITHIN e_x, p_x, TERMINAL_X, @end
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, TERMINAL_DOWN, TERMINAL_UP, @end
	SOUND SOUND_COMPUTER
	inc e_state
@end:	NEXT_OBJECT
@goes_dark:
	jmp @dark
@lights:
	dec a
	bne @end			; no state of its own
	unless_tick @end
	lda e_frame			; 2 and 1 by turns
	cmp #2
	beq :+
	lda #3
:	dec a
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
@dark:	stz e_frame
	PICTURE_CHANGED
	jmp @waits
