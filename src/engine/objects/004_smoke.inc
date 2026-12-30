; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 4
; NAME smoke
; BANK 0
; SMALL
; SPRITES 65 66
; Smoke (type 4): flies apart, slows down and is gone after 8 pictures. The original's 0x427040.
; The original gives it a direction for the way it flies: left or up (0, 1) at random, others not at all.
; The first of the original's 8 pictures is a dot without a colour. The sprite has the 7 that can be seen, so e_frame counts from -1, as
; NXEngine does: -1 is hidden. The game at 60 steps has smoke in the pool (src/pools); this file is the comparison build's.
; What a missile leaves (direction 1) burns: its pictures are the sprite 66, in this order: 6, 5, 0 to 4. They are in the cells of the missile weapons
; and in no room's table, so there this file shows it as other smoke; the pool has them (src/sprites/weapon.s, smoke_rows).
SMOKE_BURNING	= 66
SMOKE_PICTURE	= TIME(4)
SMOKE_PICTURES	= 7
SMOKE_SLOWEST	= SPEED($200)
SMOKE_RANGE	= SPEED($400)
.if STEPS = 50
SMOKE_LOSES	= 3121			; 65536 / 21
SMOKE_ROUNDS	= 20
.else
SMOKE_LOSES	= 2612			; 65536 * (1 - (20 / 21) ^ (5 / 6))
SMOKE_ROUNDS	= 24
.endif

; speed = speed * 20 / 21, rounded towards 0: less (|speed| + 20) / 21, which is exact up to $3000 at 50 steps. Y counts up when it runs out
.macro SLOW_DOWN speed
	.local @falls, @done
	lda speed
	beq @done
	bmi @falls
	clc
	adc #SMOKE_ROUNDS
	sta FACTOR_1
	lda #SMOKE_LOSES
	sta FACTOR_2
	lda speed
	sec
	sbc PRODUCT + 2
	sta speed
	bne @done
	iny
	bra @done
@falls:
	eor #$FFFF
	clc
	adc #SMOKE_ROUNDS + 1
	sta FACTOR_1
	lda #SMOKE_LOSES
	sta FACTOR_2
	lda speed
	clc
	adc PRODUCT + 2
	sta speed
	bne @done
	iny
@done:
.endmacro
	ROUTINE smoke
	lda e_state
	bne :+
	jmp @first
:
	ldy #0
	SLOW_DOWN e_xspeed
	SLOW_DOWN e_yspeed
	MOVE_X
	MOVE_Y
	lda e_frame
	bmi @picture			; hidden: nothing holds it
	tya
	bne @holds			; a speed has run out: it holds no longer
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_FLOOR | TOUCH_UP
	beq @picture			; it flies as before: 29 cycles for knowing that
; What the drawing has to know (HOLD), put together from its two speeds in Y
@holds:	ldy #0				; at a wall it stands, and floor and ceiling take its speed
	lda e_xspeed
	beq :+
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne :+
	ldy #CHAIN_CLOSER | HOLD_ACROSS
:	lda e_yspeed
	beq :+
	tya
	ora #CHAIN_CLOSER | HOLD_DOWN
	tay
:	sty t_1
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora t_1
	sta f:RECORDS + r_draw,x
@picture:
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #SMOKE_PICTURE + 1
	bcc @same
	lda e_frame
	inc a
	sta e_frame
	beq @seen
	cmp #SMOKE_PICTURES
	bcs @gone
@shows:	jsr @burning
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@end:	NEXT_OBJECT
@seen:	SHOW				; the dot is over
	HOLD_BY_SPEED
	lda #0
	bra @shows
@gone:
	OBJECT_ENDS
; @burning: the picture that belongs to this place in the row of pictures: another one for the smoke of a missile.
; In: A = e_frame, 0 to 6. Out: A = the picture. Changes: X, Y.
@burning:
	pha
	jsr @burns
	pla
	bcc :+
	asl a
	tax
	lda f:@burnt,x
:	rts
; @burns: is this the smoke of a missile, and has the room its pictures? Out: carry set = yes to both. Changes: A, Y.
@burns:
	lda e_dir
	cmp #DIR_UP
	clc
	bne :+
	ldy #2 * SMOKE_BURNING
	phd
	pea room_pictures & $FF00
	pld
	lda [<room_pictures],y
	pld
	cmp #1
:	rts
@burnt:	.word 6, 5, 0, 1, 2, 3, 4
; Its first step: the way it flies, its first picture and when that changes, all by chance, in the order of the original's draws
@first:
	jsr @burns
	bcc :+
	SPRITE SMOKE_BURNING
:
	lda e_dir
	beq @stays			; 2 in the original
	cmp #DIR_UP + 1
	bcs @stays
	lda #256
	jsr random_below
	pha
	lda #SMOKE_RANGE
	jsr random_below
	clc
	adc #SMOKE_SLOWEST
	sta w_1
	lda 1,s
	jsr cosine_times
	sta e_xspeed
	lda #SMOKE_RANGE
	jsr random_below
	clc
	adc #SMOKE_SLOWEST
	sta w_1
	pla
	jsr sine_times
	sta e_yspeed
@stays:	HOLD_BY_SPEED			; also for one that stays: a new object has the holds of the one that stood in its place
	lda #5
	jsr random_below
	dec a
	sta e_frame
	bpl :+
	HIDE				; the original's first picture is a dot without a colour: nothing
	bra @count
:	jsr @burning
	PICTURE_IS_A
@count:	lda #4
	jsr random_below
	sta e_animtimer
	inc e_state
	jmp @picture
