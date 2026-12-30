; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 57
; NAME crow
; BANK 3
; BETWEEN x=crow_rest_x y=crow_rest_y
; Crow (type 57): it swings around its place until it is hit, then it attacks: above Quote or a little below him it flies at him, far below
; him away from him. The original's 0x4315E0. States: 0 new, 1 swings, 2 attacks. e_xmark, e_ymark = the middle of its swing. The Sand Zone has
; 19 of them, nearly all in state 1.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "crow_rest_x", 2
OWN "crow_rest_y", 2
CROW_PULL	= POS($10)
CROW_FASTEST	= POS($200)
CROW_CHASES	= POS($10)
CROW_HIT_FALLS	= POS($20)
CROW_BOUNCES	= POS($200)
CROW_ATTACKS	= POS($5FF)
CROW_FAR_BELOW	= POS($6000)
CROW_WAY	= POS($1000)
CROW_PICTURE	= TIME(1)
CROW_HIT	= 4				; its picture while it shakes

; A pull on one speed, up or down with the limit there, and the way of this step. The sign is known at once, so nothing is asked twice.
; 50 to 56 cycles. exit: where it goes on, when that is not behind this; the way there is 3 cycles shorter then. Changes A
.macro CROW_PULLED place, speed, sign, pull, limit, exit
	.local @back, @done
	.ifnblank exit
	@done = exit
	.endif
	lda speed
	.if sign > 0
	clc
	adc #pull
	bmi @back
	cmp #(limit) + 1
	bcc :+
	lda #limit
:
	.else
	sec
	sbc #pull
	bmi @back
	.endif
	sta speed
	clc
	adc place
	sta place
	bcc @done
	inc place + 2
	bra @done
@back:
	.if sign < 0
	cmp #.loword(-(limit))
	bcs :+
	lda #.loword(-(limit))
:
	.endif
	sta speed
	clc
	adc place
	sta place
	bcs @done
	dec place + 2
	.ifblank exit
@done:
	.else
	bra @done
	.endif
.endmacro
; One direction of the swing: a pull towards the mark. The second bytes decide, except within half a pixel. Changes A
.macro CROW_SWINGS place, mark, speed
	.local @near, @below, @above, @moved
	lda place + 1
	cmp mark + 1
	beq @near
	bmi @below
@above:	CROW_PULLED place, speed, -1, CROW_PULL, CROW_FASTEST, @moved
@near:	sep #$20
	.a8
	lda place
	cmp mark
	rep #$20
	.a16
	beq :+
	bcs @above
	bra @below
:	MOVE place, speed		; just there: no pull
	bra @moved
@below:	CROW_PULLED place, speed, 1, CROW_PULL, CROW_FASTEST
@moved:
.endmacro
; Where it begins: a speed at a random angle, and the middle of the swing that fits to it, a quarter of a turn further. `times` = cosine_times or
; sine_times. Changes A, X, Y, `mark`, `speed`, o_1, w_1, t_1, t_3
.macro CROW_BEGINS place, mark, speed, times
	lda #256
	jsr random_below
	sta o_1
	ldx #CROW_FASTEST
	stx w_1
	jsr times
	sta speed
	lda #CROW_WAY
	sta w_1
	lda o_1
	clc
	adc #64
	jsr times
	ldx #0
	cmp #$8000
	bcc :+
	dex
:	clc
	adc place
	sta mark
	txa
	adc place + 2
	sta mark + 2
.endmacro

; It attacks: a pull one way or the other, and the limit there. Changes A
.macro CROW_FASTER speed
	lda speed
	clc
	adc #CROW_CHASES
	cmp #CROW_ATTACKS + 1
	bmi :+
	lda #CROW_ATTACKS
:	sta speed
.endmacro
; The other way: the speed falls, down to the limit below 0. Changes A
.macro CROW_SLOWER speed
	lda speed
	sec
	sbc #CROW_CHASES
	cmp #.loword(-CROW_ATTACKS)
	bpl :+
	lda #.loword(-CROW_ATTACKS)
