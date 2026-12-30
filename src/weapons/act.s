; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the shots do in every step (0x408FC0), assembled four times: QUARTER = 0, 64, 128, 192. One shot hands over to the next: D is
; its page, s_link and s_go lead on. Only the first step of a shot and the rare ones are in other.s, once for all.
;
; An act begins with ACT and ends with NEXT_SHOT (acts.inc). SA-1, A and X 16 bits, DB = 0, the window shows SHOT_BLOCK. A, X, Y and the locals w_* are free
; for each act, and nothing in them goes from one shot to the next. D and the shot's fields s_* have to be right when NEXT_SHOT comes.
OWN_CLOCK = 1
.include "shot.inc"
.segment "ENGINE"
.include "acts.inc"

.if STEPS <> 50
stands_still:				; and lives a frame longer. src/sprites/small.inc draws it on its way
	inc <s_end
	NEXT_SHOT
.endif
; due: s_wait has come to 0 (WAIT). Either its life is over, or its walls have to be tested again
; Out:     C = 1: it is gone, with a ring in its place (shot_ends). C = 0: it lives, and shots_vs_map tests it before the next step.
; Changes: A, X, and when it is gone Y, w_1, w_2, new_x, new_y.
due:
	lda a:shot_clock
	cmp <s_end
	beq @ends
	ldx <s_word
	lda a:shots_need,x
	ora <s_bit
	sta a:shots_need,x
	clc
	rts
@ends:	SHOT_Y
	jsr shot_ends
	sec
	rts

; The shot has left its cell. A = how far it is from where that began, and not 0 to 63: 64 to 127 = in the next cell, -64 to -1 = in the one before.
; Then one column of the marks is taken back, one is new: about 95 cycles. Further away: all marks anew. reach: SD_REACH, but 1 for 0.
; Changes A, X; when it is far Y, w_1, w_2, too
.macro CELL_CHANGE name, cell, marks, reach
name:
	cmp #128
	bcc @next
	cmp #.loword(-64)
	bcc @far
	; One back
	lda <cell
	pha
	clc
	adc #reach * SLOT_SIZE
	and #MARK_CELLS
	ora <s_word
	tax
	lda <s_bit
	eor #$FFFF
	and a:marks,x
	sta a:marks,x
	txa
	sec
	sbc #(2 * reach + 1) * SLOT_SIZE
	and #MARK_CELLS
	ora <s_word
	tax
	lda a:marks,x
	ora <s_bit
	sta a:marks,x
	pla
	sec
	sbc #64
	sta <cell
	rts
@next:	; One on
	lda <cell
	pha
	sec
	sbc #reach * SLOT_SIZE
	and #MARK_CELLS
	ora <s_word
	tax
	lda <s_bit
	eor #$FFFF
	and a:marks,x
	sta a:marks,x
	txa
	clc
	adc #(2 * reach + 1) * SLOT_SIZE
	and #MARK_CELLS
	ora <s_word
	tax
	lda a:marks,x
	ora <s_bit
	sta a:marks,x
	pla
	clc
	adc #64
	sta <cell
	rts
@far:	SHOT_Y
	jsr unmark
	jmp marks_all
.endmacro
	CELL_CHANGE cell_x, s_cell_x, MARKS_X, 1
	CELL_CHANGE cell_y, s_cell_y, MARKS_Y, 1
; The Fireball of level 1 is 32 pixels high
	CELL_CHANGE cell_x_2, s_cell_x, MARKS_X, 2
	CELL_CHANGE cell_y_2, s_cell_y, MARKS_Y, 2
fire_x:	ldx <s_type
	cpx #7
	bne :+
	jmp cell_x_2
:	jmp cell_x
fire_y:	ldx <s_type
	cpx #7
	bne :+
	jmp cell_y_2
:	jmp cell_y

; ---- Straight on: Polar Star, Spur of level 1. 73 cycles
	ACT straight_r
	WAIT
	clc
	lda <s_x
	adc <s_xspeed
	sta <s_x
	bcc :+
	inc <s_x + 2
