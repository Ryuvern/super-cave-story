; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 169
; NAME balrog_chases
; BANK 2
; BETWEEN x=brunner_rest_x y=brunner_rest_y
; Balrog's fight in the Labyrinth (type 169, the original's 0x448BE0): he runs at Quote, jumps in every second run or when a wall stops him, and
; fires five missiles (170) in the air. Whom he catches he shakes and throws behind himself. The script of the Boulder Chamber makes him.
; States, the original's: 0 new, 1 pauses, 2 sets out, 3 runs, 4 in the air, 9 slides to a stop, 10 slides with Quote in his hands, 11 shakes him,
; 20 throws him, 21 has thrown. e_timer = steps in this state, or left of the pause, e_timer2 = runs, e_ymark = steps at a wall.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "brunner_rest_x", 2
OWN "brunner_rest_y", 2

BRUNNER_PULL	= POS($20)		; his fall, and his start in a run
BRUNNER_FASTEST	= POS($300)
BRUNNER_FALLS	= POS($5FF)
BRUNNER_JUMPS	= POS($5FF)
BRUNNER_SIDE	= POS($1800)		; so close he catches Quote: to both sides, above him, below him
BRUNNER_ABOVE	= POS($1800)
BRUNNER_BELOW	= POS($1000)
BRUNNER_THROWS	= POS($5FF)
BRUNNER_LIFTS	= POS($200)
BRUNNER_FIFTH	= $3334			; 1/5

; BRUNNER_CATCHES: goes on when Quote is in his reach, eight steps or more after he set out or jumped, else to `no`. Changes A.
.macro BRUNNER_CATCHES no
	lda e_timer
	cmp #TIME(8)
	bcc no
	WITHIN e_x, p_x, BRUNNER_SIDE, no
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, BRUNNER_BELOW, BRUNNER_ABOVE, no
.endmacro
; BRUNNER_SLIDES: he slides: 4/5 of his speed, towards 0. Goes to `still` when that is 0
; Changes: A.
.macro BRUNNER_SLIDES still
	.local @left, @set, @done
	lda #BRUNNER_FIFTH
	sta FACTOR_1
	lda e_xspeed
	beq still
	bmi @left
	dec a
	sta FACTOR_2
	clc				; one more, while it multiplies
	lda e_xspeed
	sbc PRODUCT + 2
	bra @set
@left:	eor #$FFFF
	sta FACTOR_2
	sec
	lda e_xspeed
	adc PRODUCT + 2
@set:	sta e_xspeed
@done:	lda e_xspeed
	beq still
.endmacro
; BRUNNER_HOLDS_HIM: Quote is where he is. Changes A.
.macro BRUNNER_HOLDS_HIM
	lda e_x
	sta p_x
	lda e_x + 2
	sta p_x + 2
	lda e_y
	sta p_y
	lda e_y + 2
	sta p_y + 2
.endmacro

	ROUTINE balrog_chases
	.if STEPS <> 50
	lda e_state			; whom he holds is where he was seen himself in the frame before, as in the original in the step before
	cmp #10
	beq @holds_him
	cmp #11
	bne @alone
@holds_him:
	BRUNNER_HOLDS_HIM
@alone:	.endif
	FLIES_BEGINS e_brunner_rest_x, e_brunner_rest_y
	lda e_state
	cmp #3
	beq @runs
	cmp #4
	jeq @flies
	cmp #1
	jeq @pauses
	cmp #9
	jeq @slides
	jmp @other

@starts:
	inc e_state
	stz e_timer
	stz e_animtimer
	lda #9
	sta e_frame
	PICTURE_IS_A
	HOLD_ON HOLD_ACROSS
@runs:
	lda e_animtimer			; the pictures 9 to 12, a step with 10 and with 12
	inc a
	cmp #TIME(3) + 1
	bcc @same
	lda e_frame
	inc a
	cmp #13
	bcc :+
	lda #9
:	sta e_frame
	PICTURE_IS_A
	lda e_frame
	lsr a
	bcs :+
	SOUND SOUND_LANDS
:	lda #0
@same:	sta e_animtimer
@pushes:
	lda e_dir
	dec a
	bne :+
	PUSH e_xspeed, -BRUNNER_PULL, BRUNNER_FASTEST
	bra @near
:	PUSH e_xspeed, BRUNNER_PULL, BRUNNER_FASTEST
@near:	BRUNNER_CATCHES @not_yet
	lda #5
	jmp @caught
@not_yet:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(75) + 1
	jcs @tired
@ticked:
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	jne @wall
	stz e_ymark
