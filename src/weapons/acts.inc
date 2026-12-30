; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The macros of the acts (act.s, other.s): how one begins, how it hands over to the next shot, and what several of them do alike.
; For a file with QUARTER set: s_* are the fields of the shot that acts, and D is its page. They change A, but SHOT_Y_KEEP does not;
; what else is lost stands there. NEXT_SHOT does not come back.
THIS	= QUARTER / SHOT_SIZE	; 0 to 3

; Begins a routine; its name for the table ends in the number of the quarter. At 60 steps the shot stays where it is in one of six frames, by its own clock:
; the question costs 17 cycles. everybody: it is not asked, the shot is gone
.macro ACT name, everybody
	.export .ident(.sprintf("act_%s_%d", .string(name), THIS)) := .ident(.concat("a_", .string(name)))
.ident(.concat("a_", .string(name))):
	.if STEPS <> 50
	.ifblank everybody
	.local @goes
	lda <s_bits
	and a:shots_still
	beq @goes
	jmp stands_still
@goes:
	.endif
	.endif
.endmacro

; On to the next one: D = its page, X = what it does. Its link and its entry stand in the shot that has just acted. 20 cycles
.macro NEXT_SHOT
	ldx <s_go
	lda <s_link
	tcd
	jmp (.loword(shot_acts),x)
.endmacro

; Y = this shot. 6 cycles. Changes Y
.macro SHOT_Y
	tdc
	.if QUARTER
	ora #QUARTER
	.endif
	tay
.endmacro

; The same, and A stays
.macro SHOT_Y_KEEP
	pha
	SHOT_Y
	pla
.endmacro

; D = this shot itself: the routines of other.s know only one place. A changes only when it is not the first of its page
.macro SHOT_D
	.if QUARTER
	tdc
	ora #QUARTER
	tcd
	.endif
.endmacro

; Counts down. When something is due: the walls, before the next step, or the end, and then the next shot is on. 13 cycles when nothing is.
; When something is due it changes what `due` names (act.s)
.macro WAIT
	.local @go
	dec <s_wait
	bne @go
	jsr due
	bcc @go
	NEXT_SHOT
@go:
.endmacro

; x or y moves by its speed. 23 cycles
.macro MOVE_TO pos, speed
	.local @down, @done
	lda <speed
	bmi @down
	clc
	adc <pos
	sta <pos
	bcc @done
	inc <pos + 2
	bra @done
@down:	clc
	adc <pos
	sta <pos
	bcs @done
	dec <pos + 2
@done:
.endmacro

; Has it left its 32 pixels? Then its marks move along. 19 cycles. other: a routine in place of cell_x or cell_y, for shots that mark more.
; Changes X when it has, and when it is far away Y, w_1, w_2, too
.macro CELL_X other
	lda <s_x + 1
	sec
	sbc <s_cell_x
	cmp #64
	bcc :+
	.ifblank other
	jsr cell_x
	.else
	jsr other
	.endif
:
.endmacro
.macro CELL_Y other
	lda <s_y + 1
	sec
	sbc <s_cell_y
	cmp #64
	bcc :+
	.ifblank other
	jsr cell_y
	.else
	jsr other
	.endif
:
.endmacro

; Its next picture of `count`: s_frame + 1, and the same in s_picture. 30 cycles
.macro NEXT_FRAME count
	.local @same, @fits
	UNLESS_TICK @same
	inc <s_picture
	lda <s_frame
	inc a
	cmp #count
	bcc @fits
	lda <s_picture
	sec
	sbc #count
	sta <s_picture
	lda #0
@fits:	sta <s_frame
@same:
.endmacro

; It moves in x and y, and its marks with it. Changes what CELL_X and CELL_Y change
.macro BOTH
	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	CELL_X
	CELL_Y
.endmacro

; new_x, new_y = where the shot is
.macro HERE
	lda <s_x
	sta new_x
	lda <s_x + 2
	sta new_x + 2
	lda <s_y
	sta new_y
	lda <s_y + 2
	sta new_y + 2
.endmacro

; Level 3 of the missiles is pulled to a line. After a long way under a ceiling it can be far from it, so all 24 bits count: 8 to 23 of the line in
; s_mark, the low byte in s_timer behind the pull. The original holds the speed across below the top speed, too. Changes w_1
.macro SWING side, across
	.local @less, @more, @fast, @swung
	lda <side + 1
	cmp <s_mark
	bmi @more
	bne @less
	lda <side			; within the same half pixel
	and #$00FF
	sta w_1
	lda <s_timer + 1
	and #$00FF
	cmp w_1
	beq @less
	bcs @more
@less:	lda <s_timer
	and #$00FF
	eor #$FFFF
	sec
	adc <across
	bpl @swung
	cmp #.loword(1 - V_A00)
	bcs @swung
	bra @fast
@more:	lda <s_timer
	and #$00FF
	clc
	adc <across
	bmi @swung
	cmp #V_A00
	bcc @swung
@fast:	jsr swing_top			; one of the two families may be faster
@swung:	sta <across
.endmacro
; A = speed, at most s_frame to both sides
.macro SWING_TOP
swing_top:
	cmp #$8000
	bcs :+
	cmp <s_frame
	bcc :+++
	lda <s_frame
	rts
:	pha
	clc
	adc <s_frame
	bpl :+
	pla
	lda #0
	sec
	sbc <s_frame
	rts
:	pla
:	rts
.endmacro
