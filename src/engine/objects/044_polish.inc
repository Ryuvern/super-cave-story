; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 44
; NAME polish
; BANK 2
; BETWEEN x=polish_rest_x y=polish_rest_y
; Polish (type 44) of the Sand Zone: it runs along floor, walls and ceiling in small hops and breaks into ten small ones (45) as soon as it has lost
; 20 of its 120 life. The original's 0x42EAB0. States: 0 and 1 new, 2 to 5 = floor, right wall, ceiling, left wall; 6 to 9 = the other way round.
; Its life is asked only while it shakes: who takes life from it makes it shake in the same moment.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "polish_rest_x", 2
OWN "polish_rest_y", 2
POLISH_PULL	= POS($20)
POLISH_BOUNCE	= POS($100)
POLISH_FASTEST	= POS($200)
POLISH_HOLDS	= 100			; it breaks with this much life or less
POLISH_PARTS	= 10
; In the game at 60 steps (not the comparison build) they come in three steps where many others are near the picture (sight_near, step.s): four, three
; and three. Ten new ones cost 45,000 cycles in the step in which they are made, first move and are hit by the shot that broke it, and as much again when it kills all ten. Until
; the last ones are there it stays, and nobody sees or meets it.
; By how many are there and not by the time of the last frame: each of the small ones draws random numbers
POLISH_CROWD	= 3
	.ifdef FRAME_BUSY
.import sight_near : far
	.endif
POLISH_AT_ONCE	= 4
POLISH_A_STEP	= 3
.assert (POLISH_PARTS - POLISH_AT_ONCE) .mod POLISH_A_STEP = 0, error
POLISH_REST	= 10			; the state: e_timer2 = how many still have to come

; POLISH_RUNS: one state: `pull` in the speed `down` presses it to its side `lies` (a bit of e_touch). There it hops off and gets faster in the speed
; `along`. At the wall `turns` it goes over into the state `next`. In the air, most of its steps, it moves here: `down` is in A already, and
; there is no way to @goes: 4 cycles less.
.macro POLISH_RUNS down, pull, lies, along, push, turns, next
	.local @touches, @there, @on, @hops, @moves, @starts, @hit
	lda down
	clc
	adc #.loword(pull)
	.if (pull) > 0
	cmp #POLISH_FASTEST + 1
	bmi @there
	lda #POLISH_FASTEST
	.else
	cmp #.loword(-POLISH_FASTEST)
	bpl @there
	lda #.loword(-POLISH_FASTEST)
	.endif
@there:	sta down
	ldx e_touch
	bne @touches
	ldx e_shaking
	bne @hit
	.if .xmatch(down, e_yspeed)
	MOVE_BY_A e_y
	MOVE_X
	.else
	MOVE_BY_A e_x
	MOVE_Y
	.endif
	jmp @shows
@hit:	jmp @shakes
@touches:				; A = down
	.if (pull) > 0			; does it still fly off from there?
	cmp #1
	bmi @on
	.else
	cmp #0
	bpl @on
	.endif
	txa
	and #lies
	beq @on
	.if (pull) > 0
	lda #.loword(-POLISH_BOUNCE)
	.else
	lda #POLISH_BOUNCE
	.endif
	sta down
	lda along
	beq @starts
@moves:	clc
	adc #.loword(push)
	.if (push) > 0
	cmp #POLISH_FASTEST + 1
	bmi @hops
	lda #POLISH_FASTEST
	.else
	cmp #.loword(-POLISH_FASTEST)
	bpl @hops
	lda #.loword(-POLISH_FASTEST)
	.endif
@hops:	sta along
@on:	txa
	and #turns
	beq :+
	lda #next
	sta e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
:	jmp @goes
@starts:				; its first hop: from here on it moves both ways
	HOLD HOLD_ACROSS | HOLD_DOWN
	ldx e_touch
	lda #0
	bra @moves
.endmacro

	ROUTINE polish
	FLIES_BEGINS e_polish_rest_x, e_polish_rest_y
	lda e_state
	asl a
	tax
	cpx #2 * 10
	bcs @above
	jmp (.loword(@states),x)
@above:
	.ifdef FRAME_BUSY
	cpx #2 * POLISH_REST
	bne @goes
	jmp @rest
	.endif
; Its way by both speeds, for the steps in which it touches something or is in a new state
@goes:	lda e_shaking
	bne @shakes
	MOVE_X
	MOVE_Y
