; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 48
; NAME omega_ball
; BANK 3
; SPRITES 150 151
; The small balls that Omega, the boss of the Sand Zone, spits out (type 48): the right directions of both sprites hold the pictures, so this file
; sets e_pic itself.
; Direction left: most of them. It bounces twice from the floor, turns round at walls and can be shot. Direction right: a hard one, sprite
; 151, that stops shots and ends where it lands. The original's 0x42F780. e_timer = steps it has lived, e_timer2 = how often it has landed,
; e_animtimer counts down to the next picture.
; They come in crowds of 20: the usual step goes straight through.
.include "shared_moves.inc"
BALL_LIFE	= TIME(750)
BALL_PICTURE	= TIME(2)
BALL_LANDS	= 2
.if STEPS = 50
BALL_BOUNCES	= $100
.else
BALL_BOUNCES	= 214			; as high as the original's bounce: 12.57 px for 12.55
.endif

	ROUTINE omega_ball
	lda e_touch			; whatever it is: only the fewest steps have any
	bne @to_touches
@free:	ldx e_timer
	beq @to_first
; The ball falls and flies on. The engine asks for the walls behind this step
@lives:					; X = e_timer
	.if STEPS = 50
	lda e_yspeed
	clc
	adc #ACCEL(5)
	.else
	txa
	lsr a				; the pull is 3 and 4 by turns, 3.5 for 5 * 25/36 = 3.47
	lda e_yspeed
	adc #3
	.endif
	sta e_yspeed
	MOVE_BY_N e_y
	lda e_xspeed
	MOVE_BY_N e_x
	unless_tick @done
	inx
	cpx #BALL_LIFE + 1
	bcs @to_ends			; where it is behind this step
	stx e_timer
	dec e_animtimer
	bmi @picture
@done:	NEXT_OBJECT
@to_first:
	jmp @first
@to_touches:
	jmp @touches
@to_ends:
	jmp @lands

; Its next picture, 0 or 1. Both are of the right direction, 4 places of e_pic apart
@picture:
	lda #BALL_PICTURE
	sta e_animtimer
	lda e_frame			; 0 and 1 in turn
	bne @zero
	inc e_frame
	lda #4
	clc
	adc e_pics
	sta e_pic
	NEXT_OBJECT
@zero:	stz e_frame
	lda e_pics
	sta e_pic
	NEXT_OBJECT

@touches:				; a wall comes first: in a corner it turns round and the floor does not count
	bit #TOUCH_LEFT
	beq @no_left
	ldx e_xspeed
	bmi @turns
@no_left:
	lsr a				; TOUCH_RIGHT
	bcc @no_right
	ldx e_xspeed
	beq @no_right
	bpl @turns
@no_right:
	bit e_touch
	bpl @to_free
	lda e_dir
	beq @lands			; DIR_RIGHT, the hard one
	inc e_timer2
	lda e_timer2
	cmp #BALL_LANDS + 1
	bcs @lands
	lda #.loword(-BALL_BOUNCES)
	sta e_yspeed
@to_free:
	jmp @free
@turns:	txa
	eor #$FFFF
	inc a
	sta e_xspeed
	jmp @free

@lands:	NEW_HERE
	EFFECT EFFECT_STOP
	OBJECT_VANISHES

@first:	ldx e_behind			; it never stands: HOLD once for its whole life. Again in the next frame when this one does not count: that changes nothing
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora #CHAIN_CLOSER | HOLD_DOWN
	ldy e_xspeed
	beq :+
	ora #HOLD_ACROSS
:	sta f:RECORDS + r_draw,x
	lda e_dir
	bne @soft
	lda #BIT_SHOOTABLE
	trb e_bits
	lda #BIT_STOPS_SHOTS
	tsb e_bits
	SPRITE 151
@soft:	lda e_pics
	sta e_pic
	lda #BALL_PICTURE
	sta e_animtimer
	ldx e_timer
	jmp @lives
