; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 251
; NAME black_lightning
; BANK 5
; Black lightning (type 251), what Misery's black ball (250) turns into: straight down, 8 pixels a step, until it meets anything. It moves its place
; itself and has no speed, as in the original (0x457470). States: 0 its first step, 1 falls.
LIGHTNING_SPEED	= SPEED($1000)
LIGHTNING_WAY	= POS($1000)

	ROUTINE black_lightning
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	bne @hits
	lda e_state
	beq @first
@falls:	lda e_y
	clc
	adc #LIGHTNING_SPEED
	sta e_y
	bcc :+
	inc e_y + 2
:	unless_tick @end
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT
@first:	inc e_state
	HOLD HOLD_DOWN
	bra @falls
@hits:	NEW_BESIDE 0, LIGHTNING_WAY	; where it would be behind this step
	lda #8
	ldx #3
	CALL_NEAR smoke_right
	OBJECT_ENDS
