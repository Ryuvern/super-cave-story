; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 170
; NAME balrog_missile
; BANK 2
; What Balrog (169) fires in his jump (type 170, the original's 0x4495A0): it jerks back, then flies the way it was fired and follows Quote's height
; for 50 steps; at a wall ahead it bursts. Above $400 it leaps to $600.
; States: 0 new, 1 flies. e_timer2 = steps it has lived, one more in each.
.include "shared_moves.inc"

BMISSILE_PULL	= ACCEL($20)
BMISSILE_LEAPS	= SPEED($400)
BMISSILE_FASTEST = SPEED($600)
BMISSILE_FOLLOWS = TIME(50)

	OWN_FIELDS
	OWN "bmissile_slope", 2		; it flies level, along this, as the drawing knows it: a sloped floor, or a ceiling, which has no word for its slope

; BMISSILE_FOLLOW: A = its new speed up or down, with its sign in the flags: after his height, to 1/512 pixel
; Changes: A.
.macro BMISSILE_FOLLOW
	.local @near, @above, @below, @done
	lda p_y + 1
	cmp e_y + 1
	beq @near
	bmi @above
@below:	lda e_yspeed			; he is below
	clc
	adc #BMISSILE_PULL
	bra @done
@near:	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcc @below
@above:	lda e_yspeed
	sec
	sbc #BMISSILE_PULL
@done:
.endmacro
; LIMIT_LEAPS: the limit of its speed across: above $400 it leaps to $600. Changes A.
.macro LIMIT_LEAPS
	.local @left, @set
	lda e_xspeed
	bmi @left
	cmp #BMISSILE_LEAPS + 1
	bcc @set
	lda #BMISSILE_FASTEST
	bra @set
@left:	cmp #.loword(-BMISSILE_LEAPS)
	bcs @set
	lda #.loword(-BMISSILE_FASTEST)
@set:	sta e_xspeed
.endmacro
; BMISSILE_SMOKES: a puff 8 pixels behind it, which drifts away backwards
; Changes: A, X, new_*.
.macro BMISSILE_SMOKES
	.local @left, @puff
	NEW_HERE
	lda e_dir
	dec a
	beq @left
	lda new_x
	sec
	sbc #POS($1000)
	sta new_x
	bcs :+
	dec new_x + 2
:	ldx #0
	bra @puff
@left:	lda new_x
	clc
	adc #POS($1000)
	sta new_x
	bcc :+
	inc new_x + 2
:	ldx #2
@puff:	lda #EFFECT_SMOKE
	CALL_NEAR effect_new
.endmacro

	ROUTINE balrog_missile
	lda e_state
	dec a
	jne @first
	lda e_dir			; 0 = right, 1 = left, all else = right without a look at the wall
	beq @right
	dec a
	bne @goes_right
	bit e_touch
	bvs @bursts
@goes_left:
	lda e_xspeed
	sec
	sbc #BMISSILE_PULL
	cmp #.loword(-BMISSILE_LEAPS)
	bpl @across
	lda #.loword(-BMISSILE_FASTEST)
	bra @across
@bursts:
	jmp @wall
@level:	bne @later			; from now on it flies level
@levels:
	stz e_yspeed
	HOLD HOLD_ACROSS
	jmp @toggles
@later:	lda e_yspeed
	bne @levels
	lda e_touch			; along a slope it goes up or down without a speed
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R | TOUCH_UP
	cmp e_bmissile_slope
	bne @slope
	jmp @toggles
@slope:	sta e_bmissile_slope
	tay
	beq @levels
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @toggles
@right:	lda e_touch
	lsr a
	bcs @bursts
@goes_right:
	lda e_xspeed
	clc
	adc #BMISSILE_PULL
	cmp #BMISSILE_LEAPS + 1
	bmi @across
	lda #BMISSILE_FASTEST
@across:
	sta e_xspeed
	UNLESS_TICK_FAR @between
	lda e_timer2
	inc a
	sta e_timer2
	dec a				; every third step: a multiple of 3 is small when it is multiplied by the inverse of 3 in 16 bits
	sta FACTOR_1
	lda #$AAAB
	sta FACTOR_2
	nop
	lda PRODUCT
	cmp #$5555
	jcc @smokes
@smoked:
	lda e_timer2
	cmp #BMISSILE_FOLLOWS
	bcs @level
	BMISSILE_FOLLOW
	sta e_yspeed
	MOVE_BY_N e_y
@toggles:
	lda e_frame			; 0 and 1
	eor #1
	sta e_frame
	PICTURE_IS_A
@glides:
	MOVE_X
	NEXT_OBJECT
@smokes:
	BMISSILE_SMOKES
	jmp @smoked
	.if STEPS <> 50
@between:				; a frame without a tick
	lda e_timer2
	cmp #BMISSILE_FOLLOWS
	bcs @glides
	BMISSILE_FOLLOW
	sta e_yspeed
	MOVE_BY_N e_y
	jmp @glides
	.endif

; Its first step: a wall just ahead ends it at once. Here A = the state less 1
@first:	inc a
	jne @moves			; no state of its own
	lda e_dir
	beq @looks_right
	dec a
	bne @free
	bit e_touch
	bvs @hits
	bra @free
@looks_right: lda e_touch
	lsr a
	bcs @hits
@free:	inc e_state
	lda #2				; it jerks back: 1 or 2 pixels a step against its way
	jsr random_below
	ldx e_dir
	cpx #DIR_LEFT
	bne @to_left
	inc a
	bra @jerks
@to_left: sec
	sbc #2
@jerks: jsr @pixels
	sta e_xspeed
	lda #3				; and up to 2 upwards
	jsr random_below
	sec
	sbc #2
	jsr @pixels
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_dir
	dec a
	bne :+
	jmp @goes_left
:	jmp @goes_right
@hits:	jmp @wall
; @pixels: A pixels a step as a speed of this build. Changes A.
@pixels:
	xba
	and #$FF00
	asl a
	SPEED_IS_A
	rts
@moves:	LIMIT_LEAPS
	MOVE_X
	MOVE_Y
	NEXT_OBJECT

@wall:	SOUND SOUND_BLAST
	NEW_HERE
	lda #0
	ldx #3
	CALL_NEAR smoke_right
	OBJECT_VANISHES
