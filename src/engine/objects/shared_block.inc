; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The two moving blocks of the Labyrinth in one text: 149 (left and right) and 157 (up and down). A block waits at a wall until Quote is beside its
; way, runs to the other wall and crushes him there: 100 life at once.
; States: 0 it is new; 10 it waits at the wall to the right or below, 20 at the one to the left or above; 11 and 21: it runs to the other one.
.include "shared_draw.inc"
BLOCK_BESIDE	= POS(25 * PIXEL)		; so near he is beside its way
BLOCK_SEES	= POS(400 * PIXEL)
BLOCK_PULL	= ACCEL($20)
BLOCK_FASTEST	= SPEED($200)
BLOCK_CRUSHES	= 100

; MOVING_BLOCK: the whole routine of a block; it ends on every way with NEXT_OBJECT.
; e_along, p_along, e_speed, new_along: the axis of its way, its own fields and Quote's; e_across, p_across, new_across: the other one; near, far:
; TOUCH_* of the wall on the left or upper side and of the other one, the same for the block and for Quote; hold: HOLD_* of its way.
.macro MOVING_BLOCK e_along, p_along, e_speed, new_along, e_across, p_across, new_across, near, far, hold
	lda e_state
	lsr a
	bcc @waits
	jmp @moves
@harmless:				; it was still crushing him when it came to the wall
	jsr @frees
	bra @looks
@first:	lda e_x				; the map holds it half a tile too far to the left and too high
	clc
	adc #POS(8 * PIXEL)
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	clc
	adc #POS(8 * PIXEL)
	sta e_y
	bcc :+
	inc e_y + 2
:	BITS_ON BIT_HARD
	ldx #10
	lda e_dir
	dec a				; DIR_LEFT
	beq :+
	ldx #20
:	stx e_state
@end_3:	NEXT_OBJECT
@waits:	unless_tick @end_3
	lda e_damage
	bne @harmless
@looks:	lda e_state
	cmp #10
	beq @far_side
	cmp #20
	bne @first
	jmp @near_side
; State 10: he is to the left of it or above; state 20: to the right or below
@far_side:
	WITHIN e_across, p_across, BLOCK_BESIDE, @end_3
	lda e_along + 1
	sec
	sbc p_along + 1
	WITHIN_2 e_along, p_along, BLOCK_BESIDE, BLOCK_SEES, @end_2
	bra @starts
@end_2:	NEXT_OBJECT
@near_side:
	WITHIN e_across, p_across, BLOCK_BESIDE, @end_2
	lda e_along + 1
	sec
	sbc p_along + 1
	WITHIN_2 e_along, p_along, BLOCK_SEES, BLOCK_BESIDE, @end
@starts:
	inc e_state
	stz e_timer
@end:	NEXT_OBJECT

@moves:	UNLESS_TICK_FAR @counted
	lda e_timer
	inc a
	sta e_timer
	clc				; a sound each time the steps end in 6: 6, 16, 26 ...
	adc #10 - 6
	lsr a
	bcs @counted
	IS_MULTIPLE 5, $CCCD, @counted
	SOUND SOUND_BLOCK_MOVES
@counted:
	lda e_state
	cmp #21
	bcc :+
	jmp @to_far
; State 11: to the left or up
:	lda e_touch
	and #near
	jne @hits_near
	lda p_touch
	and #near
	bne @crushes_near
	lda e_damage
	bne @frees_near
@faster_near:
	lda e_speed			; at 50 steps it is held from its second step on: a wall just beside it ends its way before that. At 60 from the first one: else it is shown a whole pixel further for one picture, with the level, and then back
	.if STEPS = 50
	cmp #.loword(-BLOCK_PULL)
	.endif
	beq @leaves_near
@pulls_near:
	sec
	sbc #BLOCK_PULL
	cmp #.loword(-BLOCK_FASTEST)
	bpl :+
	lda #.loword(-BLOCK_FASTEST)
:	sta e_speed
	MOVE_BY_A e_along
	NEXT_OBJECT
@leaves_near:
	HOLD hold
	lda e_speed
	bra @pulls_near
@frees_near:
	jsr @frees
	bra @faster_near
@crushes_near:
	jsr @crushes
	bra @faster_near
; It has reached the wall to the left or above (@hits_far: the one to the right or below). A quake, a sound and dust, once, and from here on it waits
; there
@hits_near:
	NEW_HERE
	lda new_along
	sec
	sbc #POS(16 * PIXEL)
	sta new_along
	bcs :+
	dec new_along + 2
:	stz e_dir			; DIR_RIGHT
	lda #20
	bra @hits
@hits_far:
	NEW_HERE
	lda new_along
	clc
	adc #POS(16 * PIXEL)
	sta new_along
	bcc :+
	inc new_along + 2
:	lda #DIR_LEFT
	sta e_dir
	lda #10
@hits:	sta e_state
	stz e_speed
	PICTURE_CHANGED
	HOLD 0
	QUAKE 10
	SOUND SOUND_QUAKE
	DUST 4
	DUST_SPEEDS
	NEW_SPREAD new_across, e_across, 12
	DUST_ENDS
	NEXT_OBJECT

; State 21: the same to the right or down
@to_far:
	lda e_touch
	and #.loword(far)
	jne @hits_far
	lda p_touch
	and #.loword(far)
	bne @crushes_far
	lda e_damage
	bne @frees_far
@faster_far:
	lda e_speed
	.if STEPS = 50
	cmp #BLOCK_PULL
	.endif
	beq @leaves_far
@pulls_far:
	clc
	adc #BLOCK_PULL
	cmp #BLOCK_FASTEST + 1
	bmi :+
	lda #BLOCK_FASTEST
:	sta e_speed
	MOVE_BY_A e_along
	NEXT_OBJECT
@leaves_far:
	HOLD hold
	lda e_speed
	bra @pulls_far
@frees_far:
	jsr @frees
	bra @faster_far
@crushes_far:
	jsr @crushes
	bra @faster_far

; @crushes: he is between the block and the wall, so it hurts him, with its front only. @frees: it hurts him no more. Both change A
@crushes:
	lda #BLOCK_CRUSHES
	sta e_damage
	lda #BIT_FRONT_ONLY
	tsb e_bits
	rts
@frees:	stz e_damage
	lda #BIT_FRONT_ONLY
	trb e_bits
	rts
.endmacro
