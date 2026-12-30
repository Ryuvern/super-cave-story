; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 313
; NAME ma_pignon
; BANK 2
; BETWEEN x=pignon_rest_x y=pignon_rest_y
; Ma Pignon (type 313), in the storage under the Graveyard (room 83): he jumps about; every fifth time he hangs in the air and charges from wall to wall,
; so that rocks (314) fall; every 13th time he runs below Quote, flies up through the ceiling and rains clones of himself (315). A script begins (100) and
; ends (500) the fight.
; The original's 0x464BB0, and its states: 0 new, 1 stands and 2 shuts his eyes before the fight, 100 it begins, 110 waits, 120 bends his knees, 130 in the
; air, 140 has landed, 200 hangs in the air, 210 charges, 220 and 221 rocks fall, 300 and 301 runs, 310 bends his knees, 320 flies up, 330 and 331 clones
; fall, 500 and 501 is beaten. e_timer = steps in this state, e_timer2 = jumps since the last charge, e_ymark = jumps since the last clones, e_xmark =
; where he trembles.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "pignon_rest_x", 2
OWN "pignon_rest_y", 2
OWN "pignon_outside", 2		; no walls count for him: as BIT_NO_WALLS in the original
.include "shared_ma_pignon.inc"
.include "shared_chance.inc"

MAP_ROCKS	= POS($2000)
MAP_CHARGES	= POS($5FF)
MAP_RUNS	= POS($400)
MAP_FLIES	= POS($800)
MAP_STANDS	= POS($40)		; his pull before the fight, and when he is beaten
MAP_SINKS	= POS($20)
MAP_TREMBLES	= POS($200)

; This picture from now on, and it says so only when it is another one. Changes A
.macro MAP_SHOWS number
	.local @same
	lda e_frame
	.if number
	cmp #number
	beq @same
	lda #number
	sta e_frame
	.else
	beq @same
	stz e_frame
	.endif
	PICTURE_CHANGED
@same:
.endmacro
; One more step in this state: goes to `wait` until e_timer is above `most`, then on to the next line. Changes A
.macro MAP_COUNTS most, wait
	inc e_timer
	lda e_timer
	cmp #TIME(most) + 1
	jcc wait
.endmacro
; FALL_HOLDS lets him rest before the fight: no other state knows that. Changes A
.macro MAP_RESTS_NOT
	.local @not
	bit e_touch
	bpl @not
	lda e_mode
	bne @not
	lda e_floor
	beq @not
	REST_ENDS
@not:
.endmacro
; Nothing hurts him from now on, and he hurts Quote with 10. Changes A
.macro MAP_ARMED
	lda e_bits
	and #.loword(~BIT_SHOOTABLE)
	ora #BIT_STOPS_SHOTS
	sta e_bits
	lda #10
	sta e_damage
.endmacro
; In 30 steps five things fall: the routine `do` makes one in each 6th step. Then he comes down again. Ends the routine
.macro MAP_RAINS do
	.local @not
	inc e_timer
	lda e_timer
	lsr a				; a multiple of 6 is even, and of 3: times the inverse of 3 in 16 bits it is small then
	bcs @not
	sta FACTOR_1
	lda #$AAAB
	sta FACTOR_2
	nop
	lda PRODUCT
	cmp #$5556
	bcs @not
	jsr do
@not:	lda e_timer
	cmp #TIME(30) + 1
	jcc @shots
	jmp @comes_down
.endmacro

	ROUTINE ma_pignon
	FLIES_BEGINS e_pignon_rest_x, e_pignon_rest_y
	lda e_state
	cmp #130
	jne @other
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq @flies
	MA_TURNS_BACK
; State 130, in the air: X = his picture for this speed, 3 rises, 0 near the top, 4 falls
@flies:	ldx #3
	lda e_yspeed
	bmi @up
	cmp #MA_SINKS + 1
	bcc @top
	ldx #4
	bra @pulls
@up:	cmp #.loword(-MA_RISES)
	bcc @pulls
@top:	ldx #0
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
	.if STEPS = 50
	lda e_bits
	and #BIT_NO_WALLS
	.else
	lda e_pignon_outside
	.endif
	bne @outside
@walls:	lda e_timer2
	cmp #5
	jcs @aims
@falls:	bit e_touch
	bmi @lands
@shots:	MA_SHOTS
@moves:	lda e_xspeed
	beq :+
	MOVE_BY_N e_x
:	lda e_yspeed
	beq :+
	MOVE_BY_N e_y