:	CELL_X
	NEXT_SHOT
	ACT straight_l
	WAIT
	clc
	lda <s_x
	adc <s_xspeed
	sta <s_x
	bcs :+
	dec <s_x + 2
:	CELL_X
	NEXT_SHOT
	ACT straight_u
	WAIT
	clc
	lda <s_y
	adc <s_yspeed
	sta <s_y
	bcs :+
	dec <s_y + 2
:	CELL_Y
	NEXT_SHOT
	ACT straight_d
	WAIT
	clc
	lda <s_y
	adc <s_yspeed
	sta <s_y
	bcc :+
	inc <s_y + 2
:	CELL_Y
	NEXT_SHOT

; ---- Machine Gun: it drifts a little
	ACT both
	WAIT
	BOTH
	NEXT_SHOT
; Levels 2 and 3: the same, and a trail in each step
	ACT gun_2
	WAIT
	BOTH
	UNLESS_TICK @still
	lda <s_dir
	lsr a
	tax				; 0 level, 1 upright
	lda #EFFECT_TRAIL_2
	jsr trail
@still:	NEXT_SHOT
	ACT gun_3
	WAIT
	BOTH
	UNLESS_TICK @still
	lda #EFFECT_TRAIL_3
	ldx <s_dir
	jsr trail
@still:	NEXT_SHOT

; A trail of kind A (EFFECT_TRAIL_*), direction X, where the shot is. Changes A, X
trail:	pha
	HERE
	pla
	jmp trail_new

; ---- Snake
	ACT snake
	WAIT
	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	CELL_X
	CELL_Y
	NEXT_FRAME 4
	NEXT_SHOT

; Levels 2 and 3: faster and faster along its way, and across it from one side to the other every 5 steps. s_count = steps until it turns
.macro SNAKE_2 along, across
	.local @back, @forth, @to_plus, @turned, @keep, @still
	WAIT
	lda <s_dir
	lsr a				; C = 0: right or up, 1: left or down (0 right, 1 left, 2 up, 3 down)
	.if .xmatch(along, s_yspeed)
	bcs @forth
	.else
	bcc @forth
	.endif
@back:	lda <along
	sec
	sbc #A_80
	bra :+
@forth:	lda <along
	clc
	adc #A_80
:	sta <along
	dec <s_count
	bne @keep
	lda #T_5
	sta <s_count
	lda <across
	bmi @to_plus
	lda #.loword(-V_400)
	bra @turned
@to_plus:
	lda #V_400
@turned:
	sta <across
@keep:	BOTH
	NEXT_FRAME 3
	UNLESS_TICK @still
	lda <s_frame
	clc
	adc <s_timer			; 0 for level 2, 3 for level 3
	tax
	lda #EFFECT_TRAIL_S
	jsr trail
@still:	NEXT_SHOT
.endmacro
	ACT snake_x
	SNAKE_2 s_xspeed, s_yspeed
	ACT snake_y
	SNAKE_2 s_yspeed, s_xspeed

; ---- Fireball: it bounces. s_count = how many pictures it has, s_power = its first one for the direction, s_timer = 0 or 3, the first trail;
; negative: it has none
	ACT fire
	WAIT
	lda <s_touch
	beq @free
	jmp @touched
@free:
	lda <s_yspeed
	clc
	adc #A_55
	bmi :+
	cmp #V_3FF + 1
	bcc :+
	lda #V_3FF
:	sta <s_yspeed
	MOVE_TO s_x, s_xspeed
	MOVE_TO s_y, s_yspeed
	CELL_X fire_x
	CELL_Y fire_y
@picture:
	UNLESS_TICK @done
	; 4 pictures for level 1, 3 for the others
	lda <s_frame
	inc a
	cmp <s_count
	bcc :+
	lda #0
