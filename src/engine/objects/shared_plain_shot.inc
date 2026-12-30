; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A plain shot (types 11, 84, 108, 202, 209, 248): it flies on until it touches something or its time is over, and ends in a puff. Its maker gives
; it its speed. e_timer2 = steps it has lived. With wait = 1 these say when the picture changes; otherwise e_animtimer counts from wait down.
.if .not .definedmacro(PLAIN_SHOT)
; PLAIN_SHOT_MOVES: the end of its step.
.macro PLAIN_SHOT_MOVES
	MOVE_X
	MOVE_Y
	NEXT_OBJECT
.endmacro
; PLAIN_SHOT: the whole routine. wait, pictures: the next one of so many pictures every wait + 1 steps; life: the steps it lives.
.macro PLAIN_SHOT wait, pictures, life
	.local @lives, @moves, @picture, @first, @hits, @hit, @old, @ends, @gone
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	bne @hits
	unless_tick @moves
	lda e_timer2
	beq @first
@lives:	inc a
	cmp #TIME(life) + 1
	bcs @old
	sta e_timer2
	.if (wait) = 1
	lsr a
	bcc @picture			; an even one
	.else
	dec e_animtimer
	bmi @picture
	.endif
@moves:	PLAIN_SHOT_MOVES
@hits:	jmp @hit
@old:	jmp @ends
@picture:
	.if (wait) <> 1
	lda #TIME(wait)
	sta e_animtimer
	.endif
	lda e_frame
	inc a
	cmp #pictures
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	bra @moves

@first:	HOLD_BY_SPEED			; it has its speed for good
	.if (wait) <> 1
	lda #TIME(wait)
	sta e_animtimer
	.endif
	lda e_timer2
	jmp @lives
; It has touched something. In the last step of its life the original makes both puffs
@hit:	NEW_HERE
	EFFECT EFFECT_STOP
	unless_tick @gone
	lda e_timer2
	cmp #TIME(life)
	bcc @gone
@ends:	MOVE_X				; it ends where it would be behind this step
	MOVE_Y
	NEW_HERE
	EFFECT EFFECT_STOP
@gone:	OBJECT_ENDS
.endmacro
.endif
