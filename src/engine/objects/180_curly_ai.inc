; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 180
; NAME curly_ai
; BANK 3
; SHARED curly_time 2
; SHARED curly_x 4
; SHARED curly_y 4
; Curly at Quote's side in the Labyrinth (room 45) and in the Core (room 47): type 180. She runs to him, or to the enemy that shot last, and jumps
; when a wall stops her. Her gun (181 or 182) and her bubble (183) follow her. The original's 0x44B210. curly_time = steps for which curly_x,
; curly_y count: who shoots writes them (CURLY_AIMS_HERE).
; Pictures: 0 stands, 1 to 3 and 0 walks, 1 in the air, 4 to 7 and 5 the same looking up, 15 lies on the floor.
; States: 20 she comes in where he is; 40 and 41 she lies on the floor, and comes along after 1000 steps; 100 stands; 200 and 300 runs left and
; right; 210 and 310 jumps to the left and to the right. In every other state below 100 she only lets curly_time run down.
; e_timer = steps that she goes on running, or that she has lain; e_timer2 = steps at a wall; e_animtimer counts for her walking pictures.
; In the whole file Y = curly_time as it was when the step began: 0 = her goal is Quote, else the place curly_x, curly_y.
.include "shared_moves.inc"
.include "shared_curly.inc"
OWN_FIELDS
OWN "curly_order", 2			; 10 = the gun begins to shoot
.assert r_curly_order = CURLY_ORDER, error, "The guns look for it there"
CURLY_PULL	= ACCEL($20)
CURLY_FASTEST	= SPEED($300)
CURLY_FALLS	= ACCEL($33)
CURLY_LIGHT	= ACCEL($10)		; far from him, when she touches anything: so she gets higher and comes after him
CURLY_DEEPEST	= SPEED($5FF)
CURLY_JUMPS	= LAUNCH_600_33
CURLY_FAR	= $A000 / 256		; in half pixels
CURLY_CLOSE	= $2000 / 256
CURLY_LOST	= $14000 / 256		; he is so far below her: she runs to one end of the room, until she falls
CURLY_HIGHER	= $400 / 256
CURLY_WALL	= TIME(10)		; so long at a wall, and she jumps
.if STEPS = 50
CURLY_RUBS	= 8192			; of 65536 of her speed, when she stands
.else
CURLY_RUBS	= 6902			; 1 - (7/8) ^ (5/6)
.endif

; A different picture: A = its number
.macro CURLY_SHOWS_A
	.local @same
	cmp e_frame
	beq @same
	sta e_frame
	PICTURE_IS_A
@same:
.endmacro

; She runs to the left or right: her speed grows by CURLY_PULL, up to CURLY_FASTEST. Changes A
.macro CURLY_PULLS way
	.local @store
	lda e_xspeed
	.if way = DIR_LEFT
	sec
	sbc #CURLY_PULL
	bpl @store
	cmp #.loword(-CURLY_FASTEST)
	bcs @store
	lda #.loword(-CURLY_FASTEST)
	.else
	clc
	adc #CURLY_PULL
	bmi @store
	cmp #CURLY_FASTEST + 1
	bcc @store
	lda #CURLY_FASTEST
	.endif
@store:	sta e_xspeed
.endmacro

; Y = curly_time as it was when the step began, in the whole routine: not 0 = she goes to the enemy that shot last. The time runs down, in every
; state. With 70 steps left her gun gets its order; with 60 she may jump, and then it does not come back here but goes to curly_flies. Keeps Y.
; Changes A, X, and with 60 steps left t_1, t_3, o_5 to o_8
.macro CURLY_CLOCK
	.local @none
	tya
	beq @none
	.if STEPS <> 50
	ldx step50
	beq @none
	.endif
	dec a
	sta curly_time
	cmp #TIME(60)
	beq @asks
	cmp #TIME(70)
	bne @none
	lda #10				; her gun begins to shoot
	sta e_curly_order
	bra @none
@asks:	jsr curly_may_jump
	bcs @none
	jmp curly_flies			; she has jumped
@none:
.endmacro

; On when the place that she goes to is higher than it is far: |e_x - x| + $400 < e_y - y, otherwise to `no`. 20 cycles when it is not higher.
; Keeps Y. Changes A, X, o_1 to o_8
.macro CURLY_LOOKS_UP no
	.local @enemy, @asks
	tya
	bne @enemy
	lda e_y + 1
	sec
	sbc p_y + 1
	bmi no
	cmp #CURLY_HIGHER
	bcc no
	bra @asks
