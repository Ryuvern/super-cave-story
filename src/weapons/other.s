; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The first step of every shot, and the shots that are rare. One copy: D is the shot itself here, wherever it lies in its page, so each
; access to a field costs a cycle more in three of four places. The acts of quarter 0 can be used with it.
;
; As in act.s: SA-1, A and X 16 bits, DB = 0, the window shows SHOT_BLOCK, A, X, Y and w_* are free, and NEXT_SHOT ends each step of a shot. What the
; acts call ("what the acts call" below) is different: there Y is the shot, and D stays what it was.
QUARTER	= 0
OWN_CLOCK = 1
.include "shot.inc"
.include "pictures.inc"
.segment "ENGINE"
.include "acts.inc"
.import act_both_0, act_gun_2_0, act_gun_3_0, act_missile_x_0, act_missile_y_0
.import act_stay_0
.import act_bubble_1_0, act_bubble_2_0, act_bubble_3_0

.macro NEGATE
	eor #$FFFF
	inc a
.endmacro
; A = random(low, high) of the original
.macro RANDOM low, high
	ldx #.loword(low)
	ldy #.loword(high)
	jsr random_between
.endmacro
; A distance for a 50th of a second -> for a frame: what a shot leaves has no clock of its own
.macro PER_STEP
	.if STEPS <> 50
	jsr per_step
	.endif
.endmacro
; Y = this shot; A stays
.macro Y_IS_D
	pha
	tdc
	tay
	pla
.endmacro
; From the next step on it does `act`
.macro BECOMES act
	tdc
	tay
	lda #8 * act
	jsr shot_set_act
.endmacro
; where (4 bytes) + A pixels, for a signed number A. Changes X
.macro ADD_PIXELS where
	.local @down, @done
	xba
	and #$FF00
	asl a				; the sign goes to C
	tax
	bcs @down
	clc
	adc where
	sta where
	bcc @done
	inc where + 2
	bra @done
@down:	clc
	adc where
	sta where
	bcs @done
	dec where + 2
@done:
.endmacro
; x and y after a move, for shots of any size
.macro CELLS
	.local @same, @changed
	lda <s_x + 1
	eor <s_cell_x
	and #$FFC0
	bne @changed
	lda <s_y + 1
	eor <s_cell_y
	and #$FFC0
	beq @same
@changed:
	SHOT_Y
	jsr unmark
	jsr marks_all
@same:
.endmacro
; Its walls have to be tested before the next step, whatever it counts. D = the shot. Changes A, X
.macro NEEDS_WALLS
	jsr need
.endmacro
need:	ldx <s_word
	lda a:shots_need,x
	ora <s_bit
	sta a:shots_need,x
	rts

.if STEPS <> 50
.export per_step
per_step:				; A * 5 / 6, for signed numbers
	sta FACTOR_1
	lda #27307			; 32768 * 5 / 6
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	asl a
	lda PRODUCT + 2
	rol a
	rts
.endif

CLOUD_200	= SPEED($200)

first_row	= WL + $F0
first_jump	= WL + $F2

; ---------------------------------------------------------------- the first step
; shot_first: what all types have in common: the end of its life, its picture, its walls. Then first_* for its type (SD_FIRST), with X = the row
; of its type in shot_data: its speed, its picture for the direction and its act for the next step. Some go straight on to that act: it moves them in
; this step already
shot_first:
	lda <s_type
	xba
	lsr a
	lsr a
	lsr a
	sta first_row
	tax
	lda f:shot_data + SD_LIFE,x
	clc
	adc a:shot_clock
	sta <s_end
	lda #$7FFF
	sta <s_wait
	lda f:shot_data + SD_PICTURE,x
	sta <s_picture
	NEEDS_WALLS
	ldx first_row
	lda f:shot_data + SD_FIRST,x
	tay
	lda a:firsts,y
	sta first_jump
	jmp (first_jump)		; with X = row of its type

; launch: its speed along its direction. In: X = row of its type. Changes A, Y. Keeps X
launch:	lda f:shot_data + SD_SPEED,x
	tay
	lda <s_dir
	lsr a
	bne @upright
	tya
	bcc :+
	NEGATE
:	sta <s_xspeed
	rts
@upright:
	tya
	bcs :+
	NEGATE
:	sta <s_yspeed
	rts

; narrow: Polar Star and Spur: levels 1 and 2 are low across their way: 2 and 4 pixels. Changes A, Y
narrow:	lda <s_type
	cmp #37
	bcc :+
	sbc #37 - 4
:	ldy #2 * PIXEL
	cmp #4
	beq :+
	ldy #4 * PIXEL
	cmp #5
	bne @wide
:	lda <s_dir
	lsr a
	bne @upright
	sty <s_enemy_y
	rts
@upright:
	sty <s_enemy_x
