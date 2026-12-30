; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Macros of his movement, for step.s and act.s: speeds that change, and a place that moves by a speed.
; D = PLAYER_PAGE, DB = 0, A and X 16 bits. Unless a line says otherwise they may change A and X; those that move a place use the multiplier.

; SET_XS, SET_YS: a new speed that is no change on his way of this step. ADD_WAY takes a speed that has not changed for one that the others know
; already, so they are told of it here: without that his boost past an edge would end on the floor beside it, because the floor would ask for the old speed
.macro SET_SPEED speed, before, seen, kept, value
	.if (value) = 0
	stz <speed
	.if MIDSTEP
	stz <before
	stz <seen
	stz <kept
	.endif
	.else
	lda #.loword(value)
	sta <speed
	.if MIDSTEP
	sta <before
	lda #.loword((((value) + $10000) >> TO_UNIT) - ($10000 >> TO_UNIT))
	sta <seen
	sta <kept
	.endif
	.endif
.endmacro
.macro SET_XS value
	SET_SPEED q_xs, xs_before, p_xspeed, k_xs, value
.endmacro
.macro SET_YS value
	SET_SPEED q_ys, ys_before, p_yspeed, k_ys, value
.endmacro
; HALF_OF speed, before, seen, kept: speed / 2, rounded towards 0
.macro HALF_OF speed, before, seen, kept
	.local minus, done
	lda <speed
	bmi minus
	lsr a
	.if STEPS = 50
	and #.loword(-FINE)		; the original's numbers have no more places
	.endif
	bra done
minus:	eor #$FFFF
	inc a
	lsr a
	.if STEPS = 50
	and #.loword(-FINE)
	.endif
	eor #$FFFF
	inc a
done:	sta <speed
	.if MIDSTEP
	sta <before
	EXPORT speed, seen, kept
	.endif
.endmacro
; LIMIT_ONE speed, limit: the speed stays between -limit and limit. LIMIT_BOTH: both of his. They change A
.macro LIMIT_ONE speed, limit
	.local low, done
	lda <speed
	bmi low
	cmp #(limit) + 1
	bcc done
	lda #limit
	sta <speed
	bra done
low:	cmp #.loword(-(limit))
	bcs done
	lda #.loword(-(limit))
	sta <speed
done:
.endmacro
.macro LIMIT_BOTH limit
	LIMIT_ONE q_xs, limit
	LIMIT_ONE q_ys, limit
.endmacro

; GO_BY sub, pos: a coordinate moves by A, 1/8192 pixel. FACTOR_1 = SPREAD: the product is the way in parts of UNIT, and the rest
; below the point. 38 cycles
.macro GO_BY sub, pos
	.local back, done
	sta FACTOR_2
	lda <sub			; the product takes 5 cycles
	clc
	adc PRODUCT
	sta <sub
	lda PRODUCT + 2			; C = one more from the fraction
	bmi back
	adc <pos
	sta <pos
	bcc done
	inc <pos + 2
	bra done
back:	adc <pos
	sta <pos
	bcs done
	dec <pos + 2
done:
.endmacro
; EXPORT speed, seen, kept: what the others see of his speed. 28 cycles
.macro EXPORT speed, seen, kept
	lda <speed
	ASR TO_UNIT
	sta <seen
	sta <kept
.endmacro
; ADD_WAY speed, before, seen, kept, sub, pos: a coordinate moves by its speed and a tenth of the speed's change
.macro ADD_WAY speed, before, seen, kept, sub, pos
	.local steady, go
	.if MIDSTEP
	lda <speed
	sec
	sbc <before
	beq steady
	ldx #MIDSTEP
	stx FACTOR_1
	sta FACTOR_2
	EXPORT speed, seen, kept
	ldx #SPREAD
	lda PRODUCT + 2
	clc
	adc <speed
	bra go
steady:	ldx #SPREAD
	lda <speed
go:	stx FACTOR_1
	.else
	EXPORT speed, seen, kept
	ldx #SPREAD
	stx FACTOR_1
	lda <speed
	.endif
	GO_BY sub, pos
.endmacro
; MOVE_SIDEWAYS still: his way sideways of this step. With no more speed than `still` he stays where he is, but keeps the speed
.macro MOVE_SIDEWAYS still
	.local stands, done
	lda <q_xs
	clc
	adc #still
	cmp #2 * (still) + 1
	bcc stands
	ADD_WAY q_xs, xs_before, p_xspeed, k_xs, p_sx, p_x
	bra done
stands:	EXPORT q_xs, p_xspeed, k_xs
done:
.endmacro
; MOVE_UP_DOWN: his way up or down
.macro MOVE_UP_DOWN
	ADD_WAY q_ys, ys_before, p_yspeed, k_ys, p_sy, p_y
.endmacro
; FALL_BY more, down: A = his new speed; he moves by it and `more`. down: it is not negative
.macro FALL_BY more, down
	sta <q_ys
	tax
	.if down
	.repeat TO_UNIT
	lsr a
	.endrepeat
	.else
	ASR TO_UNIT
	.endif
	sta <p_yspeed
	sta <k_ys
	txa
	clc
	adc #more
	ldx #SPREAD
	stx FACTOR_1
	GO_BY p_sy, p_y
.endmacro
; END_OF_STEP: back to whoever called step_player, with D = 0
.macro END_OF_STEP
	lda #0
	tcd
	rts
.endmacro

; LOOK: the point that the camera follows runs ahead of him, to the side where he looks and up or down with the arrow: look_x, look_y, at most LOOK_LIMIT,
; LOOK_STEP in each step. Up and down it comes back when the arrow is let go. Changes A, at 50 steps X, too
.macro LOOK
	.local left, sideways, store_x, looks, down, below, store_y, done
	lda <p_dir
	bne left
	lda <look_x
	cmp #LOOK_LIMIT
	beq sideways
	clc
	adc #LOOK_STEP
	bmi store_x
	cmp #LOOK_LIMIT
	bcc store_x
	lda #LOOK_LIMIT
	bra store_x
left:	lda <look_x
	cmp #.loword(-LOOK_LIMIT)
	beq sideways
	sec
	sbc #LOOK_STEP
	bpl store_x
	cmp #.loword(-LOOK_LIMIT)
	bcs store_x
	lda #.loword(-LOOK_LIMIT)
store_x:
	sta <look_x
sideways:
	lda <keys
	bit #PAD_UP | PAD_DOWN
	bne looks
	lda <look_y			; back to him; less than a step may stay
	beq done
	bmi below
	cmp #LOOK_STEP + 1
	bcc done
	sbc #LOOK_STEP
	bra store_y
below:	cmp #.loword(-LOOK_STEP)
	bcs done
	adc #LOOK_STEP
	bra store_y
looks:
	bit #PAD_UP
	beq down
	lda <look_y
	sec
	sbc #LOOK_STEP
	bpl store_y
	cmp #.loword(-LOOK_LIMIT)
	bcs store_y
	lda #.loword(-LOOK_LIMIT)
	bra store_y
down:	lda <look_y
	clc
	adc #LOOK_STEP
	bmi store_y
	cmp #LOOK_LIMIT
	bcc store_y
	lda #LOOK_LIMIT
store_y:
	sta <look_y
done:
	.if !CAMERA_AFTER
	jsr follow_here
	.endif
.endmacro

