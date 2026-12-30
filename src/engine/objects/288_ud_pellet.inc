; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 288
; NAME ud_pellet
; BANK 6
; SPRITES 383 385
; A burning rock that the Undead Core spits out (type 288; src/bosses/7_undead_core.inc): it falls to the floor, or up to the ceiling when it looks up, and
; runs along there towards Quote as a fire, with a cloud of smoke (287) at every fourth step. The original's 0x460D70. Sound: 44.
; States: 0 new, 1 it falls or rises, 2 it is there, 3 it runs. e_timer = steps in state 3, e_animtimer = steps with this picture of the rock.
; Its pictures: the rock's two are sprite 383, the three of the fire sprite 385, 24 pixels wide and high around the same middle.
OWN_FIELDS
OWN "pellet_burns", 2			; not 0: it shows the fire
PELLET_ACROSS	= SPEED($200)
PELLET_PULL	= ACCEL($20)
PELLET_FASTEST	= SPEED($5FF)
PELLET_RUNS	= SPEED($400)
PELLET_SMOKES	= SPEED($400)
PELLET_PICTURE	= TIME(3)
PELLET_FIRE	= 385

	ROUTINE ud_pellet
	lda e_state
	cmp #3
	bne @to_other

; ---- 3: the fire
	unless_tick @to_edges
	lda e_frame
	inc a
	ldx e_pellet_burns
	beq @to_not_yet
	cmp #3
	bcc @shows
	lda #0
@shows:	sta e_frame
	PICTURE_IS_A
@smokes:
	lda e_timer
	inc a
	sta e_timer
	and #3
	dec a
	beq @cloud
@to_edges:
	jmp @edges
@to_not_yet:
	jmp @not_yet
@to_other:
	jmp @other
; The cloud flies away from the floor, or from the ceiling
@cloud:	NEW_HERE
	NEW_PLAIN
	lda #PELLET_SMOKES
	ldx e_dir
	cpx #DIR_UP
	beq :+
	lda #.loword(-PELLET_SMOKES)
:	sta new_yspeed
	MAKE TYPE_UD_SMOKE
@edges:	lda map_width			; within a tile of the room's sides it is gone
	dec a
	xba
	lsr a
	lsr a
	lsr a
	cmp e_x + 1
	bcc @to_ends
	beq @to_edge
@inside:
	lda e_x + 1
	cmp #$2000 / 256
	bcc @to_ends
	MOVE_X
	NEXT_OBJECT
@to_edge:
	lda e_x				; to 1/512 pixel
	and #$00FF
	beq @inside
@to_ends:
	jmp @ends
@not_yet:				; from the rock's first picture the way leads over its second
	cmp #2
	bcs :+
	jmp @shows
:	sta e_pellet_burns
	cmp #5
	bcc :+
	lda #2
:	sec
	sbc #2				; the fire's first picture is the third
	sta e_frame
	SPRITE PELLET_FIRE
	jmp @smokes

; ---- 1: it falls or rises
@other:	cmp #1
	beq @flies
	bcs @to_lands
	inc e_state			; 0
	lda #.loword(-PELLET_ACROSS)
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@flies:	lda e_dir
	cmp #DIR_UP
	beq @rises
	cmp #DIR_DOWN
	bne @burns
	lda e_yspeed
	clc
	adc #PELLET_PULL
	cmp #PELLET_FASTEST + 1
	bmi :+
	lda #PELLET_FASTEST
:	sta e_yspeed
	lda e_touch
	bpl @burns			; TOUCH_FLOOR
@there:	inc e_state
	bra @burns
@to_lands:
	jmp @lands
@burns:	unless_tick @moves
	lda e_animtimer
	inc a
	cmp #PELLET_PICTURE + 1
	bcc @next_count
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	lda #0
@next_count:
	sta e_animtimer
@moves:	MOVE_X
	MOVE_Y
	NEXT_OBJECT
; The same upwards, until it touches the ceiling
@rises:	lda e_yspeed
	sec
	sbc #PELLET_PULL
	cmp #.loword(-PELLET_FASTEST)
	bpl :+
	lda #.loword(-PELLET_FASTEST)
:	sta e_yspeed
	lda e_touch
	and #TOUCH_UP
	bne @there
	bra @burns

; ---- 2: it is there, and runs to Quote's side
@lands:	cmp #2
	beq :+
	jmp @moves
:	SOUND SOUND_BLAST
	inc e_state
	stz e_timer
	BITS_ON BIT_NO_WALLS
	stz e_yspeed
	HOLD HOLD_ACROSS
	RIGHT_OF_PLAYER
	lda #PELLET_RUNS
	bcc :+
	lda #.loword(-PELLET_RUNS)
:	sta e_xspeed
	unless_tick @far_edges		; and the first step of state 3
	lda e_frame
	inc a
	jmp @not_yet
	.if STEPS <> 50
@far_edges:
	jmp @edges
	.endif

@ends:	OBJECT_ENDS