:	sta <s_frame
	clc
	adc <s_power			; first picture for its direction
	sta <s_picture
	lda <s_timer
	bmi @done			; level 1
	clc
	adc <s_frame
	tax
	lda #EFFECT_TRAIL_S
	jsr trail
@done:	NEXT_SHOT
@touched:
	stz <s_touch
	; Between two walls that face each other it ends
	bit #WALL_UP
	beq @one_side
	bit #WALL_DOWN
	bne @stuck
@one_side:
	bit #WALL_LEFT
	beq @one_wall
	bit #WALL_RIGHT
	bne @stuck
@one_wall:
	; It turns at a wall. The pictures for left stand behind those for right
	bit #WALL_LEFT
	beq @right_wall
	ldx <s_dir
	cpx #DIR_LEFT
	bne @right_wall
	ldx #DIR_RIGHT
	stx <s_dir
	pha
	lda <s_power
	sec
	sbc <s_count
	sta <s_power
	pla
	bra @speeds				; the original asks in this order: left, then right
@right_wall:
	bit #WALL_RIGHT
	beq @speeds
	ldx <s_dir
	bne @speeds
	inc <s_dir
	pha
	lda <s_power
	clc
	adc <s_count
	sta <s_power
	pla
@speeds:
	bit #WALL_DOWN
	beq @side
	ldx #.loword(-V_400)
	stx <s_yspeed
	bra @sound
@side:	bit #WALL_LEFT
	beq :+
	ldx #V_400
	stx <s_xspeed
	bra @sound
:	bit #WALL_RIGHT
	beq @quiet
	ldx #.loword(-V_400)
	stx <s_xspeed
@sound:	lda #SOUND_FIREBALL
	jsr sound_new
@quiet:	jmp @free
@stuck:	SHOT_Y
	lda #SOUND_WALL
	jsr shot_stops
	NEXT_SHOT

	SWING_TOP
; ---- Missiles. s_power = how much faster in a step, s_frame = its top speed, s_timer = the pull to its line (level 3), s_mark = the line: see swing_line
.macro MISSILE along, across, side
	.local @flies, @back, @forth, @slow, @moved, @burst, @quiet
	WAIT
	lda <s_touch
	beq @flies
	stz <s_touch
	bmi @burst			; it has hit something
	pha
	lda <s_dir
	asl a
	tax
	pla
	and a:missile_walls,x
	beq @flies
@burst:	SHOT_Y
	jsr missile_bursts
	NEXT_SHOT
@flies:	lda <s_dir
	lsr a
	.if .xmatch(along, s_yspeed)
	bcs @forth
	.else
	bcc @forth
	.endif
@back:	lda <along
	sec
	sbc <s_power
	sta <along
	clc
	adc <s_frame
	bpl @moved
	lda #0
	sec
	sbc <s_frame
	bra @slow
@forth:	lda <along
	clc
	adc <s_power
	sta <along
	sec
	sbc <s_frame
	bmi @moved
	lda <s_frame
@slow:	sta <along
@moved:	lda <s_timer
	beq @straight
	SWING side, across
@straight:
	BOTH
	UNLESS_TICK @quiet
	dec <s_count
	bne @quiet
	lda #3
	sta <s_count
	SHOT_Y
	jsr missile_smoke
@quiet:	NEXT_SHOT
.endmacro
	ACT missile_x
	MISSILE s_xspeed, s_yspeed, s_y
	ACT missile_y
	MISSILE s_yspeed, s_xspeed, s_x

; ---- Nemesis
	ACT nemesis_1
	WAIT
	dec <s_count
	bne @moves
	lda #T_4
	sta <s_count
	SHOT_Y
	jsr nemesis_smoke
@moves:	bra nemesis
	ACT nemesis
	WAIT
nemesis:
	BOTH
	NEXT_FRAME 2
	NEXT_SHOT

; ---- Spur: it hurts with what is left of it, and leaves a trail of more shots
	ACT spur
	WAIT
	lda <s_hits
	sta <s_damage
	BOTH
	UNLESS_TICK @still
	SHOT_Y
	jsr spur_trail
