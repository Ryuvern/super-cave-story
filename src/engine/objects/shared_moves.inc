; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words that many files share: a fall that tells the drawing, who looks at Quote, the original's random speeds at 60 steps. HOLD (show.inc) tells
; the drawing to hold a picture against the camera while its object moves; the words with HOLD here change only a part of that.
.if .not .definedmacro(FALL_HOLDS)
.if .not .definedmacro(jeq)
.macpack longbranch			; jeq, jne, jcc, jcs, jmi, jpl: 3 cycles when it does not go there
.endif

; HOLD_ON: HOLD with the flags that are there already. 19 cycles. Changes A, X
.macro HOLD_ON flags
	ldx e_behind
	lda f:RECORDS + r_draw,x
	ora #CHAIN_CLOSER | (flags)
	sta f:RECORDS + r_draw,x
.endmacro

; HOLD_ACROSS_ENDS: it moves no longer across; HOLD_DOWN stays when it is there. Changes A, X
.macro HOLD_ACROSS_ENDS
	.local @set			; no label without a name in these words: a `beq :+` over one of them would end in it
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #.loword(~HOLD_ACROSS)
	bit #HOLD_DOWN
	bne @set
	and #CHAIN_HANDLE
@set:	sta f:RECORDS + r_draw,x
.endmacro

; HOLD_ON_SPEEDS: the flags that its two speeds ask for are set. Changes A, X
.macro HOLD_ON_SPEEDS
	.local @down, @across
	lda #CHAIN_CLOSER | HOLD_DOWN
	ldx e_yspeed
	bne @down
	lda #CHAIN_CLOSER
@down:	ldx e_xspeed
	beq @across
	ora #HOLD_ACROSS
@across:
	ldx e_behind
	ora f:RECORDS + r_draw,x
	sta f:RECORDS + r_draw,x
.endmacro

; MOVE_BY_N: MOVE_BY_A for a speed in A whose sign the flags still have, from its lda, adc or sbc (not from a limit's cmp). 18 cycles
; Changes: A.
.macro MOVE_BY_N pos
	.local @back, @done
	bmi @back
	clc
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@back:	clc
	adc pos
	sta pos
	bcs @done
	dec pos + 2
@done:
.endmacro

; FALL_HOLDS: FALL (engine.inc) for who also moves to the sides: it takes care of HOLD_DOWN by itself. Set over an edge (its speed is just the pull
; of one step then) and along a slope, taken away where it comes to rest; who jumps says HOLD_ON HOLD_DOWN. Resting on a flat floor it costs what
; FALL costs, in the air 5 cycles more. Without `fastest` the fall has no limit. `runs`: from this state on it pulls across all the time: when it
; lands just as its speed goes through 0, it moves on in the next step, and HOLD_ACROSS stays. Changes A, X, and Y where it lands
.macro FALL_HOLDS gravity, fastest, runs
	.local @out, @level, @floor, @leaves, @falls, @begins, @first, @flat, @slope, @stands, @settles, @still, @ends, @done, @across, @presses, @on
	ldx e_touch
	bmi @floor			; TOUCH_FLOOR
	lda e_yspeed
	cmp #gravity
	beq @begins
@falls:	clc
	adc #gravity
	.ifnblank fastest
	cmp #(fastest) + 1
	bmi :+
	lda #fastest
:
	.endif
	sta e_yspeed
	MOVE_BY_A e_y
	bra @done
@begins:
	HOLD_ON HOLD_DOWN
	lda #gravity
	bra @falls
@leaves:
	ldx e_mode
	bne @falls
	ldx e_floor
	beq @falls			; no walls count for it
@ends:	REST_ENDS
	lda e_yspeed
	bra @falls
@floor:	lda e_yspeed
	bne @leaves
	ldx e_mode
	bne @first
	ldx e_floor
	beq @falls
	bpl @done
	ldx e_xspeed
	bne @ends
@done:	.ifnblank runs
	brl @out			; too far for a bra
	.else
	bra @out
	.endif
; It has come to a floor where nothing changes until it moves: it rests
@flat:	stz e_mode
	lda #FALLS_INTO
	sta e_box_h
	lda #gravity
	sta e_floor
@settles:				; it stands now
	ldx e_behind
	lda f:RECORDS + r_draw,x
	bit #HOLD_DOWN
	beq @out
	and #CHAIN_HANDLE
	ldy e_xspeed
	.ifnblank runs
	bne @across
	ldy e_state
	cpy #runs
	bcc @stands
	.else
	beq @stands
	.endif
@across:
	ora #CHAIN_CLOSER | HOLD_ACROSS
@stands:
	sta f:RECORDS + r_draw,x
	bra @out
@first:	cpx #MODE_ON_FLOOR		; may it rest from now on?
	beq @flat
	cpx #MODE_SAME_STANDS
	bne @slope
	lda #gravity
	jsr .ident(.sprintf("rest_begins_%d", HALF / RECORD_SIZE))
	bcs @settles
@slope:	lda e_touch
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R
	beq @level
	lda e_xspeed
	beq @level
	HOLD_ON HOLD_ACROSS | HOLD_DOWN
	bra @still
@level:	ldx e_behind			; it stands, and may press against a wall
	lda f:RECORDS + r_draw,x
	bit #HOLD_DOWN
	beq @still
	and #CHAIN_HANDLE
	ldy e_xspeed
	.ifnblank runs
	bne @presses
	ldy e_state
	cpy #runs
	bcc @on
	.else
	beq @on
	.endif
@presses: ora #CHAIN_CLOSER | HOLD_ACROSS
@on:	sta f:RECORDS + r_draw,x
@still:	lda #0
	jmp @falls
@out:
.endmacro

; FACE_QUOTE: it looks at Quote, and says so to the drawing when that changes; `same` = DIR_LEFT or DIR_RIGHT: where it looks when both have the
; same x (the original asks sometimes "is he further right?", sometimes "is he further left?"). 17 to 20 cycles when it does so already. Changes A
.macro FACE_QUOTE same
	.local @left, @right, @close, @set, @done
	lda p_x + 1
	cmp e_x + 1
	beq @close
	bmi @left
@right:	lda e_dir
	beq @done
	stz e_dir
	bra @set
@close:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	.if same = DIR_LEFT
	beq @left
	.endif
	bcs @right
@left:	lda e_dir
	cmp #DIR_LEFT
	beq @done
	lda #DIR_LEFT
	sta e_dir
@set:	PICTURE_CHANGED
@done:
.endmacro

; UNLESS_TICK_FAR: unless_tick for a label that is further away
; Changes: A.
.macro UNLESS_TICK_FAR where
	.if STEPS <> 50
	.local @tick
	lda step50
	bne @tick
	jmp where
@tick:
	.endif
.endmacro

; SPEED_IS_A: A = a speed of the original's, -$1FFF to $1FFF: the same for this build. For random speeds: the draw has the original's range, and
; what it gives is made 5/6. 0 or 24 cycles
; Changes: A.
.macro SPEED_IS_A
	.if STEPS <> 50
	asl a
	sta FACTOR_1
	lda #27307			; 5/6 * 32768
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	asl a
	lda PRODUCT + 2
	adc #0
	.endif
.endmacro
.endif