:	jmp @finish
@outside:
	MA_IS_INSIDE @walls
	stz e_pignon_outside
	BITS_OFF BIT_NO_WALLS
	jmp @walls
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
@aims:	lda p_y				; from the fifth jump on: is Quote less than 4 pixels below him, or above?
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	bmi @hangs
	jne @falls
	cpx #POS($800)
	jcs @falls
; Yes: he stops in the air (200)
@hangs:	bit e_touch
	bpl :+
	MAP_SHOWS 2
:	lda #200
	sta e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	HOLD 0
	jmp @shots

; A = e_state, any but 130
@other:	cmp #1
	jeq @stands
	cmp #110
	beq @waits
	cmp #120
	jeq @bends
	cmp #140
	jeq @landed
	cmp #200
	jcs @far_states
	cmp #0
	jeq @first
	cmp #2
	jeq @blinks
	cmp #100
	jcc @capped
	jne @shots
	MAP_RESTS_NOT			; the fight begins
	stz e_timer
	stz e_timer2
	lda #110
	sta e_state
; State 110: he waits for a moment; then he bends his knees, or with every 13th time he runs (300)
@waits:	lda #1
	sta e_damage
	FACE_QUOTE DIR_RIGHT
	MAP_SHOWS 0
	MAP_COUNTS 4, @shots_capped
	stz e_timer
	lda #120
	sta e_state
	inc e_ymark
	lda e_ymark
	cmp #13
	jcc @shots_capped
	stz e_ymark
	lda #300
	sta e_state
	jmp @shots_capped

; From state 1 to 2: he shuts his eyes
@winks:	lda #2
	sta e_state
	stz e_timer
	dec a
	sta e_frame
	PICTURE_CHANGED
	WITHIN e_x, p_x, POS($4000), @pulled
	FACE_QUOTE DIR_RIGHT
@pulled:
	MAP_RESTS_NOT			; with shut eyes he is not pulled down
	lda e_yspeed
	clc
	adc #MAP_STANDS
	sta e_yspeed
	jmp @capped
@to_wink:
	jmp @winks
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	lda e_y
	clc
	adc #POS($800)
	sta e_y
	PUT_Y
	bcc @stands
	inc e_y + 2
; State 1, before the fight
@stands:
	RANDOM_IS 121, 10, @to_wink
@looks:	WITHIN e_x, p_x, POS($4000), @still
	FACE_QUOTE DIR_RIGHT
@still:	FALL_HOLDS MAP_STANDS, MA_FASTEST
	jmp @finish
; State 2: his eyes open again
@blinks:
	MAP_COUNTS 8, @capped
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @capped
; Two ends of a step, with the fall no faster than it may be: without the look at the shots, and with it
@capped:
	jsr @caps
	jmp @moves
@shots_capped:
	jsr @caps
	jmp @shots
; @caps: his speed down is MA_FASTEST at most. Changes A, e_yspeed
@caps:	lda e_yspeed
	bmi :+
	cmp #MA_FASTEST + 1
	bcc :+
	lda #MA_FASTEST
	sta e_yspeed
:	rts

; State 120: he bends his knees, and jumps
@bends:	MAP_SHOWS 2
	MAP_COUNTS 4, @shots_capped
	lda #130
	sta e_state
	MAP_SHOWS 3
	MA_TAKES_OFF
	inc e_timer2
	jmp @shots
; State 140
@landed:
	MAP_SHOWS 2
	MAP_COUNTS 4, @shots_capped
	lda #110			; the count goes on from here: he jumps after one step
	sta e_state
	jmp @shots_capped

; 200 and more, with the flags of the comparison
@far_states:
	jne @not_200
	MAP_SHOWS 5			; he hangs in the air
	MAP_COUNTS 10, @shots_capped
	lda #210
	sta e_state
	lda #6
	sta e_frame
	PICTURE_CHANGED
	lda e_dir
	dec a
	bne @charges_right
	lda #.loword(-MAP_CHARGES)
	bra @charge_speed
@charges_right:
	lda #MAP_CHARGES
@charge_speed:
	sta e_xspeed
	SOUND SOUND_POP
	MAP_ARMED
	HOLD_ON HOLD_ACROSS
	jmp @capped

@not_200:
	cmp #210
	bne @not_210
	jsr @shines			; the charge, up to the wall
	lda e_xspeed
	jeq @capped
	bmi :+
	lda e_touch
	lsr a
	bcs @hits
	jmp @capped
:	bit e_touch
	bvs @hits
	jmp @capped
@hits:	lda #220
	sta e_state
	HOLD 0
	jmp @shots_capped

@not_210:
	cmp #221
	beq @rocks
	cmp #220			; he has hit the wall: the room shakes, and rocks fall
	bne @not_220
	inc e_state
	stz e_timer
	QUAKE TIME(16)
	SOUND SOUND_QUAKE
	lda #4
	sta e_damage
