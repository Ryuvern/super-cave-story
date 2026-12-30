; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 315
; NAME pignon_clone
; BANK 2
; BETWEEN x=clone_rest_x y=clone_rest_y
; A clone of Ma Pignon (type 315), who makes five of them, one after the other (313, room 83): it falls from above, jumps about and is gone after 300
; steps. The original's 0x465F60, and its states:
; 0 falling through the ceiling, 110 between two jumps, 120 about to jump, 130 in the air, 140 landed. e_timer = steps in this state,
; e_timer2 = steps it has lived.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "clone_rest_x", 2
OWN "clone_rest_y", 2
.include "shared_ma_pignon.inc"

CLONE_LIVES	= TIME(300)

	ROUTINE pignon_clone
	FLIES_BEGINS e_clone_rest_x, e_clone_rest_y
	lda e_state
	cmp #130
	jne @other
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	jne @wall
; State 130, in the air: X = its picture for this speed, 3 rises, 4 near the top, 0 falls
@flies:	ldx #3
	lda e_yspeed
	bmi @up
	cmp #MA_SINKS + 1
	bcc @top
	ldx #0
	bra @pulls
@up:	cmp #.loword(-MA_RISES)
	bcc @pulls
@top:	ldx #4
@pulls:	clc
	adc #MA_FALL
	cmp #MA_FASTEST + 1
	bmi :+
	lda #MA_FASTEST
:	sta e_yspeed
	cpx e_frame
	beq :+
	stx e_frame
	PICTURE_CHANGED
:	FACE_QUOTE DIR_RIGHT
	bit e_touch
	jmi @lands
@shots:	MA_SHOTS
@lives:
	lda e_timer2
	inc a
	sta e_timer2
	cmp #CLONE_LIVES + 1
	bcs @ends
@moves:	lda e_xspeed
	beq :+
	MOVE_BY_N e_x
:	lda e_yspeed
	beq :+
	MOVE_BY_N e_y
:	jmp @finish
@wall:	MA_TURNS_BACK
	jmp @flies
@ends:	OBJECT_VANISHES
; The floor
@lands:	lda #140
	sta e_state
	stz e_timer
	stz e_xspeed
	lda #2
	sta e_frame
	PICTURE_CHANGED
	HOLD 0
	jmp @shots

; A = e_state, any but 130
@other:	cmp #110
	beq @waits
	cmp #120
	beq @bends
	cmp #140
	jeq @landed
	cmp #0
	jeq @first
	cmp #100
	beq @begins
	jcc @lives			; no states of its own
	jmp @shots
@begins:				; nobody sets this state, but the original has it
	lda #110
	sta e_state
	stz e_timer
@waits:	FACE_QUOTE DIR_RIGHT
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:
	lda e_timer
	inc a
	cmp #MA_WAITS + 1
	bcc :+
	lda #120
	sta e_state
	lda #0
:	sta e_timer
@go_on:	jmp @capped
@bends:	jsr @crouches
	inc e_timer
	lda e_timer
	cmp #MA_WAITS + 1
	bcc @go_on
	lda #130
	sta e_state
	lda #4
	sta e_frame
	PICTURE_CHANGED
	MA_TAKES_OFF
	jmp @shots
@landed:
	jsr @crouches
	inc e_timer
	lda e_timer
	cmp #MA_WAITS + 1
	bcc @go_on
	lda #110			; the count goes on from here: it jumps after one step
	sta e_state
	bra @go_on
; @crouches: it shows picture 2. Changes A
@crouches:
	lda e_frame
	cmp #2
	beq :+
	lda #2
	sta e_frame
	PICTURE_CHANGED
:	rts
; The end of a step on the floor: the fall no faster than it may be
@capped:
	lda e_yspeed
	bmi :+
	cmp #MA_FASTEST + 1
	bcc :+
	lda #MA_FASTEST
	sta e_yspeed
:	jmp @shots

; State 0: falling through the ceiling; no shot meets it yet
@first:	lda e_frame
	cmp #4
	beq :+
	lda #4
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
:	lda e_yspeed
	clc
	adc #MA_FALL
	cmp #MA_FASTEST + 1
	bmi :+
	lda #MA_FASTEST
:	sta e_yspeed
	MA_IS_INSIDE @on
	lda #130
	sta e_state
	BITS_OFF BIT_NO_WALLS
	jmp @shots
@on:	jmp @lives
@finish:
	.if STEPS <> 50
	lda e_state			; no walls count for it yet
	jeq @inside
	.endif
	FLIES_ENDS e_clone_rest_x, e_clone_rest_y, , @inside