@wide:	rts

; upright_picture: the second picture for a shot that flies up or down. Changes A
upright_picture:
	lda <s_dir
	lsr a
	beq :+
	inc <s_picture
:	rts

; Polar Star: from now on straight on in its direction
first_polar:
	jsr launch
	jsr narrow
	jsr upright_picture
	lda <s_dir
	asl a
	asl a
	asl a
	adc #8 * DO_STRAIGHT_R
	Y_IS_D
	jsr shot_set_act
	NEXT_SHOT

; The Spur: it does as much damage as it has hits left, and leaves the first piece of its trail at once
first_spur:
	jsr launch
	jsr narrow
	jsr upright_picture
	lda <s_hits
	sta <s_damage
	BECOMES DO_SPUR
	SHOT_Y
	jsr spur_trail
	NEXT_SHOT

; The Spur's trail (40 to 42) stands where it was made. One that has hit something before its first step does no damage any more
first_trail:
	lda <s_hits			; it may have hit something before this
	cmp #100
	beq :+
	stz <s_damage
:
	lda <s_dir			; its three pictures upright stand behind the others
	lsr a
	beq :+
	lda <s_picture
	clc
	adc #3
	sta <s_picture
:	lda #3
	sta <s_count
	.if STEPS <> 50
	lda <s_picture			; the Spur is drawn behind the place that it has reached, up to 7 pixels: its trail may not be seen in front of it
	sta <s_mark
	stz <s_picture
	BECOMES DO_OTHER
	.else
	BECOMES DO_STAY
	.endif
	NEXT_SHOT
.if STEPS <> 50
; The second step of the trail: now it is seen
trail_shows:
	lda <s_mark
	sta <s_picture
	lda <s_hits
	cmp #100
	beq :+
	stz <s_damage
:	BECOMES DO_STAY
	jmp act_stay_0
.endif

first_gun:	; it is not seen before it moves
	jsr launch
	RANDOM -170, 170
	ldx <s_xspeed
	beq @upright
	sta <s_yspeed
	bra @set
@upright:
	sta <s_xspeed
@set:	stz <s_picture
	BECOMES DO_OTHER
	NEXT_SHOT

; The second step of the Machine Gun's shots: their picture, and their act by level. This step is already made by that act
gun_moves:
	lda <s_type
	xba
	lsr a
	lsr a
	lsr a
	tax
	lda f:shot_data + SD_PICTURE,x
	clc
	adc <s_dir
	sta <s_picture
	lda <s_type
	sec
	sbc #10
	pha
	asl a
	asl a
	asl a
	.assert DO_GUN_2 = DO_BOTH + 1 && DO_GUN_3 = DO_BOTH + 2, error
	clc
	adc #8 * DO_BOTH
	Y_IS_D
	jsr shot_set_act
	pla
	beq @first
	dec a
	beq @second
	jmp act_gun_3_0
@first:	jmp act_both_0
@second:
	jmp act_gun_2_0

; Snake, level 1: it begins with one of the last three of its direction's four pictures, by chance
first_snake:
	jsr launch
	lda <s_dir			; four pictures for each direction
	asl a
	asl a
	adc <s_picture
	sta <s_picture
	RANDOM 0, 2
	inc a
	sta <s_frame
	clc
	adc <s_picture
	sta <s_picture
	BECOMES DO_SNAKE
	NEXT_SHOT

; Levels 2 and 3: it swings across its way, the first one to one side and the next one to the other (snake_turn), and leaves trails
first_snake_2:
	jsr launch
	RANDOM 0, 2
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta <s_frame
	clc
	adc <s_picture
	sta <s_picture
	inc a:snake_turn
	ldx #V_400
	lda a:snake_turn
	lsr a
	bcs :+
	ldx #.loword(-V_400)
:	lda #1				; it turns before its next step
	sta <s_count
	stz <s_timer
	lda <s_type
	cmp #3
	bne :+
	sta <s_timer
:	lda <s_dir
	lsr a
	bne @upright
	stx <s_yspeed
	BECOMES DO_SNAKE_X
	bra snake_trail
@upright:
	stx <s_xspeed
	BECOMES DO_SNAKE_Y
; snake_trail: a trail where it is, by s_frame and s_timer; none when that is negative. Then the next shot
snake_trail:
	HERE
	lda <s_timer
	bmi :+
	clc
	adc <s_frame
	tax
	lda #EFFECT_TRAIL_S
	jsr trail_new
:	NEXT_SHOT