@jumps_now:
	lda e_timer2			; in every second run
	lsr a
	bcs @goes
	lda e_timer
	cmp #TIME(25) + 1
	bcc @goes
@jumps:	lda #4
	sta e_state
	stz e_timer
	dec a
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-BRUNNER_JUMPS)
	sta e_yspeed
	HOLD_ON HOLD_DOWN
@goes:	lda e_xspeed
	beq :+
	MOVE_BY_N e_x
:
@falls:	FALL_HOLDS BRUNNER_PULL, BRUNNER_FALLS
	jmp @finish
@wall:	lda e_ymark			; it has held him up for five steps
	cmp #TIME(5)
	jcs @jumps
	inc e_ymark
	jmp @jumps_now
@tired:	lda #9
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @goes

; State 1
@pauses:
	dec e_timer
	jne @falls
	inc e_state
	inc e_timer2
	jmp @falls

; State 4: he looks at him and fires
@flies:	FACE_QUOTE DIR_RIGHT
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30)
	bcs @fired
	lsr a				; in the steps 1, 7, 13, 19, 25
	bcc @fired
	sta FACTOR_1			; is that a multiple of 3? Times the inverse of 3 in 16 bits it is small then
	lda #$AAAB
	sta FACTOR_2
	nop
	lda PRODUCT
	cmp #$5556
	bcs @fired
	SOUND SOUND_ENERGY_SHOT
	NEW_HERE
	NEW_PLAIN
	lda e_dir
	sta new_dir
	MAKE TYPE_BALROG_MISSILE
@fired:	bit e_touch
	bpl @reaches
	lda #9
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	QUAKE TIME(30)
	SOUND SOUND_QUAKE
@reaches:
	BRUNNER_CATCHES @goes_on
	lda #10
@caught:				; A = the life it costs. First he hides him: who dies of it has no flag left
	tax
	lda #PLAYER_HIDDEN
	tsb p_flags
	txa
	jsr player_hurt
	CALL_NEAR death_early
	lda #10
	sta e_state
	lda #15
	sta e_frame
	PICTURE_CHANGED
@goes_on:
	jmp @goes

; What is seldom. Here A = the state
@other:	cmp #2
	jeq @starts
	cmp #0
	beq @first
	cmp #11
	jeq @shakes
	cmp #10
	jeq @slides_with
	cmp #20
	jeq @throws
	cmp #21
	jeq @throwing
	jmp @goes

@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	lda #TIME(30)
	sta e_timer
	FACE_QUOTE DIR_RIGHT
	jmp @pauses

@slides:
	BRUNNER_SLIDES @stops
	jmp @goes
@stops:	stz e_state
	HOLD_ACROSS_ENDS
	jmp @falls

@slides_with:
	.if STEPS = 50
	BRUNNER_HOLDS_HIM
	.endif
	BRUNNER_SLIDES @turns
	jmp @goes
@turns:	inc e_state
	stz e_timer
	stz e_animtimer
	HOLD_ACROSS_ENDS
	jmp @falls

@shakes:
	.if STEPS = 50
	BRUNNER_HOLDS_HIM
	.endif
	ANIMATE TIME(2), 15, 16
	inc e_timer
	lda e_timer
	cmp #TIME(100) + 1
	bcc @shaken
	lda #20
	sta e_state
@shaken:
	jmp @goes

@throws:
	SOUND SOUND_POP
	lda #PLAYER_HIDDEN
	trb p_flags
	lda e_dir
	dec a
	bne @to_left
	lda p_x
	clc
	adc #POS($800)
	sta p_x
	bcc :+
	inc p_x + 2
:	lda #BRUNNER_THROWS
	ldx #DIR_RIGHT
	bra @thrown
@to_left:
	lda p_x
	sec
	sbc #POS($800)
	sta p_x
	bcs :+
	dec p_x + 2
:	lda #.loword(-BRUNNER_THROWS)
	ldx #DIR_LEFT
@thrown:
	sta p_xspeed
	stx p_dir
	stx e_dir
	lda p_y
	sec
	sbc #POS($1000)
	sta p_y
	bcs :+
	dec p_y + 2
:	lda #.loword(-BRUNNER_LIFTS)
	sta p_yspeed
	inc e_state
	stz e_timer
	lda #3
	sta e_frame
	PICTURE_CHANGED
@throwing:
	inc e_timer
	lda e_timer
	cmp #TIME(50)
	bcc @up
	stz e_state
@up:	jmp @goes
@finish:	FLIES_ENDS e_brunner_rest_x, e_brunner_rest_y
