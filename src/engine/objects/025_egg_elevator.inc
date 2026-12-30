; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 25
; NAME egg_elevator
; BANK 2
; Lift of the Egg Observation Room (type 25), on which Quote stands: two storeys up (states 2, 4), two down (6, 8), and a rest after each (1, 3, 5, 7).
; The original's 0x42B280. State 0: new.
; It has no speed: the original moves its place by hand, a pixel in each of 64 steps. At 60 steps it moves in every frame and ends each storey just
; where the original's does: e_ymark = the lower word of the place of all rests, which are 64 pixels apart, + 1; 0 = nobody has written it.
LIFT_STEP	= SPEED($200)
LIFT_STOREY	= POS($8000)
LIFT_RIDES	= TIME(64)
LIFT_RESTS	= TIME(150)

	ROUTINE egg_elevator
	lda e_state
	lsr a
	bcc @rides
@rests:	unless_tick @end
	lda e_timer
	inc a
	cmp #LIFT_RESTS + 1
	bcs @starts
	sta e_timer
@end:	NEXT_OBJECT

@starts:
	stz e_timer
	inc e_state
	.if STEPS <> 50
	lda e_y
	ora #1				; each place is even
	sta e_ymark
	.endif
	HOLD HOLD_DOWN
@picture:				; two pictures, two steps each; the first one counts in the last step of the rest
	lda e_animtimer
	inc a
	cmp #TIME(1) + 1
	bcc @same
	lda e_frame
	inc a
	cmp #2
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
	NEXT_OBJECT

; An even state, and A = half of it: Z = it is 0, the first step
@rides:	beq @first
	unless_tick @between
	lda e_timer
	inc a
	cmp #LIFT_RIDES + 1
	bcs @arrives
	sta e_timer
	jsr @moves
	bra @picture
@between:
	jsr @moves
	NEXT_OBJECT
@first:	lda e_x				; the map holds it half a tile too far to the left
	clc
	adc #POS($1000)
	sta e_x
	bcc :+
	inc e_x + 2
:	inc e_state
	stz e_frame
	stz e_animtimer
	jmp @rests

@arrives:
	stz e_timer
	.if STEPS <> 50
	lda e_ymark			; a storey further than where it began: LIFT_STOREY is half of the lower word
	beq :+
	eor #LIFT_STOREY + 1
	sec
	sbc e_y
	MOVE_BY_A e_y
:
	.endif
	HOLD 0
	lda e_state
	inc a
	cmp #9
	bcc :+
	lda #1
:	sta e_state
	NEXT_OBJECT

; @moves: the way of one step, LIFT_STEP up in the states 2 and 4, down in 6 and 8. Changes: A, e_y
@moves:	lda e_state
	cmp #6
	bcs @down
	lda e_y
	sec
	sbc #LIFT_STEP
	sta e_y
	bcs :+
	dec e_y + 2
:	rts
@down:	lda e_y
	clc
	adc #LIFT_STEP
	sta e_y
	bcc :+
	inc e_y + 2
:	rts