@still:	NEXT_SHOT

; The trail stands still. 34 cycles
	ACT stay_hit
	stz <s_damage
	lda #8 * DO_STAY
	SHOT_Y_KEEP
	jsr shot_set_act
	ACT stay
	dec <s_wait
	beq :+
	NEXT_SHOT
:	SHOT_Y
	jsr stay_due
	NEXT_SHOT

; ---- Bubbler. Its drops get slower (s_power) and burst after a while
; walls = 1: it asks which wall it touches, and only the one that it flies towards ends it; 0: any does
.macro BUBBLE walls
	.local @gone, @free, @lives, @last, @upright, @moved, @keep
	lda <s_touch
	beq @free
	stz <s_touch
	.if walls
	pha
	lda <s_dir
	asl a
	tax
	pla
	and a:bubble_walls,x
	beq @free
	.endif
@gone:	SHOT_Y
	jsr shot_stops_quiet
	NEXT_SHOT
@free:	dec <s_wait
	bne :+
	lda a:shot_clock
	cmp <s_end
	bne @lives
	jmp @last
@lives:	jsr due
:	lda <s_dir
	lsr a
	bne @upright
	lda <s_xspeed
	clc
	adc <s_power
	sta <s_xspeed
	bra @moved
@upright:
	lda <s_yspeed
	clc
	adc <s_power
	sta <s_yspeed
@moved:	BOTH
	UNLESS_TICK @keep
	dec <s_timer			; four steps for each picture, the last one stays
	bne @keep
	lda #4
	sta <s_timer
	lda <s_frame
	cmp #3
	bcs @keep
	inc <s_frame
	inc <s_picture
@keep:	NEXT_SHOT
@last:	SHOT_Y
	jsr bubble_last
	NEXT_SHOT
.endmacro
	ACT bubble_1
	BUBBLE 0
	ACT bubble_2
	BUBBLE 1

; Level 3: the drops fly around him while he holds the button, then each becomes a thorn
	ACT bubble_3
	lda FIRE_HELD
	bit #BUTTON_FIRE
	bne @held
	jmp @thorn
@held:	dec <s_wait
	bne :+
	lda a:shot_clock
	cmp <s_end
	bne @lives
	jmp @thorn
@lives:	jsr due
:	lda <s_x + 1
	cmp p_x + 1
	beq @near_x
	bmi @left
@right:	lda <s_xspeed
	sec
	sbc #A_20
	bra @x_done
@near_x:
	lda <s_x
	cmp p_x				; the same first digits
	beq @y
	bcs @right
@left:	lda <s_xspeed
	clc
	adc #A_20
@x_done:
	sta <s_xspeed
@y:	lda <s_y + 1
	cmp p_y + 1
	beq @near_y
	bmi @above
@below:	lda <s_yspeed
	sec
	sbc #A_20
	bra @y_done
@near_y:
	lda <s_y
	cmp p_y
	beq @walls
	bcs @below
@above:	lda <s_yspeed
	clc
	adc #A_20
@y_done:
	sta <s_yspeed
@walls:	lda <s_touch
	bne @touched
@move:	BOTH
	UNLESS_TICK @keep
	dec <s_timer
	bne @keep
	lda #4
	sta <s_timer
	lda <s_frame
	cmp #3
	bcs @keep
	inc <s_frame
	inc <s_picture
@keep:	NEXT_SHOT
@thorn:	SHOT_Y
	jsr bubble_thorn
	NEXT_SHOT
@touched:
	stz <s_touch
	SHOT_Y_KEEP
	jsr bubble_bounces
	jmp @move

; ---- The others: other.s
	ACT first			; made by a shot that stands still in the next frame, it may stand still before its first step
	SHOT_D
	jmp shot_first
	ACT gone, 1
	SHOT_Y
	jsr shot_unlink
	NEXT_SHOT
	ACT other
	SHOT_D
	jmp shot_other