@enemy:	lda e_y + 1
	sec
	sbc curly_y + 1
	bmi no
	cmp #CURLY_HIGHER
	bcc no
@asks:	jsr curly_is_below
	bcc no
.endmacro

; She rests on the floor and is now pulled by `pull`, not by `other`: e_floor is what she would have fallen, for the step in which she leaves the
; floor. Only in the comparison build: it is 35/512 pixel
.macro CURLY_RESTS_WITH pull, other
	.if STEPS = 50
	.local @done, @rests
	lda e_mode
	bne @done
	ldx #pull
	lda e_floor
	cmp #other
	beq @rests
	ldx #.loword(-(pull))		; less than 0: the box is only this one place
	cmp #.loword(-(other))
	bne @done
@rests:	stx e_floor
@done:
	.endif
.endmacro

; She has just left the floor, on which another pull counted than now: FALL_HOLDS knows the beginning of a fall by its own pull alone. Changes A, X
.macro CURLY_LEAVES_WITH other
	.local @done
	lda e_yspeed
	cmp #other
	bne @done
	lda e_touch
	bmi @done
	HOLD_ON HOLD_DOWN
@done:
.endmacro

; She runs (state 300 here, 200 below), and it is not the floor alone that touches her: a wall, a slope, water, or in the air nothing
curly_right_touches:
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	jsr curly_stops
:	CURLY_PULLS DIR_RIGHT
	lda e_touch
	lsr a
	bcs curly_at_wall
	jmp curly_on
curly_at_wall:				; e_timer2: how long she pushes; above CURLY_WALL she jumps
	unless_tick :+
	inc e_timer2
:	jmp curly_runs
curly_left_touches:
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	jsr curly_stops
:	CURLY_PULLS DIR_LEFT
	bit e_touch
	bvs curly_at_wall
	jmp curly_on

	ROUTINE curly_ai
	lda curly_time
	tay
	lda e_state
	cmp #300
	beq curly_runs_right
	cmp #200
	beq curly_runs_left
	cmp #100
	beq @to_stands
	bcc @not_yet
	jmp curly_in_jump
@not_yet:
	jmp curly_begins
@to_stands:
	jmp curly_stands

; State 300 and 200, the usual step: only the floor touches her
curly_runs_right:
	lda e_touch
	cmp #TOUCH_FLOOR
	bne curly_right_touches
	CURLY_PULLS DIR_RIGHT
	bra curly_on
curly_runs_left:
	lda e_touch
	cmp #TOUCH_FLOOR
	bne curly_left_touches
	CURLY_PULLS DIR_LEFT
curly_on:	stz e_timer2		; no wall ahead of her
; Running to either side, or pushing against a wall
curly_runs:
	CURLY_CLOCK
	UNLESS_TICK_FAR curly_falls
	inc e_animtimer
	lda e_timer
	jeq curly_rests
	dec a
	sta e_timer
	lda e_timer2
	cmp #CURLY_WALL + 1
	jcs curly_jumps
	lda e_touch
	bpl curly_in_air
; On the floor: four pictures in turn, each for four steps, and 4 more than those when her goal is above her
	CURLY_LOOKS_UP @ahead
	lda e_animtimer
	lsr a
	lsr a
	inc a
	and #3
	ora #4
	bra curly_shows
@ahead:	lda e_animtimer
	lsr a
	lsr a
	inc a
	and #3
curly_shows:
	CURLY_SHOWS_A
	bra curly_falls

curly_in_air:
	CURLY_LOOKS_UP @ahead
	lda #5
	bra curly_shows
@ahead:	lda #1
	bra curly_shows

; The end of each step: she goes across by her speed
curly_moves:
	lda e_xspeed
	beq @end
	MOVE_BY_A e_x
@end:	NEXT_OBJECT

; How strongly she is pulled down: by CURLY_LIGHT when she is CURLY_FAR from Quote across or further and touches something or a slope is around her,
; else by CURLY_FALLS
curly_falls:
	.if STEPS <> 50			; at 50 e_floor has to be right, see below
	lda e_touch
	bpl @flies
	lda e_mode
	ora e_yspeed
	bne @flies
	lda e_floor
	beq @flies
	bpl curly_moves			; she rests on the floor