; Thrown up or down it takes his speed along
first_fire:
	lda <s_touch
	beq @free
	; Somebody else made it, next to a wall
	stz <s_touch
	tay
	and #WALL_UP | WALL_DOWN
	cmp #WALL_UP | WALL_DOWN
	beq @stuck
	tya
	and #WALL_LEFT | WALL_RIGHT
	beq @free
	cmp #WALL_LEFT | WALL_RIGHT
	beq @stuck
	ldy <s_dir
	cpy #DIR_UP
	bcs @free
	cmp #WALL_LEFT
	bne @turns_left
	stz <s_dir			; DIR_RIGHT
	bra @free
@turns_left:
	ldy #DIR_LEFT
	sty <s_dir
	bra @free
@stuck:	SHOT_Y
	lda #SOUND_WALL
	jsr shot_stops
	NEXT_SHOT
@free:
	lda f:shot_data + SD_PICTURE,x
	sta <s_power			; first picture, right
	ldy #3
	lda <s_type
	sec
	sbc #8
	bpl @not_level_1
	iny
	bra @trail_known
@not_level_1:
	beq @trail_known
	tya				; 3: the trail of level 3
@trail_known:
	sta <s_timer			; $FFFF, 0 or 3
	sty <s_count			; how many pictures
	lda <s_dir
	lsr a
	bne @thrown
	lda #V_400
	bcc :+
	lda #.loword(-V_400)
:	sta <s_xspeed
	bra @side
@thrown:
	php
	lda p_xspeed
	.if STEPS <> 50
	sta FACTOR_1			; his way in a frame -> in a step of the shot: a fifth more
	ldx #13107
	stx FACTOR_2
	clc
	adc #0				; time for the product, and its rounding
	adc PRODUCT + 2
	.endif
	ldx #DIR_RIGHT
	cmp #$8000
	bcc :+
	inx
:	stx <s_dir
	plp
	bcs @down
	ldx p_dir
	cpx #DIR_LEFT
	beq @to_left
	clc
	adc #V_80
	bra @x_set
@to_left:
	sec
	sbc #V_80
@x_set:	sta <s_xspeed
	lda #.loword(-V_5FF)
	bra @y
@down:	sta <s_xspeed
	lda #V_5FF
@y:	sta <s_yspeed
@side:
	lda <s_dir
	beq :+
	lda <s_power
	clc
	adc <s_count
	sta <s_power
:	lda #1
	sta <s_frame
	clc
	adc <s_power
	sta <s_picture
	BECOMES DO_FIRE
	jmp snake_trail

; Missiles start with an act of their own at once. Y = the pull of level 3, w_2 = which of its three
first_missile:
	lda #V_A00
	ldy #0
	bra missile
; The Super Missiles: along their way their box is 8 pixels to each side; their top speed is twice that of the others,
; and they have rows of their own in missile_powers
first_super:
	lda <s_dir
	lsr a
	bne @upright
	lda #8 * PIXEL
	sta <s_enemy_x
	sta <s_block_x
	bra @box_set
@upright:
	lda #8 * PIXEL
	sta <s_enemy_y
	sta <s_block_y
@box_set:
	lda #V_1400
	ldy #8
missile:
	sta <s_frame
	sty first_row
	lda missile_powers,y		; level 1 and 2
	sta <s_power
	stz <s_timer
	lda #3
	sta <s_count
	lda <s_hits			; somebody else's, and it has hit something already
	cmp #10
	beq :+
	lda #$8000
	tsb <s_touch
:	lda <s_type
	cmp #15
	beq @third
	cmp #30
	bne @go
@third:	; Level 3: three missiles of different speed that swing around their line
	ldy first_row
	lda missile_powers + 6,y
	sta <s_timer
	lda <s_dir
	lsr a
	bne @upright
	ldx #s_y
	jsr swing_line
	lda p_y
	cmp <s_y
	lda p_y + 2
	sbc <s_y + 2
	jsr swing
	sta <s_yspeed
	RANDOM -512, 512
	sta <s_xspeed
	bra @turn
@upright:
	ldx #s_x
	jsr swing_line
	lda p_x
	cmp <s_x
	lda p_x + 2
	sbc <s_x + 2
	jsr swing
	sta <s_xspeed
	RANDOM -512, 512
	sta <s_yspeed
@turn:	; the first of three has the full power
	ldy first_row
	beq @normal
	ldx #super_turn - missile_turn
	bra @next_turn
@normal:
	ldx #0
@next_turn:
	lda a:missile_turn,x
	inc a
	cmp #3
	bcc :+
	lda #0				; the original counts on and divides by 3
:	sta a:missile_turn,x
	asl a
	adc first_row
	tay
	lda missile_powers,y
	sta <s_power
@go:	lda <s_type
	xba
	lsr a
	lsr a
	lsr a
	tax
	lda f:shot_data + SD_PICTURE,x
	clc
	adc <s_dir
	sta <s_picture
	lda <s_dir
	lsr a
	bne :+
	BECOMES DO_MISSILE_X
	jmp act_missile_x_0
