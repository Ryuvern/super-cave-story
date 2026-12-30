; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 346
; NAME ballos_platform
; BANK 7
; REST off
; One of the eight platforms that circle around Ballos' last form (type 346; the boss's part 0 is its parent, whose state leads it). Quote rides on them.
; States: 0 new, 10 they come out, 11 they wait for the spikes, 20 slowly to the left over the top, 30 slowly to the right, 40 and 50 the same twice as
; fast, 100 a rest before they turn round, 1001 he is beaten: they fall out of the room. He says the place on the circle in the direction's low byte. The
; angle: shared_ballos.inc.
; The original (0x46C1D0) knows 256 places on the circle: across a platform jumps from one to the next every 2 or 4 steps, up and down it flies evenly in between.
; At 60 steps both follow the angle, so that it goes round evenly. e_xspeed and e_yspeed are how far it went: they carry who stands on it.
.include "shared_ballos.inc"
.include "shared_long.inc"
OWN_FIELDS
OWN "plate_angle", 2		; 65,536 = a turn
OWN "plate_far", 2		; 32 = a pixel
OWN "plate_rests", 2		; it stands still, and HOLD is off
PLATE_FIRST	= 192 * 8
PLATE_FURTHEST	= 448 * 8
PLATE_BELOW	= POS($2000)	; the middle of the circle is so far below his own
PLATE_ABOVE	= POS($1000)	; Quote comes through it from below until he is so far above its middle
PLATE_FALLS	= ACCEL($40)
PLATE_WRAPS	= $A000		; the highest one goes up by $4320 at most
PLATE_DOWN	= $6000

	; the table of the eyes (342), which it reads by its whole address
	.ifndef rotator_circle
	.import rotator_circle : far
	.endif
	.define plate_circle rotator_circle

; Its place for the angle in A. steps: at 50 steps up and down it takes so many of them to the next place on the circle and keeps its speed in between.
; Changes A, X, Y, o_1, o_2
.macro PLATE_GOES steps
	.local @between
	CIRCLE_BEGINS plate_circle, e_plate_far
	ldx e_parent
	lda e_x
	sta o_1
	CIRCLE_ADDS {f:RECORDS + r_x,x}, {f:RECORDS + r_x + 2,x}, e_x
	sty FACTOR_2
	sta e_x + 2
	lda e_x
	sec
	sbc o_1
	sta e_xspeed
	.if STEPS = 50 && steps > 1
	lda e_plate_angle
	and #(steps - 1) * $100 / steps
	bne @between
	CIRCLE_ADDS {f:RECORDS + r_y,x}, {f:RECORDS + r_y + 2,x}, o_1
	sta o_2
	lda o_1
	clc
	adc #PLATE_BELOW
	sta o_1
	bcc :+
	inc o_2
:	lda o_1
	sec
	sbc e_y
	.if steps = 4
	bpl :+
	clc
	adc #3
:	cmp #$8000
	ror a
	cmp #$8000
	ror a
	.else
	bpl :+
	inc a
:	cmp #$8000
	ror a
	.endif
	sta e_yspeed
@between:
	MOVE_Y
	.else
	CIRCLE_ADDS {f:RECORDS + r_y,x}, {f:RECORDS + r_y + 2,x}, o_1
	sta e_y + 2
	lda o_1
	clc
	adc #PLATE_BELOW
	sta o_1
	bcc :+
	inc e_y + 2
:	sec
	sbc e_y
	sta e_yspeed
	lda o_1
	sta e_y
	.endif
.endmacro

; From the first lines on Y = his state
	ROUTINE ballos_platform
	ldx e_parent
	lda f:RECORDS + r_state,x
	tay
	lda p_yspeed
	jmi @jumps
@hard:	lda e_bits			; it is hard nearly always
	bit #BIT_HARD
	bne @state
	ora #BIT_HARD
	sta e_bits
@state:	lda e_state
	cpy #BALLOS_BEATEN
	jcs @to_beaten
	cmp #30
	jeq @right
	jcs @fast
	cmp #20
	jne @comes
; Slowly to the left
	cpy #421
	jeq @left_faster
	cpy #423
	jeq @left_ends
	CIRCLE_TURNS e_plate_angle, -64
@slowly:
	PLATE_GOES 4
	NEXT_OBJECT
@to_beaten:
	jmp @beaten
@right:	cpy #425
	jeq @right_faster
	cpy #427
	jeq @right_ends
	CIRCLE_TURNS e_plate_angle, 64
	jmp @slowly