@flies:
	.endif
	lda e_x + 1
	sec
	sbc p_x + 1
	clc
	adc #CURLY_FAR
	beq @close_left
	cmp #2 * CURLY_FAR
	bcc @falls
	bne @light
	sep #$20			; within half a pixel
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @falls
@light:	lda e_touch
	beq @asks
@slow:	jmp curly_light
@asks:	jsr curly_at_slope
	bcs @slow
	bra @falls
@close_left:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcc @light
@falls:	CURLY_RESTS_WITH CURLY_FALLS, CURLY_LIGHT
	CURLY_LEAVES_WITH CURLY_LIGHT
	FALL_HOLDS CURLY_FALLS, CURLY_DEEPEST, 200
	jmp curly_moves

curly_light:
	CURLY_RESTS_WITH CURLY_LIGHT, CURLY_FALLS
	CURLY_LEAVES_WITH CURLY_FALLS
	FALL_HOLDS CURLY_LIGHT, CURLY_DEEPEST, 200
	jmp curly_moves

; State 100: she slows down, and runs again as soon as her goal is more than CURLY_CLOSE away across
curly_stands:
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	jsr curly_stops
:	lda e_xspeed			; 7/8 of it, rounded towards 0
	beq @still
	sta FACTOR_1
	bmi @left
	lda #.loword(-CURLY_RUBS)
	sta FACTOR_2
	clc
	lda e_xspeed
	adc PRODUCT + 2
	bra @slower
@left:	lda #.loword(-CURLY_RUBS)
	sta FACTOR_2
	clc
	nop
	lda PRODUCT
	adc #$FFFF
	lda PRODUCT + 2
	adc e_xspeed
@slower:
	sta e_xspeed
	bne @still
	HOLD_ACROSS_ENDS
@still:	stz e_timer2
	jsr curly_goal
	lda e_x + 1
	sec
	sbc a:1,x
	bmi @right
	cmp #CURLY_CLOSE
	bcc curly_waits
	bne @to_left
	sep #$20
	.a8
	lda a:0,x
	cmp e_x
	rep #$20
	.a16
	bcs curly_waits
@to_left:
	lda #200
	ldx #DIR_LEFT
	bra @runs
@right:	cmp #.loword(-CURLY_CLOSE)
	bcc @to_right
	bne curly_waits
	sep #$20
	.a8
	lda e_x
	cmp a:0,x
	rep #$20
	.a16
	bcs curly_waits
@to_right:
	lda #300
	ldx #DIR_RIGHT
@runs:	sta e_state
	stx e_dir
	PICTURE_CHANGED
	phy
	HOLD_ON HOLD_ACROSS
	ldx #TIME(20)
	ldy #TIME(60)
	jsr random_between
	sta e_timer
	ply
	jmp curly_runs

curly_waits:				; standing, or in the air with nothing to do
	CURLY_CLOCK
curly_looks:
	UNLESS_TICK_FAR curly_falls
	lda e_touch
	bmi :+
	jmp curly_in_air
:	CURLY_LOOKS_UP @ahead
	lda #4
	bra @shows
@ahead:	lda #0
@shows:	jmp curly_shows

curly_rests:				; her time to run is over
	lda #100
	sta e_state
	lda e_touch
	bmi :+
	jmp curly_in_air
:	lda #0
	jmp curly_shows
curly_jumps:				; still at the wall
	lda e_state
	clc
	adc #10
	sta e_state
	jsr curly_leaps
	lda e_touch
	bmi :+
	jmp curly_in_air
:	lda #1
	jmp curly_shows
curly_flies:				; to the enemy
	CURLY_LOOKS_UP @ahead
	lda #5
	jmp curly_shows
@ahead:	lda #1
	jmp curly_shows

curly_leaps:				; she leaves the floor with a sound. Keeps Y. Changes A, X, e_yspeed; e_timer2 = 0
	stz e_timer2
	lda #.loword(-CURLY_JUMPS)
	sta e_yspeed
	phy
	HOLD_ON HOLD_ACROSS | HOLD_DOWN
	SOUND SOUND_JUMP
	ply
	rts

; State 210 and 310, a jump to the left and to the right: most of the time she is in the air and touches nothing
curly_in_jump:
	ldx e_touch
	jne curly_jump_touches
	cmp #310
	bne @left
	CURLY_PULLS DIR_RIGHT
	lda #DIR_RIGHT
	bra @faces
