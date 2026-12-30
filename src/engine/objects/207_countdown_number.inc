; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 207
; NAME countdown_number
; BANK 5
; One number of a countdown (type 207, made by 206 and 322): it slides 9 pixels to the right and stays for a moment. The original's 0x44FB40.
; States: 0 its first step, 1 slides, 2 stays for 30 steps.
; Its maker gives it the picture as its direction, 5 to 1: left, up, right, down and 4. Sound: 43.
; It slides with the clock of 50, a whole pixel at a time: that ends just where the original's does, and is the pattern of pixels that 5/6 of one makes.
NUMBER_SLIDES	= TIME(8)
NUMBER_STAYS	= TIME(30)

	ROUTINE countdown_number
	lda e_state
	dec a
	beq @slides
	bmi @first
	dec a
	bne @end
	unless_tick @end
	lda e_timer
	beq @stands
	inc a
	sta e_timer
	cmp #NUMBER_STAYS + 1
	bcc @end
	OBJECT_ENDS
@stands:
	inc e_timer
	HOLD 0
@end:	NEXT_OBJECT
@first:	inc e_state
	lda e_dir
	asl a
	tax
	lda f:@pictures,x
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_ACROSS
	SOUND SOUND_COMPUTER
@slides:
	unless_tick @end
	lda e_x
	clc
	adc #PIXEL
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_timer
	inc a
	sta e_timer
	cmp #NUMBER_SLIDES + 1
	bcc @end
	stz e_timer
	inc e_state
	NEXT_OBJECT
@pictures:
	.word 2, 0, 1, 3, 4
