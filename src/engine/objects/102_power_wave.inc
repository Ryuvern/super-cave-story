; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 102
; NAME power_wave
; BANK 1
; The wave on the computer of the Power Room (type 102): another picture in each step, four of them. In its first step (state 0) it moves down by
; half a tile. The original's 0x43B4E0. A script of that room makes it, and it is there in a scene of the ending.
WAVE_LOWER	= POS($1000)

	ROUTINE power_wave
	lda e_state
	beq @first
@waves:	unless_tick @end
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT
@first:	inc e_state
	lda e_y
	clc
	adc #WAVE_LOWER
	sta e_y
	bcc @waves
	inc e_y + 2
	bra @waves