:	BECOMES DO_MISSILE_Y
	jmp act_missile_y_0
; swing_line: the line is where it is now: bits 8 to 23 in s_mark, the low byte behind the pull in s_timer. X = s_x or s_y. Changes A
swing_line:
	lda <1,x
	sta <s_mark
	lda <0,x
	xba
	and #$FF00
	ora <s_timer
	sta <s_timer
	rts
; swing: A = the speed across its way with which it begins. In: N of (player - shot). It starts away from him, whichever side it is on. Changes A
swing:	bmi :+
	lda #.loword(-V_100)
	rts
:	lda #V_100
	rts

; Nemesis: level 1 and Curly's (34, 43) have an act of their own, as they leave smoke
first_nemesis:
	jsr launch
	lda <s_dir			; two pictures for each direction, the second one comes first
	asl a
	adc <s_picture
	inc a
	sta <s_picture
	lda #1
	sta <s_frame
	sta <s_count
	lda <s_type
	cmp #34
	beq :+
	cmp #43
	beq :+
	BECOMES DO_NEMESIS
	NEXT_SHOT
:	BECOMES DO_NEMESIS_1
	NEXT_SHOT

; Bubbler, level 1: a drop that gets slower and slower. It nearly stands when its life of 40 steps is over
first_bubble_1:
	jsr launch
	ldx #A_2A
	jsr brake
	BECOMES DO_BUBBLE_1
	jmp act_bubble_1_0
; Level 2: it drifts across its way by chance and gets slower less quickly
first_bubble_2:
	lda <s_dir			; made next to a wall: no random number for it
	asl a
	tay
	lda a:bubble_walls,y
	and <s_touch
	beq @free
	jmp act_bubble_2_0
@free:	jsr launch
	RANDOM -256, 256
	ldx <s_xspeed
	beq @upright
	sta <s_yspeed
	bra @set
@upright:
	sta <s_xspeed
@set:	ldx #A_10
	jsr brake
	BECOMES DO_BUBBLE_2
	jmp act_bubble_2_0
; brake: X = how much slower the drops get in each step, against their direction: s_power. And s_timer = 4 steps for their first picture. Changes A
brake:	lda <s_dir			; right 0 -, left 1 +, up 2 +, down 3 -
	inc a
	lsr a
	lsr a				; C = 1 for left and up
	txa
	bcs :+
	NEGATE
:	sta <s_power
	lda #4
	sta <s_timer
	rts

; Level 3: a drop that flies on where he shoots, and by chance to one side. When the button is up it becomes a thorn at once (act_bubble_3)
first_bubble_3:
	lda #4
	sta <s_timer
	BECOMES DO_BUBBLE_3
	.if STEPS <> 50
	lda a:gun_made
	dec a
	cmp a:shot_clock
	beq :+				; fired before the look at the button (fire.s, ahead)
	.endif
	lda FIRE_HELD
	bit #BUTTON_FIRE
	beq @go
:
	lda <s_dir
	cmp #DIR_LEFT
	beq @left
	bcc @right
	cmp #DIR_UP
	beq @up
	RANDOM 128, 256
	sta <s_yspeed
	jsr @across
	sta <s_xspeed
	bra @go
@up:	RANDOM -1024, -512
	sta <s_yspeed
	jsr @across
	sta <s_xspeed
	bra @go
@left:	RANDOM -1024, -512
	bra :+
@right:	RANDOM 512, 1024
:	sta <s_xspeed
	jsr @across
	sta <s_yspeed
@go:	jmp act_bubble_3_0
@across:
	RANDOM -4, 4
	xba				; * 512 / 2
	and #$FF00
	rts

; ---------------------------------------------------------------- what the acts call. Y = the shot
; Those that end it leave its record as it was, but take it out of the list (shot_unlink): its own link is still good for the walk.
; shot_ends: it ends in the open: a little ring. Keeps Y, D. Changes A, X, w_1, w_2, new_x, new_y
shot_ends:
	jsr place_of_y
	lda #EFFECT_END
	ldx #0
	jsr effect_new
	jmp shot_unlink
; shot_stops, shot_stops_quiet: it ends at something: smoke, with sound A or quietly. Keep Y, D. Change what shot_ends does
shot_stops:
	phy
	jsr sound_new
	ply
shot_stops_quiet:
	jsr place_of_y
	lda #EFFECT_STOP
	ldx #0
	jsr effect_new
	jmp shot_unlink
; bubble_last: a drop bursts where its last step has brought it. Keeps Y, D
bubble_last:
	phd
	tya
	tcd
	lda <s_dir
	lsr a
	bne @upright
	lda <s_xspeed
	clc
	adc <s_power
	sta <s_xspeed
	bra @moves
@upright:
	lda <s_yspeed
	clc
	adc <s_power
	sta <s_yspeed