:	sta speed
.endmacro
; It looks to `direction`; its picture is worked out anew only when it turns. Changes A
.macro CROW_LOOKS direction
	lda e_dir
	.if direction
	cmp #direction
	.endif
	beq :+
	.if direction
	lda #direction
	sta e_dir
	.else
	stz e_dir
	.endif
	PICTURE_CHANGED
:
.endmacro

; One of the six ways of an attack in the open: up or down, to the left or right, each with its limit, and it moves
.macro CROW_FLIES down, across, direction
	CROW_LOOKS direction
	CROW_PULLED e_y, e_yspeed, down, CROW_CHASES, CROW_ATTACKS
	CROW_PULLED e_x, e_xspeed, across, CROW_CHASES, CROW_ATTACKS
	jmp @flaps
.endmacro
; On which side is he? At the same half pixel the careful way finds out
.macro CROW_SIDES down, left, right
	.local @left, @near
	lda p_x + 1
	cmp e_x + 1
	bmi @left
	beq @near
	CROW_FLIES down, right, DIR_RIGHT
@near:	jmp @careful
@left:	CROW_FLIES down, left, DIR_LEFT
.endmacro

	ROUTINE crow
	FLIES_BEGINS e_crow_rest_x, e_crow_rest_y
	lda e_state
	dec a
	bne @to_other
@swings:
	lda e_shaking
	bne @to_hit
	lda p_x + 1			; it looks at him
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_dir
	beq @looks
	stz e_dir
	PICTURE_CHANGED
	bra @looks
@to_other:
	jmp @other
@to_hit:
	jmp @hit
@same_x:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @right
@left:	lda e_dir
	dec a				; DIR_LEFT
	beq @looks
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
@looks:	CROW_SWINGS e_x, e_xmark, e_xspeed
	CROW_SWINGS e_y, e_ymark, e_yspeed
	lda e_animtimer
	bne @flap
	inc a
	sta e_animtimer
@end:	jmp @finish
@flap:	stz e_animtimer
	lda e_frame
	bne @wings_down
	inc a
	sta e_frame
	lda e_pic
	beq @end			; the drawing works it out
	clc
	adc #4
	sta e_pic
	jmp @finish
@wings_down:
	stz e_frame
	lda e_pic
	beq @end
	sec
	sbc #4
	sta e_pic
	jmp @finish

; Attacking: the next picture every two steps, 0 and 1 in turn; from the picture of a hit it goes back to 0
@flaps:
	lda e_animtimer
	inc a
	cmp #CROW_PICTURE + 1
	bcs @next
	sta e_animtimer
	lda e_frame
	cmp #2
	bcs @again
	jmp @finish
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #2
	bcc @picture_known
@again:	lda #0
@picture_known:
	sta e_frame
	PICTURE_IS_A
@end_2:	jmp @finish

@other:	bmi @first
	jmp @attack
; New: speeds as at a random point of its swing, and the middle that fits to them; a random picture, and a random step of it
@first:
	CROW_BEGINS e_x, e_xmark, e_xspeed, cosine_times
	CROW_BEGINS e_y, e_ymark, e_yspeed, sine_times
	lda #1
	sta e_state
	inc a
	jsr random_below
	sta e_frame
	PICTURE_CHANGED
	lda #TIME(4) + 1
	jsr random_below
	sta e_animtimer
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @swings

@hit:	FACE_PLAYER			; the first hit: away from him, and it is angry from now on
	lda #2
	sta e_state
	stz e_timer
	stz e_yspeed
	lda #CROW_BOUNCES
	ldx e_dir
	bne :+				; DIR_LEFT
	lda #.loword(-CROW_BOUNCES)
:	sta e_xspeed
	jmp @shakes

@to_rises:
	jmp @rises
@to_makes_room:
	jmp @makes_room
@same:	jmp @careful
; 2: it attacks. In the open one of six ways does for both directions at once; the rest goes by @careful
@attack:
	lda e_shaking
	ora e_touch
	bne @same
	lda e_y + 1			; how far it is below him decides about both ways
	sec
	sbc p_y + 1
	beq @same
	bmi @to_rises
	cmp #CROW_FAR_BELOW / 256
	beq @same
	bcs @to_makes_room
	CROW_SIDES -1, -1, 1