@jumps:	lda e_y				; he comes up: it is in his way only when he is above it
	sec
	sbc p_y
	tax
	lda e_y + 2
	sbc p_y + 2
	bmi @soft
	jne @hard
	cpx #PLATE_ABOVE
	jcs @hard
@soft:	lda #BIT_HARD
	trb e_bits
	jmp @state

; Twice as fast
@fast:	cmp #50
	jeq @fast_right
	jcs @others
	cpy #422
	jeq @left_slower
	CIRCLE_TURNS e_plate_angle, -128
@fast_way:
	PLATE_GOES 2
	NEXT_OBJECT
@fast_right:
	cpy #426
	beq @right_slower
	CIRCLE_TURNS e_plate_angle, 128
	jmp @fast_way

; He changes the pace. This step still turns as before
@left_faster:
	lda #40
	sta e_state
	CIRCLE_TURNS e_plate_angle, -64
	jmp @fast_way
@right_faster:
	lda #50
	sta e_state
	CIRCLE_TURNS e_plate_angle, 64
	jmp @fast_way
@left_slower:
	lda #20
	sta e_state
	CIRCLE_TURNS e_plate_angle, -128
	jmp @slowly
@right_slower:
	lda #30
	sta e_state
	CIRCLE_TURNS e_plate_angle, 128
	jmp @slowly
@left_ends:
	CIRCLE_TURNS e_plate_angle, -64
	bra @ends
@right_ends:
	CIRCLE_TURNS e_plate_angle, 64
@ends:	lda #100
	sta e_state
	jmp @still

; States below 20. 0: its place on the circle, from the number in its direction
@comes:	cmp #11
	beq @waits
	cmp #10
	beq @out
	lda #10
	sta e_state
	lda e_dir			; the original's 0, 1, 2 are 1, 2, 0 here
	cmp #3
	bcs :+
	dec a
	bpl :+
	lda #2
:	xba
	and #$FF00
	sta e_plate_angle
	lda #PLATE_FIRST
	sta e_plate_far
	inc e_plate_rests		; so that @moves sets HOLD and looks at the first way
; State 10: further out until it is far enough
@out:	lda e_plate_far
	cmp #PLATE_FURTHEST
	bcs @is_out
	CIRCLE_STEP 64
	adc e_plate_far
	.if STEPS <> 50
	cmp #PLATE_FURTHEST
	bcc :+
	lda #PLATE_FURTHEST
:	.endif
	sta e_plate_far
	lda e_plate_angle
	jmp @stands
@to_right:
	.if STEPS = 50			; between two places it waits for the next one
	stz e_yspeed
	.endif
	lda #30
	bra @sets_out
@is_out:
	inc e_state
	bra @still
@waits:	cpy #411
	bne @still
	jmp @to_left
; State 100, or he is beaten
@others:
	cmp #1000
	jcs @beaten
	cpy #424
	beq @to_right
	cpy #428
	bne @still
	.if STEPS = 50
	stz e_yspeed
	.endif
@to_left:
	lda #20
@sets_out:
	sta e_state
	stz e_plate_rests
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_plate_angle
	jmp @slowly
; It stands on the circle, but he may move. The drawing hears when it begins or ends to move
@still:	lda e_plate_angle
@stands:
	PLATE_GOES 1
	lda e_xspeed
	ora e_yspeed
	bne @moves
	lda e_plate_rests
	bne @end
	inc e_plate_rests
	HOLD 0
@end:	NEXT_OBJECT
@moves:	lda e_plate_rests
	beq @end
	stz e_plate_rests
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_yspeed			; in its first step the lowest one goes down by more than a word with a sign can say: as fast for whoever is there, and not upwards
	bpl @end
	cmp #PLATE_WRAPS
	bcs @end
	lda #PLATE_DOWN
	sta e_yspeed
	NEXT_OBJECT

; He is beaten: it falls out of the room, and nobody can stand on it
@beaten:
	cmp #1001
	beq @falls
	lda #1001
	sta e_state
	stz e_xspeed
	stz e_yspeed
	HOLD HOLD_DOWN
@falls:	lda #BIT_HARD
	trb e_bits
	lda e_yspeed
	clc
	adc #PLATE_FALLS
	sta e_yspeed
	lda map_height			; below the room? A row has 32 half pixels
	.repeat 5
	asl a
	.endrepeat
	cmp e_y + 1
	bmi @gone
	beq @edge
@drops:	MOVE_Y
	NEXT_OBJECT
@edge:	lda e_y
	and #$00FF
	beq @drops
@gone:	OBJECT_ENDS