@left:	CURLY_PULLS DIR_LEFT
	lda #DIR_LEFT
@faces:	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	CURLY_CLOCK
	unless_tick @falls
	CURLY_LOOKS_UP @ahead
	lda #5
	bra @shows
@ahead:	lda #1
@shows:	CURLY_SHOWS_A
@falls:	lda e_x + 1			; as curly_falls: is she far from him?
	sec
	sbc p_x + 1
	clc
	adc #CURLY_FAR
	beq @close_left
	cmp #2 * CURLY_FAR
	bcc @heavy
	bne @far
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @heavy
@far:	jsr curly_at_slope
	bcc @heavy
	lda #CURLY_LIGHT
	bra @pulls
@close_left:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcc @far
@heavy:	lda #CURLY_FALLS
@pulls:	clc
	adc e_yspeed
	cmp #CURLY_DEEPEST + 1
	bmi :+
	lda #CURLY_DEEPEST
:	sta e_yspeed
	MOVE_BY_A e_y
	jmp curly_moves

; The same when something touches her: with the floor under her the jump is over
curly_jump_touches:
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	jsr curly_stops
:	lda e_state
	cmp #310
	beq @jumps_right
@jumps_left:
	CURLY_PULLS DIR_LEFT
	ldx #DIR_LEFT
	bra @jumps
@jumps_right:
	CURLY_PULLS DIR_RIGHT
	ldx #DIR_RIGHT
@jumps:	cpx e_dir
	beq :+
	stx e_dir
	PICTURE_CHANGED
:	lda e_touch
	bpl :+
	lda #100
	sta e_state
:	jmp curly_waits

; ---- Rare things

; curly_may_jump: 60 steps are left; when she is on the floor she jumps to the enemy, in two of three cases. In: Y = curly_time, not 0. Out: carry
; clear: she has jumped, state 210 or 310. Keeps Y. Changes A, X, t_1, t_3, o_5 to o_8
curly_may_jump:
	lda e_touch
	bpl @no
	phy
	lda #3
	jsr random_below
	ply
	cmp #0
	beq @no
	jsr curly_leaps
	jsr curly_goal
	lda a:0,x
	cmp e_x
	lda a:2,x
	sbc e_x + 2
	bmi @to_left			; she is further right
	lda #310
	sta e_state
	clc
	rts
@to_left:
	lda #210
	sta e_state
	clc
	rts
@no:	sec
	rts

; curly_goal: X = the place that she goes to, x and y of 4 bytes each in bank 0: Quote, the enemy that shot last, or one end of the room when Quote
; is 160 pixels below her or more. In: Y = curly_time. Keeps Y. Changes A, o_5 to o_8 (they hold the place when it is not Quote)
curly_goal:
	lda p_y + 1
	sec
	sbc e_y + 1
	bmi @seen
	cmp #CURLY_LOST
	bcc @seen
	bne @lost
	sep #$20			; within half a pixel
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcc @lost
@seen:	ldx #.loword(p_x)
	tya
	beq @done
	lda curly_x
	sta o_5
	lda curly_x + 2
	sta o_6
	lda curly_y
	sta o_7
	lda curly_y + 2
	sta o_8
	bra @here
; She has lost him: to the right end in the upper 256 pixels of the room, below them to the left end, at her own height
@lost:	stz o_5
	stz o_6
	lda e_y
	sta o_7
	lda e_y + 2
	sta o_8
	cmp #$0002
	bpl @here
	lda #$0028
	sta o_6
@here:	ldx #.loword(o_5)
@done:	rts

; curly_is_below: carry set: her goal is higher than it is far, |e_x - x| + $400 < e_y - y. In: A = e_y - y in half pixels, 4 or more; the carry is
; set; Y = curly_time. Keeps Y. Changes A, X, o_1 to o_8. The second bytes decide, except within half a pixel
curly_is_below:
	sbc #CURLY_HIGHER
	sta o_1
	tya
	bne @enemy
	lda e_x + 1
	sec
	sbc p_x + 1
	bpl @beside
	bra @left
@enemy:	lda p_y + 1			; has she lost Quote, whatever the enemy does?
	sec
	sbc e_y + 1
	bmi :+
	cmp #CURLY_LOST
	bcs @exactly
:	lda e_x + 1
	sec
	sbc curly_x + 1
	bpl @beside
