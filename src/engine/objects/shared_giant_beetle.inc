; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The giant beetles (types 58, 208). They wait and fly as the free ones do (shared_free_beetle.inc), turn round at walls, and shoot at Quote every
; 150 steps. When he gets away they wait at their place again, at the height where they are then.
; States: 0 it waits at its place, 1 it flies.
; e_xmark, e_ymark = the place, e_timer = steps to the shot, e_timer2 = steps of the salvo, beetle_side = its first direction (the original's
; numbers: 0 left, 2 right), beetle_waits = 1: it waits already and is out of sight.
.if .not .definedmacro(GIANT_BEETLE)
.include "shared_free_beetle.inc"
GIANT_AWAY	= POS($32000)		; Quote is so far away: it gives up
GIANT_SHOOTS	= POS($14000)
GIANT_BOUNCES	= POS($200)
GIANT_LOADS	= TIME(150)
GIANT_FLASHES	= TIME(120)		; it flashes before it shoots

; GIANT_BEETLE: the whole routine. highest: the highest speed of its wave (it begins with that, upwards); shot, speed: the type of its shot and its
; speed; salvo: the steps of a salvo (a shot every 8 steps).
.macro GIANT_BEETLE highest, shot, speed, salvo
	.local @to_wait, @to_shake, @to_touch, @moved, @end, @picture, @half_over, @near_him, @slow, @flies, @between
	.local @later, @maybe, @away, @hides, @near, @right, @comes, @side, @loads, @salvo_goes, @no_shot, @pictures, @no_flash, @same, @push, @to_maybe, @shoots, @too_far
	FLIES_BEGINS e_beetle_rest_x, e_beetle_rest_y, SPEEDS	; walls stop it
	lda e_state
	beq @to_wait
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne @to_touch
@flies:	lda e_shaking
	bne @to_shake
	BEETLE_FLIES highest, 0, @moved, @to_wait, @to_shake, @to_touch
@moved:	WITHIN e_x, p_x, GIANT_AWAY, @to_maybe
@near_him:
	lda e_timer
	beq @slow
	cmp #GIANT_FLASHES
	bcs @slow
	inc a				; four of five steps
	sta e_timer
	lda e_animtimer			; two pictures, two steps each
	bne @picture
	inc a
	sta e_animtimer
	jmp @between
@to_maybe:
	jmp @maybe
@slow:	jmp @loads
@picture:
	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
@between:
	.if STEPS <> 50
	OUT_OF_SIGHT @later
	WALLS_HERE
	BEETLE_BETWEEN
	.endif
	NEXT_OBJECT
	.if STEPS <> 50
@later:	stz e_beetle_rest_x
	stz e_beetle_rest_y
	jmp walls_later
	.endif
; State 0
@waiting:
	WITHIN e_x, p_x, BEETLE_COMES, @hides
	bra @near
@hides:	lda e_beetle_waits
	bne @end
	inc e_beetle_waits
	stz e_damage
	stz e_xspeed
	stz e_yspeed
	BITS_OFF BIT_SHOOTABLE
	HIDE
@end:
	.if STEPS = 50
	NEXT_OBJECT
	.else
	jmp @later
	.endif
; Quote is there: it comes from the side that it does not look to
@near:	lda e_beetle_waits		; still out of sight; it is seen from the next step on (@loads)
	bne :+
	HIDE
:	inc e_state
	stz e_beetle_waits
	stz e_timer
	stz e_timer2
	BITS_ON BIT_SHOOTABLE
	lda #6
	sta e_damage
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #.loword(-POS(highest))
	sta e_yspeed
	lda e_dir
	cmp #DIR_LEFT
	bne @right
	stz e_beetle_side
	ldx #.loword(BEETLE_BESIDE)	; it comes from his right
	ldy #.hiword(BEETLE_BESIDE)
	lda #.loword(-FREE_BEETLE_FASTEST)
	bra @comes
@right:	lda #2
	sta e_beetle_side
	ldx #.loword(-BEETLE_BESIDE)
	ldy #.hiword(-BEETLE_BESIDE)
	lda #FREE_BEETLE_FASTEST
@comes:	sta e_xspeed
	txa
	clc
	adc p_x
	sta e_x
	tya
	adc p_x + 2
	sta e_x + 2			; it does not move in this step
	.if STEPS = 50
	NEXT_OBJECT
	.else
	jmp @later
	.endif

@touching:
	; A wall: it flies back, whatever the pull towards Quote says. That comes to the speed at once, so it is taken off here
	ldx #GIANT_BOUNCES
	lsr a				; TOUCH_RIGHT counts more
	bcc :+
	ldx #.loword(-GIANT_BOUNCES)
:	stx e_xspeed
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bmi @side
	lda e_xspeed
	sec
	sbc #FREE_BEETLE_PULL
	bra @push
@side:	lda e_xspeed
	clc
	adc #FREE_BEETLE_PULL
@push:	sta e_xspeed
	jmp @flies

; He may be too far away: it goes back to its place and waits
@maybe:	WITHIN_ANY e_x, p_x, GIANT_AWAY + 1, GIANT_AWAY + 1, @away
	jmp @near_him
@away:	stz e_state
	stz e_beetle_rest_x
	stz e_beetle_rest_y
	stz e_damage
	stz e_xspeed
	lda #DIR_LEFT
	ldx e_beetle_side
	beq :+
	lda #DIR_RIGHT
:	sta e_dir
	PICTURE_CHANGED			; for the step in which it is seen again
	lda e_xmark
	sta e_x
	lda e_xmark + 2
	sta e_x + 2
	HIDE
	.if STEPS = 50
	NEXT_OBJECT
	.else
	jmp @later
	.endif

; It loads, flashes and shoots
@loads:	lda e_timer
	bne :+
	SHOW				; its first step behind the one in which it came
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_timer
:	cmp #GIANT_LOADS
	bcs @salvo_goes
	inc a
	sta e_timer
	cmp #GIANT_LOADS
	bne @pictures
@salvo_goes:
	lda e_timer2
	inc a
	sta e_timer2
	and #7
	beq @shoots
@no_shot:
	lda e_timer2
	cmp #TIME(salvo) + 1
	bcc @pictures
	stz e_timer
	stz e_timer2
@pictures:
	ldx e_frame
	lda e_animtimer
	inc a
	cmp #2
	bcc :+
	lda #0
	inx
:	sta e_animtimer
	cpx #2
	bcc :+
	ldx #0
:	txa
	beq @no_flash
	lda e_timer
	cmp #GIANT_FLASHES + 1
	bcc @no_flash
	and #2
	beq @no_flash
	ldx #2
@no_flash:
	cpx e_frame
	beq @same
	stx e_frame
	PICTURE_CHANGED
@same:	jmp @between
; One shot at him, up to 6 parts of 256 beside the way to his middle
@shoots:
	WITHIN e_x, p_x, GIANT_SHOOTS, @too_far
	NEW_HERE
	jsr angle_to_player
	sta o_1
	ldx #.loword(-6)
	ldy #6
	jsr random_between
	clc
	adc o_1
	sta o_1
	NEW_PLAIN
	MAKE shot
	bcs :+
	lda #SPEED(speed)
	sta w_1
	lda o_1
	jsr object_throw
:	SOUND SOUND_ENERGY_SHOT
@too_far:
	jmp @no_shot

@shakes:
	BEETLE_FLIES highest, 1, @half_over
@half_over:
	jmp @moved
.endmacro
.endif
