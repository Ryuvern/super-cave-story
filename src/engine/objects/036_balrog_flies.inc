; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 36
; NAME balrog_flies
; BANK 2
; BETWEEN x=flier_rest_x y=flier_rest_y
; Balrog's fight at Malco's, in the Power Room (type 36): three shots, then a jump at Quote and a flight up and down; his landing throws eight shots
; (33) up.
; The original's 0x42D010. e_timer2 = shots left, e_ymark = the height at which his flight begins. With 60 life or less he does not fly.
; States: 0 new, 1 stands for 12 steps, 2 shoots, 3 bends his knees, 4 jumps, 5 flies, 6 comes down, 7 bent from the landing.
; e_timer = steps in this state.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "flier_rest_x", 2
OWN "flier_rest_y", 2

FLIER_FALL	= POS($33)
FLIER_FASTEST	= POS($5FF)
FLIER_JUMP	= POS($600)
FLIER_SLOW	= POS($200)		; from here on he flies
FLIER_WAY	= 100			; steps in which the jump would bring him to Quote
FLIER_AIMS	= POS($800)
FLIER_AIM	= SPEED($200)
FLIER_HURTS	= POS($2000)
FLIER_SHOT_UP	= $400			; the shots' speeds before SPEED_IS_A
FLIER_PULL	= POS($40)		; to the height where he flies, and the limit
FLIER_HOVERS	= POS($200)

; FLIER_FLIES: he moves by both speeds, and that is the end of his step
.macro FLIER_FLIES
	MOVE_X
	MOVE_Y
	jmp @finish
.endmacro

; FLIER_SWINGS: his speed is pulled towards the height e_ymark. Changes: A
.macro FLIER_SWINGS
	.local @near, @above, @below, @done
	lda e_y + 1
	cmp e_ymark + 1
	beq @near
	bmi @above
@below:	PUSH e_yspeed, -FLIER_PULL, FLIER_HOVERS
	bra @done
@near:	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	bcs @below
@above:	PUSH e_yspeed, FLIER_PULL, FLIER_HOVERS
@done:
.endmacro
; FLIER_SPREAD: X:A = random(-12, 12) pixels, a way of 32 bits, X the upper word; the carry is clear for the addition behind it. Changes: Y, t_1, t_3
.macro FLIER_SPREAD
	lda #25
	jsr random_below
	ldx #0
	sec
	sbc #12
	bcs :+
	dex
:	xba
	and #$FF00
	asl a
	clc
.endmacro

	ROUTINE balrog_flies
	FLIES_BEGINS e_flier_rest_x, e_flier_rest_y
	lda e_state
	cmp #5
	bcc :+
	jeq @flight
	jmp @comes_down
:	dec a
	beq @pauses
	bmi @first
	dec a
	jeq @shoots
	dec a
	bne :+
	jmp @bends
:	jmp @rises
@first:	lda #1
	sta e_state
@pauses:
	lda e_timer
	inc a
	cmp #TIME(12) + 1
	jcs @aims
	sta e_timer
@stands:
	; The end of the states with gravity: he looks at Quote, moves across if he has a speed, and falls or stands
	FACE_QUOTE DIR_LEFT
	lda e_xspeed
	beq :+
	MOVE_BY_N e_x
:	FALL_HOLDS FLIER_FALL, FLIER_FASTEST
	jmp @finish
@aims:	lda #2
	sta e_state
	stz e_timer
	lda #3
	sta e_timer2
	lda #1
	sta e_frame
	PICTURE_CHANGED
	jmp @stands
@shoots:
	lda e_timer
	inc a
	cmp #TIME(16) + 1
	jcs @fires
	sta e_timer
	jmp @stands

; 5: he flies around the height at which his jump had lost its speed, for 100 steps
@flight:
	lda e_animtimer
	inc a
	cmp #TIME(1) + 1
	bcc @same
	lda e_frame			; 13, 14, and the sound with 13
	inc a
	cmp #15
	bcc :+
	SOUND SOUND_SMALL_BLAST
	lda #13
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
	inc e_timer
	lda e_timer
	cmp #TIME(100) + 1
	jcs @ends
@hovers:
	FLIER_SWINGS
	FLIER_FLIES
@ends:	lda #6
	sta e_state
	lda #3
	sta e_frame
	PICTURE_CHANGED
	HOLD_ON HOLD_DOWN
	FLIER_SWINGS
	jmp @stands