@moves:	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	pld
	jsr place_of_y
	lda #EFFECT_POP
	ldx #0
	jsr effect_new
	jmp shot_unlink
; place_of_y: new_x, new_y = where shot Y is. Changes A
place_of_y:
	lda a:sh_x,y
	sta new_x
	lda a:sh_x + 2,y
	sta new_x + 2
	lda a:sh_y,y
	sta new_y
	lda a:sh_y + 2,y
	sta new_y + 2
	rts

; bubble_thorn: a drop of level 3 becomes a thorn that flies where he looks. Changes Y. Keeps D
bubble_thorn:
	phy
	jsr place_of_y
	lda #EFFECT_STOP
	ldx #0
	jsr effect_new
	lda #SOUND_THORN
	jsr sound_new
	ply
	jsr shot_unlink			; first: the thorn may take its place
	ldx #DIR_UP
	lda p_up
	bne :+
	inx				; DIR_DOWN
	lda p_down
	bne :+
	ldx p_dir
:	lda #22
	jmp shot_new

; bubble_bounces: A = the walls that a drop of level 3 touches: it flies away from them. Changes A, X, Y
bubble_bounces:
	tyx				; keeps the shot in X
	tay
	lda a:sh_xspeed,x
	bpl @right
	tya
	bit #WALL_LEFT
	beq @y
	lda #V_400
	sta a:sh_xspeed,x
	; now it flies right: the original asks for that wall as well
@again:	tya
	bit #WALL_RIGHT
	beq @y
	lda #.loword(-V_400)
	sta a:sh_xspeed,x
	bra @y
@right:	bne @again
@y:	lda a:sh_yspeed,x
	bpl @down
	tya
	bit #WALL_UP
	beq @done
	lda #V_400
	sta a:sh_yspeed,x
@more:	tya
	bit #WALL_DOWN
	beq @done
	lda #.loword(-V_400)
	sta a:sh_yspeed,x
	rts
@down:	bne @more
@done:	rts

; missile_smoke: smoke behind a missile: 8 pixels back, moving on that way. Keeps Y, D
missile_smoke:
	jsr place_of_y
	lda a:sh_dir,y
; smoke_behind: the same with A = direction of flight, new_x, new_y = the missile
smoke_behind:
	asl a
	tax
	jmp (.loword(@ways),x)
@ways:	.word .loword(@right), .loword(@left), .loword(@up), .loword(@down)
@right:	ldx #0
	lda new_x
	sec
	sbc #8 * PIXEL
	sta new_x
	bcs @make
	dec new_x + 2
	bra @make
@left:	ldx #2
	lda new_x
	clc
	adc #8 * PIXEL
	sta new_x
	bcc @make
	inc new_x + 2
	bra @make
@up:	ldx #3
	lda new_y
	clc
	adc #8 * PIXEL
	sta new_y
	bcc @make
	inc new_y + 2
	bra @make
@down:	ldx #1
	lda new_y
	sec
	sbc #8 * PIXEL
	sta new_y
	bcs @make
	dec new_y + 2
@make:	lda #EFFECT_SMOKE
	jmp effect_new

; missile_bursts: a missile has hit something: an explosion of its level in its place. The original's missile then still moves once more, unseen, and
; every third time it leaves smoke there
missile_bursts:
	phy
	jsr place_of_y
	lda a:sh_type,y
	clc
	adc #3
	ldx #DIR_LEFT
	jsr shot_of_shot
	ply
	jsr shot_unlink
	lda a:sh_count,y
	dec a
	beq @smokes
	jmp @no
@smokes:
	; Where it would be now
	phd
	tya
	tcd
	lda <s_dir
	lsr a
	bne @upright
	lda <s_xspeed
	bcs @to_left
	adc <s_power
	bra @speed_x
@to_left:
	sbc <s_power
@speed_x:
	jsr swing_top
	sta <s_xspeed
	lda <s_timer
	bne @swings
	jmp @move
@swings:
	SWING s_y, s_yspeed
	jmp @move
@upright:
	lda <s_yspeed
	bcc @upwards
	clc
	adc <s_power
	bra @speed_y
@upwards:
	sec
	sbc <s_power
@speed_y:
	jsr swing_top
	sta <s_yspeed
	lda <s_timer
	beq @move
	SWING s_x, s_xspeed
@move:	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	HERE
	lda <s_dir
	pld
	jmp smoke_behind
@no:	rts
	SWING_TOP

; nemesis_smoke: smoke that the Nemesis of level 1 leaves: a cloud that flies along, 1 pixel in a step. Keeps Y, D
nemesis_smoke:
	phy
	jsr place_of_y
	stz new_parent
	lda #DIR_RIGHT
	sta new_dir
	lda a:sh_dir,y
	pha
	RANDOM -512, 512
	PER_STEP
	tay
	pla
	asl a
	tax
	jmp (.loword(@ways),x)
