; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 95
; NAME jelly
; BANK 1
; BETWEEN x=jelly_rest_x y=jelly_rest_y
; The jellyfish (type 95): it swims to and fro around the place where it began, and thrusts itself up again when it has sunk below that height. The
; original's 0x43A680. Where: Grasstown and the Waterway.
; States: 0 new, 1 waits, a random time of up to 50 steps, 10 sinks for 10 steps, 11 draws itself together and thrusts, 12 sinks until it
; is below its height.
; e_xmark, e_ymark = that place, e_timer = steps in this state. Its way across changes only in a thrust, up and down it sinks in every step. While
; it shakes from a hit it moves only half as far.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "held_by_wall", 2			; e_own: shared_wall.inc
OWN "jelly_rest_x", 2
OWN "jelly_rest_y", 2
.include "shared_wall.inc"
JELLY_WAITS	= TIME(50)
JELLY_SINKS	= TIME(10)
JELLY_DRAWS	= TIME(6)		; steps for each picture while it draws itself together; the thrust lasts as long as the last one
JELLY_FALL	= POS($20)
JELLY_PUSH_X	= POS($100)
JELLY_PUSH_Y	= POS($200)
JELLY_MOST_X	= POS($100)
JELLY_MOST_Y	= POS($200)

; JELLY_HALF: pos moves by half of the speed, rounded towards 0
; Changes: A.
.macro JELLY_HALF pos, speed
	lda speed
	bpl :+
	inc a
:	cmp #$8000
	ror a
	MOVE_BY_A pos
.endmacro
; JELLY_FALLS: A = its new speed downwards, with its flags, not stored yet
; Changes: A.
.macro JELLY_FALLS
	lda e_yspeed
	clc
	adc #JELLY_FALL
.endmacro

	ROUTINE jelly
	FLIES_BEGINS e_jelly_rest_x, e_jelly_rest_y
	lda e_state
	cmp #11
	beq @draws
	bcc @first
	lda e_timer			; until it is below its height again
	inc a
	sta e_timer
	cmp #JELLY_SINKS + 1
	bcc @swims
	lda e_ymark + 1			; the second bytes decide, except within half a pixel
	cmp e_y + 1
	beq @level			; a short branch to a jump: a cycle less on the usual way
	bpl @swims
@below:	stz e_timer
	lda #10
	sta e_state
	stz e_frame
	PICTURE_CHANGED
@swims:	lda e_touch			; only a floor or a wall beside it stops it: in water, or under a ceiling, it swims on
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT
	ora e_own
	ora e_shaking
	bne @touches
@free:	lda e_xmark + 1			; it looks towards its place
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_dir
	bne @turns_right
@looks:
	JELLY_FALLS
	bmi @rises
	cmp #JELLY_MOST_Y + 1
	bcc :+
	lda #JELLY_MOST_Y
	clc
:	sta e_yspeed
	adc e_y
	sta e_y
	bcc @across
	inc e_y + 2
@across:
	MOVE_X
	jmp @finish
@draws:	jmp @thrusts
@first:	jmp @early
@touches:
	jmp @stopped
@level:	jmp @same_y
@same_x:
	sep #$20
	.a8
	lda e_xmark
	cmp e_x
	rep #$20
	.a16
	bcc @left
	jmp @right
@rises:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs @across
	dec e_y + 2
	bra @across
@left:	lda e_dir
	dec a
	beq @looks
@turns_left:
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	bra @looks
@turns_right:
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra @looks
@same_y:
	sep #$20
	.a8
	lda e_ymark
	cmp e_y
	rep #$20
	.a16
	jcc @below
	jmp @swims
; It touches a floor or a wall, a wall held it in the last step, or it shakes
@stopped:
	WALL_HOLDS
	lda e_touch
	bpl :+				; TOUCH_FLOOR
	ldy #.loword(-(JELLY_MOST_Y + JELLY_FALL))	; the floor throws it up
	sty e_yspeed
:	ldx e_shaking
	bne @shakes
	bit #TOUCH_RIGHT
	jne @left
	bit #TOUCH_LEFT
	jne @right
	jmp @free

; It shakes from a hit: it moves only half as far, and without a wall it looks towards its place
@shakes:
	ldx #DIR_LEFT
	bit #TOUCH_RIGHT
	bne @faces
	ldx #DIR_RIGHT
	bit #TOUCH_LEFT
	bne @faces
	lda e_xmark
	cmp e_x
	lda e_xmark + 2
	sbc e_x + 2
	bpl @faces
	ldx #DIR_LEFT
@faces:	cpx e_dir
	beq :+
	stx e_dir
	PICTURE_CHANGED
:
	JELLY_FALLS
	bmi :+
	cmp #JELLY_MOST_Y + 1
	bcc :+
	lda #JELLY_MOST_Y
:	sta e_yspeed
	JELLY_HALF e_y, e_yspeed
	JELLY_HALF e_x, e_xspeed
	jmp @finish

; State 11: a new picture every few steps; the third one is the thrust
@thrusts:
	lda e_animtimer
	inc a
	cmp #JELLY_DRAWS
	bcc :+
	inc e_frame
	PICTURE_CHANGED
	lda #0
:	sta e_animtimer
	lda e_frame
	cmp #2
	bcc @thrust_ends
	bne @spent
	lda e_yspeed			; the thrust: up, and to the side that it looks to
	sec
	sbc #JELLY_PUSH_Y
	bpl :+
	cmp #.loword(-(JELLY_MOST_Y + JELLY_FALL))
	bcs :+
	lda #.loword(-(JELLY_MOST_Y + JELLY_FALL))
:	sta e_yspeed
	lda e_dir
	beq @thrust_right
	PUSH e_xspeed, -JELLY_PUSH_X, JELLY_MOST_X
	bra @thrust_holds
@thrust_right:
	PUSH e_xspeed, JELLY_PUSH_X, JELLY_MOST_X
@thrust_holds:
	lda e_own
	bne @thrust_ends
	HOLD_ON HOLD_ACROSS
@thrust_ends:
	jmp @swims
@spent:	lda #12				; its picture is the third already
	sta e_state
	lda e_xspeed			; between one side and the other it may have no speed across at all, for the whole round
	bne @thrust_ends
	HOLD_ACROSS_ENDS
	jmp @swims

; States 0, 1 and 10. Here A = the state
@early:	cmp #10
	beq @sinks
	dec a
	bpl @waits
	lda #1				; its first step
	sta e_state
	lda #JELLY_WAITS + 1
	jsr random_below
	sta e_timer
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	HOLD HOLD_ACROSS | HOLD_DOWN	; it moves all the time
	lda #JELLY_MOST_X
	ldx e_dir
	bne :+
	lda #.loword(-JELLY_MOST_X)
:	sta e_xspeed
@waits:
	dec e_timer
	bmi :+
	bne @sunk
:	lda #10
	sta e_state
@sinks:
	lda e_timer
	inc a
	sta e_timer
	cmp #JELLY_SINKS + 1
	bmi @sunk
	stz e_timer
	stz e_animtimer
	lda #11
	sta e_state
@sunk:	jmp @swims
@finish:	FLIES_ENDS e_jelly_rest_x, e_jelly_rest_y