; One of his three shots, 4 pixels below his middle, aimed at Quote with a little chance in it
@fires:	stz e_timer
	dec e_timer2
	NEW_BESIDE 0, FLIER_AIMS
	jsr angle_to_player
	sta o_1
	lda #33				; up to 16/256 of a turn beside him
	jsr random_below
	clc
	adc #.loword(-16)
	clc
	adc o_1
	and #$00FF
	sta o_1
	NEW_PLAIN
	MAKE TYPE_IGOR_SHOT
	bcs :+
	lda #FLIER_AIM
	sta w_1
	lda o_1
	jsr object_throw
:	SOUND SOUND_ENERGY_SHOT
	lda e_timer2
	bne :+
	lda #3
	sta e_state
	stz e_timer
:	jmp @stands

; 3, behind the last shot
@bends:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(3) + 1
	bcs @jumps
@bent:	jmp @stands
@jumps:	lda #4
	sta e_state
	stz e_timer
	lda #3
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-FLIER_JUMP)
	sta e_yspeed
	; The way to Quote / FLIER_WAY, towards 0. The way has 24 bits: divided in two parts
	lda p_x
	sec
	sbc e_x
	sta o_1
	lda p_x + 2
	sbc e_x + 2
	sta o_2
	sta o_3				; the sign
	bpl :+
	lda #0
	sec
	sbc o_1
	sta o_1
	lda #0
	sbc o_2
	sta o_2
:	lda o_1 + 1
	ldx #FLIER_WAY
	jsr divide
	xba
	sta o_2
	sep #$20
	.a8
	tya
	xba
	lda o_1
	rep #$20
	.a16
	jsr divide
	clc
	adc o_2
	ldx o_3
	bpl :+
	eor #$FFFF
	inc a
:	sta e_xspeed
	HOLD_ON_SPEEDS
	jmp @stands

; 4: he rises until he is slow enough to fly
@rises:	lda e_yspeed
	cmp #.loword(-FLIER_SLOW + 1)
	jmi @rose
	lda e_hp
	cmp #61
	jmi @tired
	lda #5
	sta e_state
	lda #13
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	stz e_timer
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda e_yspeed
	beq @ceiling
	FLIER_FLIES
@ceiling:				; that stopped him, and there he stays while he flies
	HOLD HOLD_ACROSS
	FLIER_FLIES
@tired:	lda #6
	sta e_state
@rose:	jmp @stands

; A = e_state, 6 or more
@comes_down:
	cmp #6
	bne @landed
	ldy #0				; he hurts who is below him
	lda p_y
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	bmi @beside
	bne @below
	cpx #FLIER_HURTS + 1
	bcc @beside
@below:	ldy #10
@beside:
	sty e_damage
	bit e_touch
	bmi @lands
	jmp @stands
@landed:
	cmp #7
	bne @stays_bent				; no state of its own
	lda e_xspeed
	beq @no_speed_left
	stz e_xspeed
	HOLD 0
@no_speed_left:
	inc e_timer
	lda e_timer
	cmp #TIME(3) + 1
	bcc @stays_bent
	lda #1
	sta e_state
	stz e_timer
@stays_bent:
	jmp @stands

; Smoke, a quake, two sounds, and eight shots (33) with speeds and places by chance, in the order of the original's draws
@lands:	lda #7
	sta e_state
	stz e_timer
	stz e_damage
	lda #2
	sta e_frame
	PICTURE_CHANGED
	QUAKE TIME(30)
	SOUND SOUND_QUAKE
	SOUND SOUND_POP
	NEW_HERE
	lda #12
	tay
	ldx #8
	jsr smoke_thrown
	NEW_PLAIN
	lda #8
	sta o_1
@one:	lda #FLIER_SHOT_UP + 1
	jsr random_below
	sec
	sbc #FLIER_SHOT_UP
	SPEED_IS_A
	sta new_yspeed
	lda #2 * FLIER_SHOT_UP + 1
	jsr random_below
	sec
	sbc #FLIER_SHOT_UP
	SPEED_IS_A
	sta new_xspeed
	FLIER_SPREAD
	adc e_y
	sta new_y
	txa
	adc e_y + 2
	sta new_y + 2
	FLIER_SPREAD
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	MAKE TYPE_BALROG_SHOT
	dec o_1
	beq :+
	jmp @one
:	jmp @stands
@finish:	FLIES_ENDS e_flier_rest_x, e_flier_rest_y
