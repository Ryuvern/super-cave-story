; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 205
; NAME spike_large
; BANK 5
; Large falling spike (type 205, room 49): it shakes when Quote comes under it and falls. It stays where it lands and can then be shot. The
; original's 0x44F3E0. Falling, it is deadly for whoever is below its middle, a wall for everybody else. Where it lands it makes a shot (24) that
; nobody sees and that hits every object there. Sound: 12.
; States: 0 its first step, 1 waits, 2 shakes for 30 steps, 3 falls, 4 has landed, 5 lies there and can be shot. e_xmark = its place while it
; shakes; e_timer = steps in this state.
BIG_SPIKE_FALL	= ACCEL($20)
BIG_SPIKE_FASTEST = SPEED($C00)
BIG_SPIKE_SINKS	= POS($800)
BIG_SPIKE_SEES	= POS($1800)
BIG_SPIKE_SHAKES = TIME(30)
BIG_SPIKE_FREE	= TIME(8)
BIG_SPIKE_LIES	= TIME(4)

	ROUTINE spike_large
	lda e_state
	cmp #5
	beq @end			; it lies there
	dec a
	bne @other
@waits:	WITHIN e_x, p_x, BIG_SPIKE_SEES, @end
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
	lda e_y
	clc
	adc #BIG_SPIKE_SINKS
	sta e_y
	bcc @waits
	inc e_y + 2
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
	cmp #BIG_SPIKE_SHAKES + 1
	bcc @still
	stz e_timer
	inc e_state
	lda #1				; slightly brighter at the top
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
@still:	NEXT_OBJECT
; State 3. In the first 8 steps nothing stops it, whatever it touches
@falls:	dec a
	bne @lies
	unless_tick :+
	inc e_timer
:	lda e_timer
	cmp #BIG_SPIKE_FREE + 1
	bcc @on
	lda e_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @lands
; Is he below its middle?
@on:	lda e_y
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	bpl @wall
	lda #BIT_HARD
	trb e_bits
	lda #127
	sta e_damage
	bra @moves
@wall:	lda #BIT_HARD
	tsb e_bits
	stz e_damage
@moves:	lda e_yspeed
	clc
	adc #BIG_SPIKE_FALL
	cmp #BIG_SPIKE_FASTEST + 1
	bmi :+
	lda #BIG_SPIKE_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	NEXT_OBJECT
; State 4
@lies:	dec a
	bne @done
	unless_tick @done
	lda e_timer
	inc a
	sta e_timer
	cmp #BIG_SPIKE_LIES + 1
	bcc @done
	inc e_state
	BITS_ON BIT_SHOOTABLE
@done:	NEXT_OBJECT
@lands:	inc e_state
	stz e_timer
	stz e_yspeed
	stz e_damage
	BITS_ON BIT_HARD
	HOLD 0
	SOUND SOUND_BREAK
	NEW_HERE
	ldx #4
	lda #8
	CALL_NEAR smoke_right
	NEW_HERE
	ldx #DIR_LEFT
	lda #24
	CALL_NEAR shot_make
	NEXT_OBJECT
