; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 204
; NAME spike_small
; BANK 5
; Small falling spike (type 204, room 49): it shakes when Quote comes under it, falls, and breaks on whatever it touches. The original's 0x44F1F0.
; States: 0 its first step, 1 waits, 2 shakes for 30 steps, 3 falls. e_xmark = its place while it shakes. Sound: 12, not while he is hidden (the
; ending).
SPIKE_FALL	= ACCEL($20)
SPIKE_FASTEST	= SPEED($C00)
SPIKE_SEES	= POS($1800)
SPIKE_SHAKES	= TIME(30)

	ROUTINE spike_small
	lda e_state
	dec a
	bne @other
@waits:	WITHIN e_x, p_x, SPIKE_SEES, @end
	lda e_y
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	bpl @end
	inc e_state
@end:	NEXT_OBJECT
@first:	inc e_state
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	bra @waits
@other:	bmi @first
	dec a
	bne @falls
	unless_tick @still		; six steps in its place, six steps a pixel to the left
	lda e_timer
	inc a
	sta e_timer
	sta FACTOR_1
	lda #65536 / 6 + 1
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	lsr a
	lda e_xmark
	ldx e_xmark + 2
	bcc @there
	sbc #PIXEL
	bcs @there
	dex
@there:	sta e_x
	stx e_x + 2
	lda e_timer
	cmp #SPIKE_SHAKES + 1
	bcc @still
	inc e_state
	lda #1				; slightly brighter at the top
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
@still:	NEXT_OBJECT
@falls:	dec a
	bne @still			; no state of its own
	lda e_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @breaks
	lda e_yspeed
	clc
	adc #SPIKE_FALL
	cmp #SPIKE_FASTEST + 1
	bmi :+
	lda #SPIKE_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	NEXT_OBJECT
@breaks:
	lda p_flags
	and #PLAYER_HIDDEN
	bne :+
	SOUND SOUND_BREAK
:	NEW_HERE
	ldx #4
	lda #8
	CALL_NEAR smoke_right
	OBJECT_ENDS