@ways:	.word .loword(@right), .loword(@left), .loword(@up), .loword(@down)
@right:	lda #CLOUD_200
	bra :+
@left:	lda #.loword(-CLOUD_200)
:	sta new_xspeed
	sty new_yspeed
	bra @make
@up:	lda #.loword(-CLOUD_200)
	bra :+
@down:	lda #CLOUD_200
:	sta new_yspeed
	sty new_xspeed
@make:	ldy #FIRST_FREE_PLACE
	lda #TYPE_CLOUD
	jsr create_object
	ply
	rts

; spur_trail: the Spur leaves a shot that stands still, where it is now: its type + 3. Changes Y. Keeps D
spur_trail:
	jsr place_of_y
	ldx a:sh_dir,y
	lda a:sh_type,y
	clc
	adc #3
; shot_of_shot: shot_new for a shot that comes from shot Y: A = type, X = direction. In the original both have made the same steps for ever after, so
; at 60 steps it gets the clock of the one that makes it: when that is a step ahead of the clock of 50, so is this one, and shot_unlink knows it.
; Out: Y = the new one
shot_of_shot:
	.if STEPS <> 50
	pha
	lda a:sh_bits,y
	and #SHOT_CLOCKS
	ldy a:shots_born
	sta a:shots_born
	pla
	phy
	jsr shot_new
	pla
	sta a:shots_born
	rts
	.else
	jmp shot_new
	.endif

; stay_due: s_wait of the Spur's trail is over: after 20 steps its other two pictures, then it is gone. Or its walls have to be tested. Keeps Y, D
stay_due:
	lda a:shot_clock
	cmp a:sh_end,y
	beq :+
	phd
	tya
	tcd
	NEEDS_WALLS
	pld
	rts
:	lda a:sh_count,y
	dec a
	sta a:sh_count,y
	bne :+
	jmp shot_unlink
:	lda a:sh_picture,y
	inc a
	sta a:sh_picture,y
	lda a:sh_end,y
	inc a
	sta a:sh_end,y
	lda #1
	sta a:sh_wait,y
	rts

; ---------------------------------------------------------------- the rare ones
; Each has one routine for all its steps, by its type. In blast, thorn, slash and blade_3 s_power = 0 says that this is the first one, in blade s_count = 0
first_other:
	stz <s_power
	BECOMES DO_OTHER
; shot_other: the act of all these types: on to the routine of its type. D = the shot
shot_other:
	lda <s_type
	asl a
	tax
	jmp (.loword(others),x)
others:
	.word .loword(nothing)
	.repeat 45, N
	.if N + 1 >= 10 && N + 1 <= 12
	.word .loword(gun_moves)
	.elseif (N + 1 >= 16 && N + 1 <= 18) || (N + 1 >= 31 && N + 1 <= 33)
	.word .loword(blast)
	.elseif N + 1 = 22
	.word .loword(thorn)
	.elseif N + 1 = 23
	.word .loword(slash)
	.elseif N + 1 = 24
	.word .loword(spike)
	.elseif N + 1 = 25 || N + 1 = 26
	.word .loword(blade)
	.elseif N + 1 = 27
	.word .loword(blade_3)
	.elseif N + 1 = 44
	.word .loword(everything)
	.elseif STEPS <> 50 && N + 1 >= 40 && N + 1 <= 42
	.word .loword(trail_shows)
	.else
	.word .loword(nothing)
	.endif
	.endrepeat

; Lives until its time is over, without a word
nothing:
	lda a:shot_clock
	cmp <s_end
	beq vanish
	NEXT_SHOT
; vanish: it is gone without a picture. Then the next shot
vanish:	SHOT_Y
	jsr shot_unlink
	NEXT_SHOT

; Type 44: it hits all that can be hit within 1600 pixels, with a damage of 10,000
everything:
	lda a:shot_clock
	cmp <s_end
	beq vanish
	lda #10000
	sta <s_damage
	lda #$FFFF
	sta <s_enemy_x
	sta <s_enemy_y
	NEXT_SHOT

; What a missile leaves: smoke, wider with each level
blast:	lda <s_power
	bne @goes
	inc <s_power
	jsr blast_level
	sta w_1
	txa
	clc
	adc w_1
	tax
	lda a:blast_steps,x
	sta <s_timer
	lda #SOUND_BLAST
	jsr sound_new
@goes:	UNLESS_TICK @done
	lda <s_timer
	jsr thirds
	bne @no_smoke
	jsr blast_level
	tax
	lda a:blast_reach,x
	sta <s_mark
	jsr @away
	pha
	jsr @away
	pha
	HERE
	pla
	ADD_PIXELS new_x
	pla
	ADD_PIXELS new_y
	lda <s_enemy_x
	xba
	and #$00FF
	lsr a
	ldx #2
	jsr smoke_up