@shows:
	lda e_frame			; two pictures in turn: 0 and 1, or 2 and 3 when it was placed looking to the left
	lsr a
	lda e_dir			; DIR_LEFT = 1
	tax
	rol a
	eor #1
	sta e_frame
	asl a				; its picture, in nearly each step: cheaper than to let the drawing work it out. As PICTURE_IS_A,
	asl a				; with the direction that is in X already
	adc e_pics
	dex
	bne :+
	inc a
	inc a
:	sta e_pic
@end:	jmp @finish

@shakes:				; it was hit: half as fast
	lda e_hp
	cmp #POLISH_HOLDS + 1
	bmi @breaks
	lda e_xspeed
	bpl :+
	inc a
:	cmp #$8000
	ror a
	MOVE_BY_A e_x
	lda e_yspeed
	bpl :+
	inc a
:	cmp #$8000
	ror a
	MOVE_BY_A e_y
	jmp @shows

; It has lost 20 of its life: the ten small ones come where it is, and it is gone. They stand behind it in the list (e_place), so they act in this step
@breaks:
	NEW_HERE
	NEW_PLAIN
	ldx #POLISH_PARTS
	.ifdef FRAME_BUSY
	lda f:sight_near
	cmp #POLISH_CROWD + 1
	bcs @many
	.endif
	lda #45
	ldy e_place
	jsr create_many
	jsr @burst
	OBJECT_ENDS
; @burst: smoke and the sound of its end, at new_x, new_y. Changes: A, X, Y
@burst:	lda #16
	ldx #8
	CALL_NEAR smoke_right
	SOUND SOUND_POP
	rts
	.ifdef FRAME_BUSY
; Too many are near the picture: four now, and it becomes a thing that nobody sees or meets, until the other six are there
@many:	lda #45
	ldx #POLISH_AT_ONCE
	ldy e_place
	jsr create_many
	jsr @burst
	stz e_bits
	stz e_damage
	stz e_xspeed
	stz e_yspeed
	lda #POLISH_PARTS - POLISH_AT_ONCE
	sta e_timer2
	lda #POLISH_REST
	sta e_state
	HIDE
	NEXT_OBJECT
@rest:	NEW_HERE
	NEW_PLAIN
	lda #45
	ldx #POLISH_A_STEP
	ldy e_place
	jsr create_many
	lda e_timer2
	sec
	sbc #POLISH_A_STEP
	sta e_timer2
	beq @last_ones
	NEXT_OBJECT
@last_ones:
	OBJECT_ENDS
	.endif

@first:					; both ways begin with one step of a fall
	HOLD HOLD_DOWN
	lda #1
	sta e_frame
	stz e_pic
	ldx e_dir
	cpx #DIR_LEFT
	bne :+
	lda #8 - 1
:	inc a				; 8 or 2
	sta e_state
@floor_right:
	POLISH_RUNS e_yspeed, POLISH_PULL, TOUCH_FLOOR, e_xspeed, POLISH_BOUNCE, TOUCH_RIGHT, 3
@right_up:
	POLISH_RUNS e_xspeed, POLISH_PULL, TOUCH_RIGHT, e_yspeed, -POLISH_BOUNCE, TOUCH_UP, 4
@ceiling_left:
	POLISH_RUNS e_yspeed, -POLISH_PULL, TOUCH_UP, e_xspeed, -POLISH_BOUNCE, TOUCH_LEFT, 5
@left_down:
	POLISH_RUNS e_xspeed, -POLISH_PULL, TOUCH_LEFT, e_yspeed, POLISH_BOUNCE, TOUCH_FLOOR, 2
@floor_left:
	POLISH_RUNS e_yspeed, POLISH_PULL, TOUCH_FLOOR, e_xspeed, -POLISH_BOUNCE, TOUCH_LEFT, 7
@left_up:
	POLISH_RUNS e_xspeed, -POLISH_PULL, TOUCH_LEFT, e_yspeed, -POLISH_BOUNCE, TOUCH_UP, 8
@ceiling_right:
	POLISH_RUNS e_yspeed, -POLISH_PULL, TOUCH_UP, e_xspeed, POLISH_BOUNCE, TOUCH_RIGHT, 9
@right_down:
	POLISH_RUNS e_xspeed, POLISH_PULL, TOUCH_RIGHT, e_yspeed, POLISH_BOUNCE, TOUCH_FLOOR, 6
@states:
	.word .loword(@first), .loword(@first), .loword(@floor_right), .loword(@right_up), .loword(@ceiling_left), .loword(@left_down)
	.word .loword(@floor_left), .loword(@left_up), .loword(@ceiling_right), .loword(@right_down)
@finish:	FLIES_ENDS e_polish_rest_x, e_polish_rest_y