@rises:	CROW_SIDES 1, -1, 1
@makes_room:
	CROW_SIDES -1, 1, -1

	; The same step by step: beside walls, while it shakes, and where the second bytes are the same
@above:	CROW_FASTER e_yspeed
	bra @at_him
@careful:
	lda e_shaking
	bne @to_hurt
	lda e_y + 1			; how far it is below him decides about both ways
	sec
	sbc p_y + 1
	beq @to_level
	bmi @above
	cmp #CROW_FAR_BELOW / 256
	bcs @to_far_below
@below:	CROW_SLOWER e_yspeed
@at_him:
	lda p_x + 1
	cmp e_x + 1
	beq @to_near
	bmi @to_left
@to_right:
	CROW_LOOKS DIR_RIGHT
	CROW_FASTER e_xspeed
	bra @walls
@to_hurt:
	jmp @hurt
@to_level:
	jmp @level
@to_far_below:
	jmp @far_below
@to_near:
	jmp @near
@to_left:
	CROW_LOOKS DIR_LEFT
	CROW_SLOWER e_xspeed
@walls:	lda e_touch
	bne @touches
@on:	MOVE_X
	MOVE_Y
	jmp @flaps
@touches:
	jmp @bounces
; The same half pixel up and down: the lowest bytes decide
@level:	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcc @it_is_higher
	beq @just_level
	jmp @below
@it_is_higher:
	jmp @above
@just_level:
	jmp @at_him
@near:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs :+
	jmp @to_left
:	beq :+
	jmp @to_right
:	CROW_LOOKS DIR_RIGHT		; just above or below him
	jmp @walls
@far_below:
	bne @away
	sep #$20
	.a8
	lda p_y
	cmp e_y
	rep #$20
	.a16
	bcc @away
	jmp @below
@away:	CROW_SLOWER e_yspeed		; so far below him it makes room
	lda p_x + 1
	cmp e_x + 1
	beq @near_away
	bpl @away_right
@away_left:
	CROW_LOOKS DIR_LEFT
	CROW_FASTER e_xspeed
	jmp @walls
@near_away:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @away_left
	bne @away_right
	CROW_LOOKS DIR_RIGHT
	jmp @walls
@away_right:
	CROW_LOOKS DIR_RIGHT
	CROW_SLOWER e_xspeed
	jmp @walls

@hurt:	FACE_PLAYER			; while it shakes it only goes up or down
	stz e_xspeed
	ldx #.loword(CROW_HIT_FALLS + CROW_CHASES)
	lda p_y
	cmp e_y
	bne :+
	lda p_y + 2
	cmp e_y + 2
	bne :+
	ldx #CROW_HIT_FALLS		; just at his height
	bra @falls
:	lda p_y
	cmp e_y
	lda p_y + 2
	sbc e_y + 2
	bpl @falls
	ldx #.loword(CROW_HIT_FALLS - CROW_CHASES)
@falls:	txa
	clc
	adc e_yspeed
	cmp #CROW_ATTACKS + 1
	bmi :+
	lda #CROW_ATTACKS
:	sta e_yspeed
	lda e_touch
	beq @shakes
@bounces:				; back from walls
	bit e_xspeed
	bpl :+
	bit e_touch
	bvc :+
	lda #CROW_BOUNCES
	sta e_xspeed
:	lda e_xspeed
	beq :+
	bmi :+
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc :+
	lda #.loword(-CROW_BOUNCES)
	sta e_xspeed
:	bit e_yspeed
	bpl :+
	lda e_touch
	and #TOUCH_UP
	beq :+
	lda #CROW_BOUNCES
	sta e_yspeed
:	lda e_yspeed
	beq :+
	bmi :+
	bit e_touch
	bpl :+
	lda #.loword(-CROW_BOUNCES)
	sta e_yspeed
:	lda e_shaking
	bne @shakes
	jmp @on
@shakes:
	lda e_frame
	cmp #CROW_HIT
	beq :+
	lda #CROW_HIT
	sta e_frame
	PICTURE_CHANGED
:	MOVE_X
	MOVE_Y
	jmp @finish
@finish:	FLIES_ENDS e_crow_rest_x, e_crow_rest_y, FREE