@left:	eor #$FFFF
	inc a
@beside:
	clc
	sbc o_1
	inc a
	inc a				; 0 to 2: too close to say
	bmi @below
	cmp #3
	bcc @exactly
	clc
	rts
@below:	sec
	rts
; Too close to say: the whole numbers, o_1 = |e_x - x| + $400 and o_3 = e_y - y
@exactly:
	jsr curly_goal
	lda e_x
	sec
	sbc a:0,x
	sta o_1
	lda e_x + 2
	sbc a:2,x
	sta o_2
	bpl @distance
	lda #0
	sec
	sbc o_1
	sta o_1
	lda #0
	sbc o_2
	sta o_2
@distance:
	lda e_y
	sec
	sbc a:4,x
	sta o_3
	lda e_y + 2
	sbc a:6,x
	sta o_4
	lda o_1
	clc
	adc #CURLY_HIGHER * 256
	sta o_1
	bcc @compared
	inc o_2
@compared:
	lda o_1
	cmp o_3
	lda o_2
	sbc o_4
	bmi @higher
	clc
	rts
@higher:
	sec
	rts

; curly_at_slope: in the air and touching nothing: carry set when one of the four tiles around her is a slope of the floor. The original counts that
; as touching. Changes A, X, o_1 to o_3
curly_at_slope:
	lda e_y + 1
	bmi @no
	lsr a				; 32 half pixels a tile, 2 bytes a row
	lsr a
	lsr a
	lsr a
	and #$FFFE
	tax
	lda e_x + 1
	bmi @no
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	clc
	adc f:ROW_START + 4,x
	tax
	lda f:WALL_MAP,x
	sta o_1
	txa
	clc
	adc map_pitch
	tax
	lda f:WALL_MAP,x
	sta o_2
	ora o_1				; $54 to $57, in water $74 to $77: these three bits are in none of them, mostly
	and #$5454
	beq @no
	sta o_3
	and #$00FF
	cmp #$0054
	beq @asks
	lda o_3
	cmp #$5400
	bcc @no
@asks:	lda o_1
	jsr @slopes
	bcs @done
	lda o_2
@slopes:				; A = two tiles. Carry set: one of them is a slope. Changes A
	and #$DCDC
	eor #$5454
	bit #$00FF
	beq @yes
	bit #$FF00
	beq @yes
@no:	clc
@done:	rts
@yes:	sec
	rts

; curly_stops: a wall stops her: her speed becomes 0 when it leads into a wall that she touches. Changes A, X
curly_stops:
	lda e_xspeed
	beq @done
	bmi @left
	lda e_touch
	lsr a
	bcc @done
@stops:	stz e_xspeed
	lda e_state
	cmp #100
	bne @done
	HOLD_ACROSS_ENDS		; the others go on pulling
@done:	rts
@left:	bit e_touch
	bvs @stops
	rts

; State 20: she comes in at Quote's place; 40 and 41: she lies on the floor
curly_begins:
	cmp #41
	beq @waits
	cmp #40
	beq @lies
	cmp #20
	beq @comes
	bra @on
@lies:	inc e_state
	stz e_timer
	lda #15
	sta e_frame
	PICTURE_CHANGED
@waits:	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(750)
	bne @still_lies
	BITS_OFF BIT_TALK_EVENT		; she is up, and nobody can speak to her any more
	stz e_frame
	PICTURE_CHANGED
	bra @on
@still_lies:
	cmp #TIME(1000) + 1
	bcs @joins
@on:	CURLY_CLOCK
@end:	NEXT_OBJECT
@comes:	lda p_x
	sta e_x
	lda p_x + 2
	sta e_x + 2
	lda p_y
	sta e_y
	lda p_y + 2
	sta e_y + 2
@joins:	lda #100
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	NEW_PLAIN			; they go to her by themselves
	stz new_x
	stz new_x + 2
	stz new_y
	stz new_y + 2
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_CURLYS_BUBBLE
	lda #563			; Quote has her machine gun, and she has his Polar Star
	FLAG_ASK_A
	bcs @star
	MAKE TYPE_CURLYS_MACHINE_GUN
	bra @made
@star:	MAKE TYPE_CURLYS_POLAR_STAR
@made:	lda curly_time			; MAKE has changed Y, and the time runs down in this step, too
	tay
	jmp curly_waits