@no_smoke:
	dec <s_timer
	bmi vanish_2
@done:	NEXT_SHOT
@away:	lda <s_mark
	tay
	NEGATE
	tax
	jmp random_between
vanish_2:
	jmp vanish
; blast_level: A = 2 * (level - 1), X = 0 for missiles, 6 for super missiles
blast_level:
	lda <s_type
	ldx #0
	cmp #31
	bcc :+
	ldx #6
	sbc #31 - 16
:	sec
	sbc #16
	asl a
	rts
; thirds: Z = 1 when A can be divided by 3. A up to 15. Changes A, X
thirds:	tax
	lda a:third,x
	and #$00FF
	rts

; A thorn of the Bubbler
thorn:	lda <s_power
	bne @goes
	inc <s_power
	RANDOM 10, 16
	xba				; * 512 / 2
	and #$FF00
	tax
	lda <s_dir
	inc a
	lsr a
	lsr a				; C = 1 for left and up
	txa
	bcc :+
	NEGATE
:	tax
	lda <s_dir
	lsr a
	bne :+
	stx <s_xspeed
	bra @picture
:	stx <s_yspeed
	bra @picture
@goes:	WAIT
	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	CELLS
@picture:
	UNLESS_TICK @done
	lda <s_timer			; two steps for each of its two pictures
	inc a
	sta <s_timer
	lsr a
	and #1
	pha
	lda <s_dir
	asl a
	adc 1,s
	ply
	clc
	adc #PICTURE_THORN
	sta <s_picture
@done:	NEXT_SHOT

; due: for WAIT, as in act.s: C = 1 when its life is over and it is gone
due:
	lda a:shot_clock
	cmp <s_end
	beq :+
	NEEDS_WALLS
	clc
	rts
:	SHOT_Y
	jsr shot_ends
	sec
	rts

; A cut of the Blade of level 3. It flies back over the place where it was made
slash:	lda <s_power
	bne @goes
	inc <s_power
	lda <s_y
	sec
	sbc #12 * PIXEL
	sta <s_y
	bcs :+
	dec <s_y + 2
:	lda <s_dir
	cmp #DIR_LEFT
	bne :+
	lda <s_x
	clc
	adc #16 * PIXEL
	sta <s_x
	bcc @goes
	inc <s_x + 2
	bra @goes
:	lda <s_x
	sec
	sbc #16 * PIXEL
	sta <s_x
	bcs @goes
	dec <s_x + 2
@goes:	UNLESS_TICK @move
	lda <s_timer
	inc a
	sta <s_timer
	cmp #3
	bcc @move
	stz <s_timer
	inc <s_frame
@move:	ldx #V_400
	lda <s_dir
	cmp #DIR_LEFT
	bne :+
	ldx #.loword(-V_400)
:	stx <s_xspeed
	ldx #V_400
	stx <s_yspeed
	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	lda <s_frame
	cmp #5
	bcs @gone
	ldx #1
	cmp #1
	bne :+
	inx
:	stx <s_damage
	ldx <s_dir
	cpx #DIR_LEFT
	bne :+
	adc #4				; C is set
:	clc
	adc #PICTURE_SLASH
	sta <s_picture
	CELLS
	NEXT_SHOT
@gone:	jmp vanish

; A falling spike hurts objects for two steps
spike:	UNLESS_TICK @done
	lda <s_timer
	inc a
	sta <s_timer
	cmp #3
	bcc @done
	jmp vanish
@done:	NEXT_SHOT

; ---- The Blade, levels 1 and 2: s_count = its age, s_power = steps to the next sound, s_timer = to the next picture
blade:	lda <s_count
	bne @flies
	; first step
	lda <s_type
	xba
	lsr a
	lsr a
	lsr a
	tax
	jsr launch
	lda #1
	sta <s_count
	sta <s_timer
	jsr @sound
	jsr blade_picture
	NEXT_SHOT
@flies:	WAIT
	UNLESS_TICK @move
	lda <s_count
	inc a
	sta <s_count
	cmp #3
	bne :+
	jsr walls_now
:	dec <s_power
	bne :+
	jsr @sound
:	lda <s_timer
	inc a
	sta <s_timer
	cmp #2
	bcc @move
	stz <s_timer
	inc <s_frame
	jsr blade_picture
@move:	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	CELLS
	NEXT_SHOT
@sound:	ldx #5
	lda <s_type
	cmp #25
	beq :+
	ldx #7
:	stx <s_power
	cmp #25
	beq :+
	lda #SOUND_BLADE
	jmp sound_new
:	lda #SOUND_FIREBALL
	jmp sound_new
