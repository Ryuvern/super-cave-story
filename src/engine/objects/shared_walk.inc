; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The fall of who walks (types 2, 83, 88, 89, 235, 268, 276): FALL_NOTED.
.if .not .definedmacro(FALL_NOTED)

; FALL_NOTED: the end of the step of who walks and may come over an edge or a slope: FALL (engine.inc) and NEXT_OBJECT. It tells the drawing by
; itself when it goes down or up (HOLD_DOWN), and that it does no more. Who jumps says NOTE_DOWN. The object has moved across already.
; In:      noted: a word of its record that remembers this: 0 = level ground; ends: where to go instead of NEXT_OBJECT.
; Changes: A, X, Y.
; Cost:    17 cycles more than FALL on a floor while it does not rest (beside slopes and walls, where the walls are asked in each step), nothing
;          more where it rests, 5 in the air.
.macro FALL_NOTED gravity, fastest, noted, ends
	.local @air, @first, @one_place, @rests, @ends, @leaves, @falls, @speed, @level, @known, @flat, @pulls, @out
	ldx e_touch
	bpl @air			; TOUCH_FLOOR
	lda e_yspeed
	bne @leaves
	ldx e_mode
	bne @first
	ldx e_floor
	beq @first			; no walls count for it
	bmi @one_place
@rests:
	.ifnblank ends
	jmp ends
	.else
	NEXT_OBJECT
	.endif
@one_place:
	ldx e_xspeed
	beq @rests
@ends:	REST_ENDS
	lda e_yspeed
	bra @falls
@leaves:
	ldx e_mode
	bne @falls
	ldx e_floor
	bne @ends
@falls:	clc
	adc #gravity
	cmp #(fastest) + 1
	bmi @speed
	lda #fastest
@speed:	sta e_yspeed
	MOVE_BY_A e_y
	.ifnblank ends
	jmp ends
	.else
	NEXT_OBJECT
	.endif
@air:	lda e_yspeed
	cmp #gravity
	bne @falls
	NOTE_DOWN noted			; from rest or over an edge, in the last step
	lda #2 * (gravity)
	bra @speed
; It stands: is that news for the drawing? A = what is known now: 0 level, else the slope that it goes along
@first:	lda e_touch
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R
	beq :+				; level
	ldx e_xspeed
	bne :+
	lda #0				; he stands on it
:	cmp noted
	beq @known
	sta noted
	ldx e_behind
	tay
	lda f:RECORDS + r_draw,x
	and #.loword(~HOLD_DOWN)
	cpy #0
	beq @level
	ora #CHAIN_CLOSER | HOLD_DOWN
@level:	sta f:RECORDS + r_draw,x
@known:	ldx e_mode			; may it rest from now on?
	cpx #MODE_ON_FLOOR
	beq @flat
	cpx #MODE_SAME_STANDS
	bne @pulls
	lda #gravity
	jsr .ident(.sprintf("rest_begins_%d", HALF / RECORD_SIZE))
	bcs @out
@pulls:	lda #gravity
	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcc @out
	inc e_y + 2
@out:	.ifnblank ends
	jmp ends
	.else
	NEXT_OBJECT
	.endif
; The floor is flat, and nothing changes until it moves: it rests
@flat:	stz e_mode
	lda #FALLS_INTO
	sta e_box_h
	lda #gravity
	sta e_floor
	.ifnblank ends
	jmp ends
	.else
	NEXT_OBJECT
	.endif
.endmacro

; NOTE_DOWN: it jumps or falls from now on. Changes A, X
.macro NOTE_DOWN noted
	lda #$8000			; no slope has this
	sta noted
	ldx e_behind
	lda f:RECORDS + r_draw,x
	ora #CHAIN_CLOSER | HOLD_DOWN
	sta f:RECORDS + r_draw,x
.endmacro

; WALK_BEGINS, WALK_ENDS: it begins or ends to move across; what is known of up and down stays. Changes A, X
.macro WALK_BEGINS
	ldx e_behind
	lda f:RECORDS + r_draw,x
	ora #CHAIN_CLOSER | HOLD_ACROSS
	sta f:RECORDS + r_draw,x
.endmacro
.macro WALK_ENDS
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #.loword(~HOLD_ACROSS)
	sta f:RECORDS + r_draw,x
.endmacro
.endif