@rocks:	jsr @shines
	MAP_RAINS @rock

@not_220:
	cmp #300			; he runs below Quote
	bne @not_300
	inc e_state
	lda #9
	sta e_frame
	PICTURE_CHANGED
	FACE_QUOTE DIR_RIGHT
	HOLD_ON HOLD_ACROSS
	bra @runs
@not_300:
	cmp #301
	bne @not_301
@runs:
	lda e_frame
	dec a
	cmp #9
	bcs :+
	lda #11
:	sta e_frame
	PICTURE_CHANGED
@run:	lda e_dir
	dec a
	bne @runs_right
	lda #.loword(-MAP_RUNS)
	bra @run_speed
@runs_right:
	lda #MAP_RUNS
@run_speed:
	sta e_xspeed
	WITHIN e_x, p_x, POS($800), @run_on
	lda #310
	sta e_state
	stz e_timer
	stz e_xspeed
	MAP_SHOWS 2
	HOLD 0
@run_on:
	jmp @shots_capped

@not_301:
	cmp #310			; he is below him, and flies up
	bne @not_310
	MAP_SHOWS 2
	MAP_COUNTS 4, @shots_capped
	lda #320
	sta e_state
	lda #13
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-MAP_FLIES)
	sta e_yspeed
	SOUND SOUND_POP
	BITS_ON BIT_NO_WALLS
	inc e_pignon_outside
	MAP_ARMED
	HOLD HOLD_DOWN
	jmp @moves

@not_310:
	cmp #320
	bne @not_320
	jsr @whirls			; up through the ceiling
	lda e_y + 1
	cmp #POS($2000) / 256
	bpl :+
	lda #330
	sta e_state
	jmp @shots_capped
:	jmp @capped

@not_320:
	cmp #331
	beq @clones
	cmp #330			; he is above the room, and clones fall
	bne @not_330
	inc e_state
	stz e_yspeed
	stz e_timer
	HOLD 0
	QUAKE TIME(16)
	SOUND SOUND_QUAKE
@clones:
	jsr @whirls
	MAP_RAINS @clone

@not_330:
	cmp #501
	beq @trembles
	cmp #500
	beq @his_end
	jcs @capped
	jmp @shots_capped
@his_end:
	inc e_state			; beaten: all clones end with him
	stz e_timer
	stz e_damage
	lda #8
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	HOLD HOLD_DOWN
	lda #TYPE_PIGNON_CLONE
	CALL_FAR obj_delete_type
@trembles:
	inc e_timer
@sinks:	bit e_touch
	bpl :+
	HOLD 0				; down
:	lda e_yspeed
	clc
	adc #MAP_SINKS
	sta e_yspeed
	ldx e_xmark + 2
	lda e_timer
	lsr a
	lda e_xmark
	bcs :+
	adc #MAP_TREMBLES		; the carry is clear
	bcc :+
	inx
:	sta e_x
	stx e_x + 2
	jmp @capped

; Behind the rocks and the clones: he comes down, in state 130
@comes_down:
	stz e_timer2
	lda #130
	sta e_state
	lda #3
	sta e_damage
	HOLD_ON_SPEEDS
	HOLD_ON HOLD_DOWN
	jmp @shots
; @shines: the pictures 6 and 7 of his charge in turn. Changes A
@shines:
	lda e_frame
	inc a
	cmp #8
	bcc :+
	lda #6
:	sta e_frame
	PICTURE_CHANGED
@shone:	rts
; @whirls: the pictures 13 and 12 of his flight upwards in turn. Changes A
@whirls:
	lda e_frame
	dec a
	cmp #12
	bcs :+
	lda #13
:	sta e_frame
	PICTURE_CHANGED
	rts
; @rock, @clone: a rock (314) in the second row of the room, a clone (315) in the first, in one of the columns 4 to 16. Changes A, X, Y, new_*, t_*
@rock:	lda #MAP_ROCKS
	sta new_y
	lda #314
	bra @drops
@clone:	stz new_y
	lda #315
@drops:	pha
	stz new_y + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #13
	jsr random_below
	clc
	adc #4
	pha
	lsr a
	lsr a
	lsr a
	sta new_x + 2
	pla
	.repeat 5
	asl a
	.endrepeat
	xba
	and #$FF00
	sta new_x
	pla
	ldy #LATE_PLACES
	jmp make_object
@finish:
	.if STEPS <> 50
	lda e_pignon_outside
	jne @shown
	.endif
	FLIES_ENDS e_pignon_rest_x, e_pignon_rest_y, , @shown