; walls_now: from now on walls end it. Changes A, X
walls_now:
	lda #SHOT_NO_WALLS
	trb <s_bits
	NEEDS_WALLS
	rts
; blade_picture: its picture by s_frame: four, and four more to the left. Changes A, X, Y
blade_picture:
	lda <s_dir
	cmp #DIR_LEFT
	bne @to_right
	lda #4
	bra @side_known
@to_right:
	lda #0
@side_known:
	pha
	lda <s_frame
	and #3
	sta <s_frame
	clc
	adc 1,s
	ply
	pha
	lda <s_type
	xba
	lsr a
	lsr a
	lsr a
	tax
	pla
	clc
	adc f:shot_data + SD_PICTURE,x
	sta <s_picture
	rts

; ---- The Blade of level 3: s_count = age, s_timer, s_power = state: 1 flies, 2 cuts around itself
blade_3:
	lda <s_power
	bne @later
	inc <s_power
	jmp @flies
@later:	WAIT				; only the walls: its age is counted in s_count
	lda <s_power
	cmp #2
	bcs @cuts
	jmp @flies
@cuts:
	UNLESS_TICK @shown
	stz <s_xspeed
	stz <s_yspeed
	inc <s_timer
	RANDOM -1, 1
	cmp #0
	beq @one_cut
	jmp @quiet
@one_cut:
	lda #SOUND_BLADE
	jsr sound_new
	RANDOM 0, 1
	pha
	RANDOM -64, 64			; the original's compiler takes y first
	pha
	RANDOM -64, 64
	pha
	HERE
	pla
	ADD_PIXELS new_x
	pla
	ADD_PIXELS new_y
	pla
	ldx #DIR_LEFT
	lsr a
	bcs :+
	ldx #DIR_RIGHT
:	SHOT_Y
	lda #23
	jsr shot_of_shot
@quiet:	lda <s_timer
	cmp #51
	bcs @over
	jmp @shown
@over:	jmp vanish
@flies:	jsr blade_speed
	UNLESS_TICK @move
	lda <s_hits
	cmp #100
	beq @whole
	inc <s_power
	lda #1
	sta <s_frame
	stz <s_timer
	lda #$FFFF			; it hurts nobody itself any more
	sta <s_damage
@whole:	lda <s_timer
	inc a
	sta <s_timer
	and #3
	cmp #1
	bne @no_cut
	lda #SOUND_BLADE
	jsr sound_new
	inc <s_count
	HERE
	ldx #DIR_LEFT
	lda <s_count
	lsr a
	bcs @cut
	ldx #DIR_RIGHT
@cut:	SHOT_Y
	lda #23
	jsr shot_of_shot
@no_cut:
	lda <s_count
	inc a
	sta <s_count
	cmp #5
	bne :+
	jsr walls_now
:	lda <s_count
	cmp #31				; its lifetime + 1
	bcc @move
	SHOT_Y
	jsr shot_ends
	NEXT_SHOT
@move:	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	CELLS
@shown:	; It blinks
	lda <s_timer
	lsr a
	lda #0
	bcs :+
	lda <s_dir
	asl a
	adc <s_frame
	adc #PICTURE_BLADE_3
:	sta <s_picture
	NEXT_SHOT
; blade_speed: 4 pixels in a step, along its direction
blade_speed:
	lda <s_dir
	lsr a
	bne :+
	lda #V_800
	bcc @x
	lda #.loword(-V_800)
@x:	sta <s_xspeed
	rts
:	lda #V_800
	bcs @y
	lda #.loword(-V_800)
@y:	sta <s_yspeed
	rts

.segment "NEAR_DATA"
; By SD_FIRST, in the order of make_tables.py
firsts:	.word .loword(first_other), .loword(first_polar), .loword(first_gun), .loword(first_snake), .loword(first_snake_2), .loword(first_fire)
	.word .loword(first_missile), .loword(first_super), .loword(first_nemesis), .loword(first_spur), .loword(first_trail)
	.word .loword(first_bubble_1), .loword(first_bubble_2), .loword(first_bubble_3)
; For each direction the walls and slopes that end a missile, and those that end a drop of the Bubbler
missile_walls:	.word $04 | $40 | $10, $01 | $80 | $20, $02, $08
bubble_walls:	.word $04, $01, $02, $08
missile_powers:	; missiles: 128, 64, 51 by turns, the pull to the line; super missiles
	.word A_80, A_40, A_33, A_20
	.word A_200, A_100, A_AA, A_40
; By level, missiles and then super missiles: so many steps of smoke; and so far from the middle it comes, in pixels, by level only
blast_steps:	.word 10, 15, 5, 10, 14, 6
blast_reach:	.word 16, 32, 40
third:	.byte 0, 1, 1, 0, 1, 1, 0, 1, 1, 0, 1, 1, 0, 1, 1, 0
